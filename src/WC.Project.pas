unit WC.Project;

{ Derlenen projenin ve IDE'nin ayarları: birim arama yolları ve tanımlar.
  Böylece kullanıcı aynı yolları WASM için ayrıca yazmaz. }

interface

/// <summary>Proje.dproj içindeki arama yolları ve tanımlar (varsa)</summary>
procedure ReadProject(const ProjectFile, BdsDir: string; var Dirs, Defines: TArray<string>);
/// <summary>IDE'de Tools > Options > Library altında kayıtlı klasörler.
/// Delphi'nin kendi klasörleri dışarıda bırakılır.</summary>
function IdeLibraryDirs(const BdsVersion, BdsDir: string): TArray<string>;

implementation

uses
  Winapi.Windows, System.SysUtils, System.IOUtils, System.StrUtils, System.Win.Registry,
  System.RegularExpressions, System.NetEncoding;

/// $(AD) yerine değeri konur; bilinmeyen bir ad kalırsa boş döner
function Expand(const S, BaseDir, BdsDir: string): string;
var
  M: TMatch;
  Value: string;
begin
  Result := S.Trim([' ', '"', #9, #10, #13]);
  while True do
  begin
    M := TRegEx.Match(Result, '\$\((\w+)\)');
    if not M.Success then
      Break;
    if SameText(M.Groups[1].Value, 'BDS') then
      Value := ExcludeTrailingPathDelimiter(BdsDir)
    else
      Value := GetEnvironmentVariable(M.Groups[1].Value);
    if Value.Contains('$(') or (Value = '') then
      Exit('');
    Result := Result.Replace(M.Value, Value);
  end;
  if (Result = '') or not TPath.HasValidPathChars(Result, False) then
    Exit('');
  if BaseDir <> '' then
    Result := TPath.GetFullPath(TPath.Combine(BaseDir, Result));
end;

procedure AddTo(var List: TArray<string>; const Item: string);
begin
  if (Item <> '') and (IndexText(Item, List) < 0) then
    List := List + [Item];
end;

procedure ReadProject(const ProjectFile, BdsDir: string; var Dirs, Defines: TArray<string>);
var
  Text, Item: string;
  M: TMatch;
begin
  if not TFile.Exists(ProjectFile) then
    Exit;
  Text := TFile.ReadAllText(ProjectFile);
  for M in TRegEx.Matches(Text, '<DCC_UnitSearchPath>([^<]*)</DCC_UnitSearchPath>') do
    for Item in TNetEncoding.HTML.Decode(M.Groups[1].Value).Split([';']) do
      AddTo(Dirs, Expand(Item, TPath.GetDirectoryName(ProjectFile), BdsDir));
  // Hangi yapılandırmanın derlendiği bilinmez: DEBUG ve RELEASE alınmaz
  for M in TRegEx.Matches(Text, '<DCC_Define>([^<]*)</DCC_Define>') do
    for Item in TNetEncoding.HTML.Decode(M.Groups[1].Value).Split([';']) do
      if not MatchText(Item.Trim, ['', 'DEBUG', 'RELEASE']) and not Item.Contains('$') then
        AddTo(Defines, Item.Trim);
end;

function IdeLibraryDirs(const BdsVersion, BdsDir: string): TArray<string>;
var
  Reg: TRegistry;
  Platform_, Name, Item, Dir: string;
begin
  Result := [];
  Reg := TRegistry.Create(KEY_READ);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    for Platform_ in TArray<string>.Create('Win64', 'Win32') do
      if Reg.OpenKeyReadOnly('Software\Embarcadero\BDS\' + BdsVersion + '\Library\' + Platform_) then
      begin
        for Name in TArray<string>.Create('Browsing Path', 'Search Path') do
          if Reg.ValueExists(Name) then
            for Item in Reg.ReadString(Name).Split([';']) do
            begin
              Dir := Expand(Item, '', BdsDir);
              if TPath.IsPathRooted(Dir) and not StartsText(IncludeTrailingPathDelimiter(BdsDir), Dir) and
                 TDirectory.Exists(Dir) then
                AddTo(Result, Dir);
            end;
        Reg.CloseKey;
      end;
  finally
    Reg.Free;
  end;
end;

end.
