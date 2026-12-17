unit TextTools;

{ Strings, enumerated types, dictionaries and JSON. }

interface

uses
  WasmBuilder.JavaScript;

const
  SAMPLE_TEXT = 'The quick brown fox jumps over the lazy dog. The dog sleeps, the fox does not!';
  SAMPLE_CSV = 'name,age,city'#10'Maria,34,Lisbon'#10'Kenji,27,Osaka';

type
  {$SCOPEDENUMS ON}
  /// In JavaScript: wasm.enums.TLetterCase.Title
  TLetterCase = (
    /// every letter small
    Lower,
    /// EVERY LETTER BIG
    Upper,
    /// First Letter Of Each Word Big
    Title,
    /// words-joined-for-a-web-address
    Slug);
  {$SCOPEDENUMS OFF}

  TTextReport = record
    Characters: Integer;
    Letters: Integer;
    Digits: Integer;
    Words: Integer;
    Sentences: Integer;
    Lines: Integer;
    LongestWord: string;
    /// Reads the same backwards, ignoring spaces and punctuation
    IsPalindrome: Boolean;
    /// At 200 words per minute
    ReadingTime: TTime;
  end;

  TWordCount = record
    Word: string;
    Count: Integer;
  end;

/// <summary>Counts the parts of a text</summary>
[JSExport]
function AnalyzeText(const Text: string = 'A man, a plan, a canal: Panama!'): TTextReport;

/// <summary>The most frequent words, found with TDictionary</summary>
/// <param name="Limit">Maximum number of words</param>
[JSExport]
function TopWords(const Text: string = SAMPLE_TEXT; Limit: Integer = 5): TArray<TWordCount>;

/// <summary>Changes the case of a text</summary>
/// <param name="LetterCase">JavaScript can give the number or the name: 2 or "Title"</param>
[JSExport]
function ChangeCase(const Text: string = SAMPLE_TEXT; LetterCase: TLetterCase = TLetterCase.Title): string;

/// <summary>Number of letters to insert, delete or replace to turn A into B</summary>
[JSExport]
function EditDistance(const A: string = 'kitten'; const B: string = 'sitting'): Integer;

/// <summary>Adds line breaks and indentation to JSON</summary>
/// <exception cref="EArgumentException">The text is not valid JSON</exception>
[JSExport]
function PrettyJson(const Json: string = '{"name":"Ada","skills":["math","code"]}'): string;

/// <summary>Turns CSV into a JSON array of objects; the first line has the names</summary>
[JSExport]
function CsvToJson(const Csv: string = SAMPLE_CSV; Separator: Char = ','): string;

/// <summary>Writes an amount in the format of a language, such as en-US or de-DE</summary>
[JSExport('formatMoney')]
function MoneyText(Value: Currency = 1234.5; const Language: string = 'en-US'): string;

implementation

uses
  System.SysUtils, System.Character, System.Classes, System.Math, System.JSON,
  System.Generics.Collections, System.Generics.Defaults;

function SplitWords(const Text: string): TArray<string>;
var
  I, Start: Integer;
begin
  Result := nil;
  Start := 0;
  for I := 1 to Length(Text) + 1 do
    if (I <= Length(Text)) and Text[I].IsLetterOrDigit then
    begin
      if Start = 0 then
        Start := I;
    end
    else if Start > 0 then
    begin
      Result := Result + [Copy(Text, Start, I - Start)];
      Start := 0;
    end;
end;

function AnalyzeText(const Text: string): TTextReport;
var
  C: Char;
  W, Plain: string;
  I: Integer;
  InSentence: Boolean;
begin
  Result := Default(TTextReport);
  Result.Characters := Length(Text);
  Plain := '';
  InSentence := False;
  for C in Text do
  begin
    if C.IsLetter then
      Inc(Result.Letters)
    else if C.IsDigit then
      Inc(Result.Digits);
    if C.IsLetterOrDigit then
    begin
      Plain := Plain + C.ToLower;
      InSentence := True;
    end
    else if CharInSet(C, ['.', '!', '?']) and InSentence then
    begin
      Inc(Result.Sentences);
      InSentence := False;
    end;
    if C = #10 then
      Inc(Result.Lines);
  end;
  if InSentence then
    Inc(Result.Sentences);
  if Text <> '' then
    Inc(Result.Lines);
  for W in SplitWords(Text) do
  begin
    Inc(Result.Words);
    if Length(W) > Length(Result.LongestWord) then
      Result.LongestWord := W;
  end;
  Result.IsPalindrome := Plain <> '';
  for I := 1 to Length(Plain) div 2 do
    if Plain[I] <> Plain[Length(Plain) + 1 - I] then
      Result.IsPalindrome := False;
  Result.ReadingTime := (Result.Words * 60 div 200) / SecsPerDay;
