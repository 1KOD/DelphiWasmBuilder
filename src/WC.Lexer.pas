unit WC.Lexer;

// Pascal kaynağını sözcüklere ayırır. IFDEF, IF, DEFINE ve INCLUDE yönergeleri burada
// çözülür; kapalı bölümler derleyicinin geri kalanına hiç ulaşmaz.

interface

uses
  Winapi.Windows, System.SysUtils, System.Classes, System.Generics.Collections;

type
  ECompile = class(Exception)
  public
    FileName: string;
    Line, Col: Integer;
    constructor CreateAt(const AFile: string; ALine, ACol: Integer; const Msg: string);
  end;

  TTokKind = (tkEOF, tkIdent, tkKeyword, tkInt, tkFloat, tkStr, tkSym);
  // tfNoExcess: {$EXCESSPRECISION OFF}, tfScoped: {$SCOPEDENUMS ON}
  // tfZeroBased: {$ZEROBASEDSTRINGS ON}
  TTokFlags = set of (tfNoExcess, tfScoped, tfZeroBased, tfNoAssert, // tfNoAssert: {$C-}
    tfRtti,   // {$M+}
    tfRange,  // {$R+}
    tfNoOS); // önündeki {$IF Windows}..{$ELSEIF Linux} dallarının hiçbiri derlenmedi

  TToken = record
    Kind: TTokKind;
    Flags: TTokFlags;
    Line, Col: Integer;
    Text: string;      // kaynaktaki hali; metin sabitinde değeri
    Key: string;       // küçük harfli hali; metin sabitinde boş
    FileName: string;
    I: UInt64;
    F: Extended;
  end;
  TTokens = TList<TToken>;

  TLexer = class
  private type
    TCond = record
      Parent, Active, Taken: Boolean;
      Line, OS: Integer;
    end;
  private
    FOut: TTokens;
    FDefines: TStringList;
    FStrict: Boolean;
    FConds: TStack<TCond>;
    FActive: Boolean;
    FHighUni: Boolean; // {$HIGHCHARUNICODE ON}
    FOS: Integer; // atlanan işletim sistemi dalları: 1 Windows, 2 diğerleri
    FFlags: TTokFlags;
    FWarn: TProc<string>;
    FFile, FText, S: string;
    P, FLine, FLineStart: Integer;
    procedure Error(const Msg: string);
    procedure Add(var T: TToken);
    procedure LexFile(const FileName: string; Depth: Integer);
    procedure Directive(const Text: string; Depth: Integer);
    procedure Number(var T: TToken);
    function AnsiByte(B: Byte): Char;
    function StringLit(var T: TToken): Boolean;
    function EvalIf(const Text: string): Boolean;
    function ConstText(const Name: string): string;
  public
    constructor Create(const Defines: TArray<string>; Strict: Boolean; const Warn: TProc<string>);
    destructor Destroy; override;
    property HighUni: Boolean read FHighUni write FHighUni;
    function Run(const FileName: string): TTokens;
    /// Dosya yerine verilen metni çözümler
    function RunText(const Name, Text: string): TTokens;
  end;

function IsKeyword(const Key: string): Boolean;

/// BOM yoksa Delphi gibi ANSI sayar
function ReadSource(const FileName: string): string;

implementation

uses
  System.IOUtils, System.Character, System.StrUtils, System.Math;

var
  Keywords: TDictionary<string, Boolean>;

const
  KEYWORD_LIST =
    'and array as asm begin case class const constructor destructor dispinterface ' +
    'div do downto else end except exports file finalization finally for function ' +
    'goto if implementation in inherited initialization inline interface is label ' +
    'library mod nil not object of or packed procedure program property raise record ' +
    'repeat resourcestring set shl shr string then threadvar to try type unit until ' +
    'uses var while with xor';

function IsKeyword(const Key: string): Boolean;
begin
  Result := Keywords.ContainsKey(Key);
end;

