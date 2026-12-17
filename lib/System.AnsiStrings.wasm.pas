{ System.AnsiStrings içindeki, Windows'a bağlı parçaların WASM karşılıkları. Dil
  kuralları string ile aynıdır; tek baytlı kod sayfalarında harfler birebir eşlenir. }

function AnsiUpperCase(const S: AnsiString): AnsiString;
begin
  Result := AnsiString(System.SysUtils.AnsiUpperCase(string(S)));
end;

function AnsiLowerCase(const S: AnsiString): AnsiString;
begin
  Result := AnsiString(System.SysUtils.AnsiLowerCase(string(S)));
end;

function AnsiCompareStr(const S1, S2: AnsiString): Integer;
begin
  Result := System.SysUtils.AnsiCompareStr(string(S1), string(S2));
end;

function AnsiCompareText(const S1, S2: AnsiString): Integer;
begin
  Result := System.SysUtils.AnsiCompareText(string(S1), string(S2));
end;

function _Bas(S: PAnsiChar; MaxLen: Cardinal): string;
var
  A: AnsiString;
  N: Cardinal;
begin
  N := 0;
  while (N < MaxLen) and (S[N] <> #0) do
    Inc(N);
  SetString(A, S, N);
  Result := string(A);
end;

function AnsiStrComp(S1, S2: PAnsiChar): Integer;
begin
  Result := System.SysUtils.AnsiCompareStr(string(S1), string(S2));
end;

function AnsiStrIComp(S1, S2: PAnsiChar): Integer;
begin
  Result := System.SysUtils.AnsiCompareText(string(S1), string(S2));
end;

function AnsiStrLComp(S1, S2: PAnsiChar; MaxLen: Cardinal): Integer;
begin
  Result := System.SysUtils.AnsiCompareStr(_Bas(S1, MaxLen), _Bas(S2, MaxLen));
end;

function AnsiStrLIComp(S1, S2: PAnsiChar; MaxLen: Cardinal): Integer;
begin
  Result := System.SysUtils.AnsiCompareText(_Bas(S1, MaxLen), _Bas(S2, MaxLen));
end;

function AnsiStrLower(Str: PAnsiChar): PAnsiChar;
var
  A: AnsiString;
begin
  Result := Str;
  A := AnsiLowerCase(AnsiString(Str));
  if A <> '' then
    Move(PAnsiChar(A)^, Str^, Length(A));
end;

function AnsiStrUpper(Str: PAnsiChar): PAnsiChar;
var
  A: AnsiString;
begin
  Result := Str;
  A := AnsiUpperCase(AnsiString(Str));
  if A <> '' then
    Move(PAnsiChar(A)^, Str^, Length(A));
end;

function AnsiStrLastChar(P: PAnsiChar): PAnsiChar;
begin
  Result := nil;
  if (P <> nil) and (P^ <> #0) then
    Result := P + Length(P) - 1;
end;

function AnsiStrPos(Str, SubStr: PAnsiChar): PAnsiChar;
begin
  Result := StrPos(Str, SubStr);
end;

function AnsiStrScan(Str: PAnsiChar; Chr: AnsiChar): PAnsiChar;
begin
  Result := StrScan(Str, Chr);
end;

function StrNextChar(const Str: PAnsiChar): PAnsiChar;
begin
  Result := Str + 1;
end;

function StrCharLength(const Str: PAnsiChar): Integer;
begin
  Result := Ord(Str^ <> #0);
end;

function AnsiStartsText(const ASubText, AText: AnsiString): Boolean;
begin
  Result := System.SysUtils.AnsiCompareText(string(Copy(AText, 1, Length(ASubText))), string(ASubText)) = 0;
end;

function AnsiEndsStr(const ASubText, AText: AnsiString): Boolean;
begin
  Result := (Length(ASubText) <= Length(AText)) and
    (System.SysUtils.AnsiCompareStr(string(Copy(AText, Length(AText) - Length(ASubText) + 1, MaxInt)), string(ASubText)) = 0);
end;

function Format(const Format: AnsiString; const Args: array of const): AnsiString;
begin
  Result := AnsiString(System.SysUtils.Format(string(Format), Args));
end;

function Format(const Format: AnsiString; const Args: array of const; const AFormatSettings: TFormatSettings): AnsiString;
begin
  Result := AnsiString(System.SysUtils.Format(string(Format), Args, AFormatSettings));
end;
