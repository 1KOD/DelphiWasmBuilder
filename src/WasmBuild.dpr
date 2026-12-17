program WasmBuild;

{$APPTYPE CONSOLE}

{ Delphi kaynağını doğrudan .wasm yapan derleyici. Free Pascal kullanmaz.
  Win32 olarak derlenmeli: sabitler Delphi'deki gibi 80 bit hesaplanır. }

uses
  Winapi.Windows,
  Winapi.ShellAPI,
  System.SysUtils,
  System.IOUtils,
  System.Math,
  System.Win.Registry,
  WC.Lexer in 'WC.Lexer.pas',
  WC.Ast in 'WC.Ast.pas',
  WC.Parser in 'WC.Parser.pas',
  WC.Opt in 'WC.Opt.pas',
  WC.Async in 'WC.Async.pas',
  WC.CodeGen in 'WC.CodeGen.pas',
  WC.Web in 'WC.Web.pas',
  WC.TestPage in 'WC.TestPage.pas',
  WC.Docs in 'WC.Docs.pas',
  WC.Debug in 'WC.Debug.pas',
  WC.DebugInfo in 'WC.DebugInfo.pas',
  WC.Project in 'WC.Project.pas',
  WB.Options in 'WB.Options.pas';

{$IF SizeOf(Extended) < 10}
  {$MESSAGE ERROR 'Compile as Win32'}
{$ENDIF}

const
  BDS_VERSIONS: array[0..2] of string = ('37.0', '23.0', '22.0');

/// Kullanıcının Delphi kurulumu
procedure FindDelphi(out Root, Version: string);
var
  Reg: TRegistry;
  V: string;
begin
  Root := ExcludeTrailingPathDelimiter(GetEnvironmentVariable('BDS'));
  Version := TPath.GetFileName(Root); // ...\Studio\37.0
  if Root = '' then
  begin
    Reg := TRegistry.Create(KEY_READ);
    try
      Reg.RootKey := HKEY_CURRENT_USER;
      for V in BDS_VERSIONS do
        if (Root = '') and Reg.OpenKeyReadOnly('Software\Embarcadero\BDS\' + V) then
        begin
          if Reg.ValueExists('RootDir') then
          begin
            Root := ExcludeTrailingPathDelimiter(Reg.ReadString('RootDir'));
            Version := V;
          end;
          Reg.CloseKey;
        end;
    finally
      Reg.Free;
    end;
  end;
end;

function DelphiSourceDirs(const Root: string): TArray<string>;
var
  D: string;
begin
  Result := [];
  for D in TArray<string>.Create('common', 'sys') do
    if (Root <> '') and TDirectory.Exists(TPath.Combine(Root, 'source\rtl\' + D)) then
      Result := Result + [TPath.Combine(Root, 'source\rtl\' + D)];
end;

procedure Run;
var
  InputFile, OutputDir, WasmFile, A, Root, Version, ExeDir, Config, Api: string;
  Options: TWasmOptions;
  Opt: TCompilerOptions;
  Parser: TParser;
  Gen: TCodeGen;
  Bytes: TBytes;
  Item: TExportItem;
  I: Integer;
  Log: TProc<string>;
  Lines: TArray<string>;
begin
  Opt := Default(TCompilerOptions);
  Opt.Defines := ['WASM', 'WASM32', 'PUREPASCAL', 'UNICODE', 'CONDITIONALEXPRESSIONS',
    'CPU32BITS', 'VER370'];
  InputFile := '';
  OutputDir := '';
  I := 1;
  while I <= ParamCount do
  begin
    A := ParamStr(I);
    if SameText(A, '-o') and (I < ParamCount) then
    begin
      Inc(I);
      OutputDir := ParamStr(I).Trim(['"', ' ']);
    end
    else if SameText(A, '-config') and (I < ParamCount) then
    begin
      Inc(I);
      Config := ParamStr(I).Trim(['"', ' ']);
    end
    else if A.StartsWith('-D') then
      Opt.Defines := Opt.Defines + A.Substring(2).Split([';'], TStringSplitOptions.ExcludeEmpty)
    else if A.StartsWith('-U') then
      Opt.SearchPath := Opt.SearchPath + A.Substring(2).Split([';'], TStringSplitOptions.ExcludeEmpty)
    else if InputFile = '' then
      InputFile := TPath.GetFullPath(A)
    else
      raise EArgumentException.CreateFmt('unexpected parameter: %s', [A]);
    Inc(I);
  end;
  if SameText(TPath.GetExtension(InputFile), '.dproj') then
    InputFile := TPath.ChangeExtension(InputFile, '.dpr');
  if not TFile.Exists(InputFile) then
    raise EArgumentException.CreateFmt('file not found: %s', [InputFile]);
  OutputDir := TPath.GetFullPath(TPath.Combine(TPath.GetDirectoryName(InputFile), OutputDir));
  ExeDir := TPath.GetDirectoryName(ParamStr(0));
  Opt.LibDir := TPath.GetFullPath(TPath.Combine(ExeDir, '..\lib'));
  if not TDirectory.Exists(Opt.LibDir) then
    raise EInOutError.CreateFmt('the compiler''s own library was not found: %s', [Opt.LibDir]);
  FindDelphi(Root, Version);
  Opt.DelphiSource := DelphiSourceDirs(Root);
  if Opt.DelphiSource = nil then
    Writeln('WasmBuild: warning DW103: the Delphi source folder (source\rtl) was not found; ' +
      'units such as System.SysUtils cannot be used');
  for I := 0 to High(Opt.SearchPath) do
    Opt.SearchPath[I] := TPath.GetFullPath(TPath.Combine(TPath.GetDirectoryName(InputFile), Opt.SearchPath[I]));
  ReadProject(TPath.ChangeExtension(InputFile, '.dproj'), Root, Opt.SearchPath, Opt.Defines);
  if Root <> '' then
    Opt.SearchPath := Opt.SearchPath + IdeLibraryDirs(Version, Root);
  Options := TWasmOptions.Load(InputFile);
  // Release derlemesinde .pas metni dosyaya girmez
  if SameText(Config, 'Release') then
    Options.DebugInfo := False;

  WasmFile := TPath.Combine(OutputDir, TPath.ChangeExtension(TPath.GetFileName(InputFile), '.wasm'));
  // Derleme başarısızsa eski çıktı yeni sanılmasın
  TDirectory.CreateDirectory(OutputDir);
  if TFile.Exists(WasmFile) then
    TFile.Delete(WasmFile);
  DeleteDebugFolder(TPath.ChangeExtension(WasmFile, '.debug'));

  Log :=
    procedure(S: string)
    begin
      Lines := Lines + [S];
    end;
  while True do
  begin
    Lines := [];
    Parser := TParser.Create(Opt, Log);
    Gen := nil;
    try
      Parser.ParseMain(InputFile);
      if Parser.ErrorCount = 0 then
      begin
        Gen := TCodeGen.Create(Parser);
        Gen.Debug := Options.DebugInfo;
        Gen.DebugFolder := TPath.GetFullPath(TPath.ChangeExtension(WasmFile, '.debug'));
        Bytes := Gen.Build;
      end;
    except
      on E: ENeedImport do
      begin
        Opt.LibImports := Opt.LibImports + [E.Message];
        Continue;
      end;
      on Exception do
      begin
        for A in Lines do
          Writeln(A);
        raise;
      end;
    end;
    Break;
  end;
  for A in Lines do
    Writeln(A);
  if Parser.ErrorCount > 0 then
  begin
    ExitCode := 1;
    Exit;
  end;
  TFile.WriteAllBytes(WasmFile, Bytes);
  Api := '';
  if Options.MakeTestPage then
    Api := Gen.ApiInfo;
  WriteWebFiles(WasmFile, Gen.WebInfo, Api, Options.MakeJs, Options.EmbedWasm, Options.MakeTestPage);
  Writeln('WASM ready: ', WasmFile, ' (', Length(Bytes), ' bytes)');
  if Options.DebugInfo then
    Writeln('  With debug information: it contains your Pascal source code, do not publish this build');
  for Item in Parser.ExportList do
    Writeln('  ', Item.Title);
  if Options.MakeTestPage and Options.OpenAfterBuild then
    ShellExecute(0, 'open', PChar(TPath.ChangeExtension(WasmFile, '.test.html')), nil, nil, SW_SHOWNORMAL);
end;

var
  Mode: DWORD;
begin
  if not GetConsoleMode(GetStdHandle(STD_OUTPUT_HANDLE), Mode) then
    SetTextCodePage(Output, GetOEMCP);
  // Sabit hesabında sonsuz ve NaN hata değildir
  SetExceptionMask(exAllArithmeticExceptions);
  if ParamCount = 0 then
  begin
    Writeln('Usage: ', TPath.GetFileNameWithoutExtension(ParamStr(0)), ' Project.dpr [-o OutputFolder] [-DNAME1;NAME2] [-UFolder1;Folder2] [-config Debug|Release]');
    Halt(2);
  end;
  try
    Run;
  except
    on E: ECompile do
    begin
      Writeln(Format('%s(%d,%d): error DW001: %s', [E.FileName, E.Line, E.Col, E.Message]));
      ExitCode := 1;
    end;
    on E: Exception do
    begin
      Writeln('WasmBuild: error DW002: ', E.Message);
      ExitCode := 1;
    end;
  end;
end.