end;

function TopWords(const Text: string; Limit: Integer): TArray<TWordCount>;
var
  Counts: TDictionary<string, Integer>;
  Pair: TPair<string, Integer>;
  W: string;
  N, I: Integer;
begin
  Counts := TDictionary<string, Integer>.Create;
  try
    for W in SplitWords(Text.ToLower) do
    begin
      if not Counts.TryGetValue(W, N) then
        N := 0;
      Counts.AddOrSetValue(W, N + 1);
    end;
    SetLength(Result, Counts.Count);
    I := 0;
    for Pair in Counts do
    begin
      Result[I].Word := Pair.Key;
      Result[I].Count := Pair.Value;
      Inc(I);
    end;
  finally
    Counts.Free;
  end;
  TArray.Sort<TWordCount>(Result, TComparer<TWordCount>.Construct(
    function(const L, R: TWordCount): Integer
    begin
      Result := R.Count - L.Count;
      if Result = 0 then
        Result := CompareStr(L.Word, R.Word);
    end));
  SetLength(Result, EnsureRange(Limit, 0, Length(Result)));
end;

function ChangeCase(const Text: string; LetterCase: TLetterCase): string;
var
  I: Integer;
begin
  case LetterCase of
    TLetterCase.Lower:
      Result := Text.ToLower;
    TLetterCase.Upper:
      Result := Text.ToUpper;
    TLetterCase.Title:
      begin
        Result := Text.ToLower;
        for I := 1 to Length(Result) do
          if (I = 1) or not Result[I - 1].IsLetterOrDigit then
            Result[I] := Result[I].ToUpper;
      end;
    TLetterCase.Slug:
      Result := string.Join('-', SplitWords(Text.ToLower));
  end;
end;

function EditDistance(const A, B: string): Integer;
var
  Previous, Current: TArray<Integer>;
  I, J: Integer;
begin
  SetLength(Previous, Length(B) + 1);
  for J := 0 to Length(B) do
    Previous[J] := J;
  SetLength(Current, Length(B) + 1);
  for I := 1 to Length(A) do
  begin
    Current[0] := I;
    for J := 1 to Length(B) do
      Current[J] := Min(Min(Current[J - 1], Previous[J]) + 1, Previous[J - 1] + Ord(A[I] <> B[J]));
    Previous := Copy(Current);
  end;
  Result := Previous[Length(B)];
end;

function PrettyJson(const Json: string): string;
var
  Value: TJSONValue;
begin
  Value := TJSONObject.ParseJSONValue(Json);
  if Value = nil then
    raise EArgumentException.Create('This is not valid JSON');
  try
    Result := Value.Format(2);
  finally
    Value.Free;
  end;
end;

function CsvToJson(const Csv: string; Separator: Char): string;
var
  Lines: TStringList;
  Names, Cells: TArray<string>;
  Rows: TJSONArray;
  Row: TJSONObject;
  Number: Double;
  I, J: Integer;
begin
  Lines := TStringList.Create;
  Rows := TJSONArray.Create;
  try
    Lines.Text := Csv;
    if Lines.Count = 0 then
      raise EArgumentException.Create('The CSV text is empty');
    Names := Lines[0].Split([Separator]);
    for I := 1 to Lines.Count - 1 do
    begin
      if Lines[I].Trim = '' then
        Continue;
      Cells := Lines[I].Split([Separator]);
      if Length(Cells) <> Length(Names) then
        raise EArgumentException.CreateFmt('Line %d has %d values, expected %d',
          [I + 1, Length(Cells), Length(Names)]);
      Row := TJSONObject.Create;
      Rows.AddElement(Row);
      for J := 0 to High(Cells) do
        if TryStrToFloat(Cells[J].Trim, Number, TFormatSettings.Invariant) then
          Row.AddPair(Names[J].Trim, TJSONNumber.Create(Number))
        else
          Row.AddPair(Names[J].Trim, Cells[J].Trim);
    end;
    Result := Rows.Format(2);
  finally
    Rows.Free;
    Lines.Free;
  end;
end;

function MoneyText(Value: Currency; const Language: string): string;
begin
  Result := CurrToStrF(Value, ffCurrency, 2, TFormatSettings.Create(Language));
end;

end.