constructor ECompile.CreateAt(const AFile: string; ALine, ACol: Integer; const Msg: string);
begin
  inherited Create(Msg);
  FileName := AFile;
  Line := ALine;
  Col := ACol;
end;

{ TLexer }

function ReadSource(const FileName: string): string;
var
  B: TBytes;
  Enc: TEncoding;
  N: Integer;
begin
  B := TFile.ReadAllBytes(FileName);
  Enc := nil;
  N := TEncoding.GetBufferEncoding(B, Enc, TEncoding.ANSI);
  Result := Enc.GetString(B, N, Length(B) - N);
end;

constructor TLexer.Create(const Defines: TArray<string>; Strict: Boolean;
  const Warn: TProc<string>);
var
  D: string;
begin
  inherited Create;
  FStrict := Strict;
  FWarn := Warn;
  FConds := TStack<TCond>.Create;
  FDefines := TStringList.Create;
  FDefines.CaseSensitive := False;
  FDefines.Sorted := True;
  FDefines.Duplicates := dupIgnore;
  for D in Defines do
    FDefines.Add(D);
end;

destructor TLexer.Destroy;
begin
  FConds.Free;
  FDefines.Free;
  inherited;
end;

procedure TLexer.Error(const Msg: string);
begin
  raise ECompile.CreateAt(FFile, FLine, P - FLineStart + 1, Msg);
end;

procedure TLexer.Add(var T: TToken);
begin
  if not FActive then
    Exit;
  T.FileName := FFile;
  T.Flags := FFlags;
  if FOS = 3 then
    Include(T.Flags, tfNoOS);
  FOS := 0;
  FOut.Add(T);
end;

function TLexer.RunText(const Name, Text: string): TTokens;
begin
  FText := Text;
  Result := Run(Name);
end;

function TLexer.Run(const FileName: string): TTokens;
var
  T: TToken;
begin
  FOut := TTokens.Create;
  FActive := True;
  FFlags := [];
  LexFile(FileName, 0);
  if FConds.Count > 0 then
    raise ECompile.CreateAt(FileName, FConds.Peek.Line, 1, 'the {$IF} block is not closed with {$ENDIF}');
  T := Default(TToken);
  T.Kind := tkEOF;
  T.Line := FLine;
  T.Col := 1;
  T.Text := 'end of file';
  Add(T);
  Result := FOut;
end;

procedure TLexer.Number(var T: TToken);
var
  Start, B: Integer;
  V: UInt64;
  D: Integer;
  Txt: string;
  FS: TFormatSettings;
begin
  T.Kind := tkInt;
  if CharInSet(S[P], ['$', '%']) then
  begin
    B := IfThen(S[P] = '$', 16, 2);
    Start := P;
    Inc(P);
    V := 0;
    while True do
    begin
      case S[P] of
        '0'..'9': D := Ord(S[P]) - Ord('0');
        'a'..'f': D := Ord(S[P]) - Ord('a') + 10;
        'A'..'F': D := Ord(S[P]) - Ord('A') + 10;
        '_': begin Inc(P); Continue; end;
      else
        D := 99;
      end;
      if D >= B then
        Break;
      V := V * UInt64(B) + UInt64(D);
      Inc(P);
    end;
    T.I := V;
    T.Text := Copy(S, Start, P - Start);
    Exit;
  end;

  Start := P;
  while CharInSet(S[P], ['0'..'9', '_']) do
    Inc(P);
  if (S[P] = '.') and CharInSet(S[P + 1], ['0'..'9']) then
  begin
    T.Kind := tkFloat;
    Inc(P);
    while CharInSet(S[P], ['0'..'9', '_']) do
      Inc(P);
  end;
  if CharInSet(S[P], ['e', 'E']) and
     (CharInSet(S[P + 1], ['0'..'9']) or
      (CharInSet(S[P + 1], ['+', '-']) and CharInSet(S[P + 2], ['0'..'9']))) then
  begin
    T.Kind := tkFloat;
    Inc(P, 2);
    while CharInSet(S[P], ['0'..'9']) do
      Inc(P);
  end;
  T.Text := Copy(S, Start, P - Start);
  Txt := T.Text.Replace('_', '');
  if T.Kind = tkInt then
  begin
    if not TryStrToUInt64(Txt, T.I) then
      Error('number too large: ' + T.Text);
  end
  else
  begin
    FS := TFormatSettings.Invariant;
    if not TryStrToFloat(Txt, T.F, FS) then
      Error('invalid number: ' + T.Text);
  end;
end;

/// 'metin'#13'devamı' dizisini tek sözcük yapar. Kapanmayan tırnakta False döner.
function TLexer.AnsiByte(B: Byte): Char;
var
  CP: Integer;
begin
  CP := DefaultSystemCodePage;
  if not FStrict then
    CP := 1252;
  if MultiByteToWideChar(CP, 0, @B, 1, @Result, 1) <> 1 then
    Result := Char(B);
end;

function TLexer.StringLit(var T: TToken): Boolean;
var
  Start, N, V, I, Indent: Integer;
  Value, Quotes: string;
  Lines: TStringList;
begin
  T.Kind := tkStr;
  Value := '';
  // Çok satırlı metin: ''' ve satır sonu
  N := 0;
  while S[P + N] = '''' do
    Inc(N);
  if (N >= 3) and Odd(N) and CharInSet(S[P + N], [#13, #10]) then
  begin
    Quotes := StringOfChar('''', N);
    Inc(P, N);
    Lines := TStringList.Create;
    try
      while True do
      begin
        if S[P] = #0 then
          Exit(False);
        if S[P] = #13 then
          Inc(P);
        if S[P] = #10 then
        begin
          Inc(P);
          Inc(FLine);
          FLineStart := P;
        end;
        Start := P;
        while not CharInSet(S[P], [#0, #10, #13]) do
          Inc(P);
        Value := Copy(S, Start, P - Start);
        if Value.TrimLeft.StartsWith(Quotes) then
        begin
          Indent := Length(Value) - Length(Value.TrimLeft);
          P := Start + Indent + N;
          Break;
        end;
        Lines.Add(Value);
      end;
      Value := '';
      for I := 0 to Lines.Count - 1 do
        Value := Value + IfThen(I > 0, #13#10) + Copy(Lines[I], Indent + 1);
    finally
      Lines.Free;
    end;
    T.Text := Value;
    Exit(True);
  end;

  while True do
    if S[P] = '''' then
    begin
      Inc(P);
      Start := P;
      while True do
      begin
        if CharInSet(S[P], [#0, #10, #13]) then
          Exit(False);
        if S[P] = '''' then
        begin
          if S[P + 1] <> '''' then
            Break;
          Inc(P);
        end;
        Inc(P);
      end;
      Value := Value + Copy(S, Start, P - Start).Replace('''''', '''');
      Inc(P);
    end
    else if (S[P] = '#') and CharInSet(S[P + 1], ['0'..'9', '$']) then
    begin
      Inc(P);
      Start := P;
      Inc(P);
      while CharInSet(S[P], ['0'..'9']) or
            ((S[Start] = '$') and CharInSet(S[P], ['a'..'f', 'A'..'F'])) do
        Inc(P);
      V := StrToIntDef(Copy(S, Start, P - Start), 0);
      // #$D0 ve #208 kod sayfasındaki bayttır (1254'te Ğ); #$00D0 Unicode harfidir.
      // Delphi'nin kendi birimleri 1252 ile derlenmiştir.
      if (V >= 128) and (V <= 255) and not ((S[Start] = '$') and (P - Start > 3)) and not FHighUni then
        V := Ord(AnsiByte(V));
      Value := Value + Char(V);
    end
    else
      Break;
  T.Text := Value;
  Result := True;
end;

/// {$IF} içinde geçen, bu dosyada bildirilmiş sabitin değeri (yazıldığı gibi); yoksa boş
function TLexer.ConstText(const Name: string): string;
var
  I, K: Integer;
begin
  Result := '';
  for I := FOut.Count - 3 downto 1 do
    if (FOut[I].Kind = tkIdent) and (FOut[I].Key = Name) and (FOut[I + 1].Key = '=') and
       ((FOut[I - 1].Key = ';') or (FOut[I - 1].Key = 'const')) then
    begin
      K := I + 2;
      while (K < FOut.Count) and (FOut[K].Key <> ';') do
      begin
        Result := Result + FOut[K].Text + ' ';
        Inc(K);
      end;
      Exit;
    end;
end;

function TLexer.EvalIf(const Text: string): Boolean;
var
  Q: Integer;

  function Word: string;
  var
    A: Integer;
  begin
    while (Q <= Length(Text)) and (Text[Q] <= ' ') do
      Inc(Q);
    A := Q;
    if Q > Length(Text) then
      Exit('');
    if CharInSet(Text[Q], ['a'..'z', 'A'..'Z', '_', '0'..'9', '$']) then
      while (Q <= Length(Text)) and
            CharInSet(Text[Q], ['a'..'z', 'A'..'Z', '_', '0'..'9', '.', '$']) do
        Inc(Q)
    else
    begin
      Inc(Q);
      if CharInSet(Text[A], ['<', '>']) and (Q <= Length(Text)) and
         CharInSet(Text[Q], ['=', '>']) then
        Inc(Q);
    end;
    Result := LowerCase(Copy(Text, A, Q - A));
  end;

  function Peek: string;
  var
    Old: Integer;
  begin
    Old := Q;
    Result := Word;
    Q := Old;
  end;

  function OrExpr: Extended; forward;

  function Primary: Extended;
  var
    W, A: string;
    FS: TFormatSettings;
  begin
    W := Word;
    if W = 'not' then
      Exit(IfThen(Primary = 0, 1, 0));
    if W = '(' then
    begin
      Result := OrExpr;
      Word;
      Exit;
    end;
    if (W = 'defined') or (W = 'declared') or (W = 'sizeof') then
    begin
      if Peek = '(' then
      begin
        Word;
        A := Word;
        Word;
      end
      else
        A := Word;
      if W = 'defined' then
        Exit(IfThen(FDefines.IndexOf(A) >= 0, 1, 0));
      if W = 'declared' then
        Exit(IfThen(MatchStr(A, ['widestring', 'ansistring', 'ansichar', 'shortstring', 'rawbytestring',
          'utf8string', 'variant', 'olevariant', 'extended', 'currency', 'comp', 'pansichar', 'utf8char', 'putf8char']) or
          (ConstText(A) <> ''), 1, 0));
      if MatchStr(A, ['extended', 'double', 'int64', 'uint64', 'real', 'currency']) then
        Exit(8);
      if MatchStr(A, ['pointer', 'nativeint', 'nativeuint', 'integer', 'cardinal', 'single', 'longint', 'longword']) then
        Exit(4);
      if MatchStr(A, ['char', 'widechar', 'word', 'smallint']) then
        Exit(2);
      Exit(1);
    end;
    if (W = 'compilerversion') or (W = 'rtlversion') then
      Exit(37);
    if W = 'true' then
      Exit(1);
    if W = 'false' then
      Exit(0);
    FS := TFormatSettings.Invariant;
    if not TryStrToFloat(W, Result, FS) then
    begin
      if StrToIntDef(W, -1) >= 0 then
        Exit(StrToInt(W));
      A := ConstText(W);
      if A <> '' then
        Exit(IfThen(EvalIf(A), 1, 0));
      if FStrict and FActive then
        Error('expression not understood in {$IF}: ' + W);
      Result := 0;
    end;
  end;

  function Compare: Extended;
  var
    W: string;
    R: Extended;
    B: Boolean;
  begin
    Result := Primary;
    W := Peek;
    if MatchStr(W, ['=', '<>', '<', '>', '<=', '>=']) then
    begin
      Word;
      R := Primary;
      if W = '=' then B := Result = R
      else if W = '<>' then B := Result <> R
      else if W = '<' then B := Result < R
      else if W = '>' then B := Result > R
      else if W = '<=' then B := Result <= R
      else B := Result >= R;
      Result := IfThen(B, 1, 0);
    end;
  end;

  function AndExpr: Extended;
  var
    R: Extended;
  begin
    Result := Compare;
    while Peek = 'and' do
    begin
      Word;
      R := Compare;
      Result := IfThen((Result <> 0) and (R <> 0), 1, 0);
    end;
  end;

  function OrExpr: Extended;
  var
    R: Extended;
  begin
    Result := AndExpr;
    while Peek = 'or' do
    begin
      Word;
      R := AndExpr;
      Result := IfThen((Result <> 0) or (R <> 0), 1, 0);
    end;
  end;

begin
  Q := 1;
  Result := OrExpr <> 0;
end;

procedure TLexer.Directive(const Text: string; Depth: Integer);
var
  Name, Arg, Inc1: string;
  Q, SaveP, SaveLine, SaveStart: Integer;
  C: TCond;
  SaveS, SaveFile: string;

  procedure AddOS;
  var
    U: string;
  begin
    if FStrict then
      Exit;
    U := UpperCase(Arg);
    if U.Contains('MSWINDOWS') or U.Contains('WIN32') or U.Contains('WIN64') then
      C.OS := C.OS or 1;
    if U.Contains('POSIX') or U.Contains('LINUX') or U.Contains('MACOS') then
      C.OS := C.OS or 2;
  end;

  procedure Open(Value: Boolean);
  begin
    C.Parent := FActive;
    C.Active := FActive and Value;
    C.Taken := Value;
    C.Line := FLine;
    C.OS := 0;
    AddOS;
    FConds.Push(C);
    FActive := C.Active;
  end;

begin
  Q := 1;
  while (Q <= Length(Text)) and CharInSet(Text[Q], ['a'..'z', 'A'..'Z', '_', '0'..'9']) do
    Inc(Q);
  Name := LowerCase(Copy(Text, 1, Q - 1));
  Arg := Copy(Text, Q).Trim;

  if Name = 'ifdef' then
    Open(FDefines.IndexOf(Arg.Split([' ', #9, #13, #10])[0]) >= 0)
  else if Name = 'ifndef' then
    Open(FDefines.IndexOf(Arg.Split([' ', #9, #13, #10])[0]) < 0)
  else if Name = 'if' then
    Open(FActive and EvalIf(Arg))
  else if Name = 'ifopt' then
    // Öntanımlı: yalnızca R, Q ve M izleniyor, diğerleri kapalı sayılır
    Open(SameText(Arg, 'R+') and (tfRange in FFlags) or SameText(Arg, 'R-') and not (tfRange in FFlags) or
      SameText(Arg, 'Q-'))
  else if (Name = 'else') or (Name = 'elseif') then
  begin
    if FConds.Count = 0 then
      Error('{$' + Name.ToUpper + '} has no open {$IF}');
    C := FConds.Pop;
    C.Active := C.Parent and not C.Taken;
    if C.Active and (Name = 'elseif') then
    begin
      FActive := True;
      C.Active := EvalIf(Arg);
    end;
    C.Taken := C.Taken or C.Active;
    if Name = 'elseif' then
      AddOS;
    FConds.Push(C);
    FActive := C.Active;
  end
  else if (Name = 'endif') or (Name = 'ifend') then
  begin
    if FConds.Count = 0 then
      Error('{$ENDIF} has no open {$IF}');
    C := FConds.Pop;
    FActive := C.Parent;
    if C.Parent then
      if C.Taken then
        FOS := 0
      else
        FOS := FOS or C.OS;
  end
  else if not FActive then
    Exit
  else if (Length(Name) = 1) and (Length(Arg) > 2) and CharInSet(Arg[1], ['+', '-']) and (Arg[2] = ',') then
  begin
    // {$R+,Q+}
    Directive(Name + Arg[1], Depth);
    Directive(Copy(Arg, 3).Trim, Depth);
  end
  else if (Name = 'r') and (Arg = '+') or (Name = 'rangechecks') and SameText(Arg, 'on') then
    Include(FFlags, tfRange)
  else if (Name = 'r') and (Arg = '-') or (Name = 'rangechecks') and SameText(Arg, 'off') then
    Exclude(FFlags, tfRange)
  else if Name = 'define' then
    FDefines.Add(Arg.Split([' ', #9, #13, #10])[0])
  else if Name = 'undef' then
  begin
    Q := FDefines.IndexOf(Arg.Split([' ', #9, #13, #10])[0]);
    if Q >= 0 then
      FDefines.Delete(Q);
  end
  else if Name = 'assertions' then
  begin
    if SameText(Arg, 'off') then Include(FFlags, tfNoAssert) else Exclude(FFlags, tfNoAssert);
  end
  else if (Name = 'c') and (Arg = '-') then
    Include(FFlags, tfNoAssert)
  else if (Name = 'c') and (Arg = '+') then
    Exclude(FFlags, tfNoAssert)
  else if Name = 'zerobasedstrings' then
  begin
    if SameText(Arg, 'on') then Include(FFlags, tfZeroBased) else Exclude(FFlags, tfZeroBased);
  end
  else if (Name = 'm') and (Arg = '+') or (Name = 'typeinfo') and SameText(Arg, 'on') then
    Include(FFlags, tfRtti)
  else if (Name = 'm') and (Arg = '-') or (Name = 'typeinfo') and SameText(Arg, 'off') then
    Exclude(FFlags, tfRtti)
  else if Name = 'excessprecision' then
  begin
    if SameText(Arg, 'off') then Include(FFlags, tfNoExcess) else Exclude(FFlags, tfNoExcess);
  end
  else if Name = 'highcharunicode' then
    FHighUni := SameText(Arg, 'on')
  else if Name = 'scopedenums' then
  begin
    if SameText(Arg, 'on') then Include(FFlags, tfScoped) else Exclude(FFlags, tfScoped);
  end
  else if (Name = 'message') and FStrict and Arg.ToLower.StartsWith('error') then
    Error(Arg.Substring(5).Trim)
  else if FStrict and ((Name = 'q') and Arg.StartsWith('+') or
          (Name = 'overflowchecks') and SameText(Arg, 'on')) then
    FWarn(Format('%s(%d): warning DW100: {$%s} is not checked in WASM in this version',
      [FFile, FLine, Text]))
  else if ((Name = 'i') or (Name = 'include')) and (Arg <> '') and
          not CharInSet(Arg[1], ['+', '-']) then
  begin
    Inc1 := TPath.Combine(TPath.GetDirectoryName(FFile), Arg.Trim(['''', ' ']));
    if not TFile.Exists(Inc1) then
    begin
      if FStrict then
        Error('file not found: ' + Arg);
      Exit;
    end;
    if Depth > 20 then
      Error('the {$I} files include each other');
    SaveP := P; SaveLine := FLine; SaveStart := FLineStart; SaveS := S; SaveFile := FFile;
    LexFile(Inc1, Depth + 1);
    P := SaveP; FLine := SaveLine; FLineStart := SaveStart; S := SaveS; FFile := SaveFile;
  end;
end;

procedure TLexer.LexFile(const FileName: string; Depth: Integer);

  function ReadText: string;
  begin
    if (FText <> '') and (Depth = 0) then
      Exit(FText);
    Result := ReadSource(FileName);
  end;

  procedure NextLine;
  begin
    if S[P] = #10 then
    begin
      Inc(FLine);
      FLineStart := P + 1;
    end;
  end;

var
  T: TToken;
  Start: Integer;
  C: Char;
  Line0, Col0: Integer;
begin
  FFile := FileName;
  S := ReadText + #0#0#0;
  P := 1;
  FLine := 1;
  FLineStart := 1;
  while True do
  begin
    C := S[P];
    if (C = #0) and (P >= Length(S) - 2) then
      Break;
    if C <= ' ' then
    begin
      NextLine;
      Inc(P);
      Continue;
    end;

    T := Default(TToken);
    T.Line := FLine;
    T.Col := P - FLineStart + 1;

    // Açıklamalar ve yönergeler
    if (C = '/') and (S[P + 1] = '/') then
    begin
      while not CharInSet(S[P], [#0, #10]) do
        Inc(P);
      Continue;
    end;
    if (C = '{') or ((C = '(') and (S[P + 1] = '*')) then
    begin
      Line0 := FLine;
      Col0 := T.Col;
      Start := P;
      if C = '{' then
      begin
        while (S[P] <> '}') and (P < Length(S) - 2) do
        begin
          NextLine;
          Inc(P);
        end;
        Inc(P);
        if S[Start + 1] = '$' then
          Directive(Copy(S, Start + 2, P - Start - 3), Depth);
      end
      else
      begin
        Inc(P, 2);
        while not ((S[P] = '*') and (S[P + 1] = ')')) and (P < Length(S) - 2) do
        begin
          NextLine;
          Inc(P);
        end;
        Inc(P, 2);
        if S[Start + 2] = '$' then
          Directive(Copy(S, Start + 3, P - Start - 5), Depth);
      end;
      if P > Length(S) - 1 then
        raise ECompile.CreateAt(FileName, Line0, Col0, 'the comment is not closed');
      Continue;
    end;

    if C.IsLetter or (C = '_') or ((C = '&') and (S[P + 1].IsLetter or (S[P + 1] = '_'))) then
    begin
      if C = '&' then
        Inc(P);
      Start := P;
      while S[P].IsLetterOrDigit or (S[P] = '_') do
        Inc(P);
      T.Text := Copy(S, Start, P - Start);
      T.Key := LowerCase(T.Text);
      T.Kind := tkIdent;
      if (C <> '&') and IsKeyword(T.Key) and
         not ((FOut.Count > 0) and (FOut.Last.Kind = tkSym) and (FOut.Last.Key = '.')) then
        T.Kind := tkKeyword;
      Add(T);
      Continue;
    end;

    if CharInSet(C, ['0'..'9']) or
       ((C = '$') and CharInSet(S[P + 1], ['0'..'9', 'a'..'f', 'A'..'F'])) or
       ((C = '%') and CharInSet(S[P + 1], ['0', '1'])) then
    begin
      if FActive then
        Number(T)
      else
        Inc(P);
      Add(T);
      Continue;
    end;

    if (C = '''') or ((C = '#') and CharInSet(S[P + 1], ['0'..'9', '$'])) then
    begin
      Start := P;
      if StringLit(T) then
      begin
        Add(T);
        Continue;
      end;
      if FStrict and FActive then
        Error('the string literal is not closed');
      P := Start;
    end;

    T.Kind := tkSym;
    T.Text := C;
    if ((C = ':') and (S[P + 1] = '=')) or ((C = '<') and CharInSet(S[P + 1], ['=', '>'])) or
       ((C = '>') and (S[P + 1] = '=')) or ((C = '.') and (S[P + 1] = '.')) then
      T.Text := Copy(S, P, 2);
    T.Key := T.Text;
    Inc(P, Length(T.Text));
    Add(T);
  end;
end;

var
  W: string;

initialization
  Keywords := TDictionary<string, Boolean>.Create;
  for W in string(KEYWORD_LIST).Split([' ']) do
    Keywords.Add(W, True);

finalization
  Keywords.Free;

end.
