unit WC.Debug;

{ Tarayıcıda hata ayıklama: hangi wasm baytı hangi .pas satırından geldi.
  Kaynak haritası (source map, sürüm 3) metinleriyle birlikte .wasm içine
  yazılır; tarayıcının geliştirici araçları .pas dosyasını ondan gösterir.
  Aynı metinler çıktı klasöründeki Proje.debug klasörüne de konur: Chrome eklentisi
  kullanılırken DevTools dosyayı adresinden okumak ister (bkz. chrome-extension\pascal.js). }

interface

uses
  System.Generics.Collections, WC.Lexer;

type
  TMark = record
    Ofs, Line, Col: Integer;
    FileName: string;
    constructor Create(AOfs: Integer; const At: TToken);
  end;

  TSourceMap = class
  private
    FProject: string;                   // projenin klasörü
    FLib: TArray<string>;               // Delphi'nin ve bizim klasörlerimiz
    FFiles: TDictionary<string, Integer>;
    FPaths: TList<string>;
    FText: string;
    FPrev: array[0 .. 3] of Integer;
    FInfo: string;
    FFolder: string;                    // Proje.debug
    function FileIndex(const FileName: string): Integer;
    function TitleOf(const FileName: string): string;
    function UrlOf(const Title: string): string;
    procedure Save(const Title, Text: string);
    procedure Add(V, Field: Integer);
  public
    constructor Create(const ProjectFile, Folder: string; const Lib: TArray<string>);
    destructor Destroy; override;
    /// Kullanıcının dosyası mı
    function IsUser(const FileName: string): Boolean;
    /// Ofs: dosyanın başına göre. FileName boşsa çalışma zamanının kodudur
    procedure Mark(Ofs: Integer; const FileName: string; Line, Col: Integer);
    /// "data:" adresi
    function Url: string;
    /// Değişken bilgisi (WC.DebugInfo), JSON
    property Info: string read FInfo write FInfo;
  end;

/// Önceki derlemenin Proje.debug klasörünü siler: kaynak metni yayınlanmasın
procedure DeleteDebugFolder(const Folder: string);

implementation

uses
  System.SysUtils, System.StrUtils, System.Character, System.IOUtils, System.NetEncoding, WC.Web;

const
  LIB_TITLE = '(Delphi library)';
  BASE64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

constructor TMark.Create(AOfs: Integer; const At: TToken);
begin
  Ofs := AOfs;
  Line := At.Line;
  Col := At.Col;
  FileName := At.FileName;
end;

procedure DeleteDebugFolder(const Folder: string);
begin
  // Bu dosya yoksa klasör bizim değildir
  if TFile.Exists(TPath.Combine(Folder, LIB_TITLE)) then
    TDirectory.Delete(Folder, True);
end;

constructor TSourceMap.Create(const ProjectFile, Folder: string; const Lib: TArray<string>);
var
  D: string;
begin
  inherited Create;
  FProject := IncludeTrailingPathDelimiter(TPath.GetDirectoryName(ProjectFile));
  FFolder := Folder;
  for D in Lib do
    FLib := FLib + [IncludeTrailingPathDelimiter(D)];
  FFiles := TDictionary<string, Integer>.Create;
  FPaths := TList<string>.Create;
  FPaths.Add(''); // 0: çalışma zamanı
end;

destructor TSourceMap.Destroy;
begin
  FFiles.Free;
  FPaths.Free;
  inherited;
end;

function TSourceMap.IsUser(const FileName: string): Boolean;
var
  D: string;
begin
  // Derleyicinin ürettiği kodun dosyası yoktur, adı "[TFatura]" gibidir
  if (FileName.Substring(1, 2) <> ':\') and not FileName.StartsWith('\\') then
    Exit(False);
  for D in FLib do
    if StartsText(D, FileName) then
      Exit(False);
  Result := True;
end;

function TSourceMap.FileIndex(const FileName: string): Integer;
var
  Key: string;
begin
  if not IsUser(FileName) then
    Exit(0);
  Key := FileName.ToLower;
  if not FFiles.TryGetValue(Key, Result) then
  begin
    Result := FPaths.Add(FileName);
    FFiles.Add(Key, Result);
  end;
end;

/// Geliştirici araçlarında görünen ad: Klasör\Birim.pas.ts
/// Chrome Pascal'ı bilmez, uzantısını tanımadığı dosyayı JSX sayar: TArray<TDate>
/// yazısını etiket sanıp dosyanın kalanında imleçle değer göstermez. TypeScript'te
/// generic yazımı aynıdır. Uzantının başka bir anlamı yoktur
function TSourceMap.TitleOf(const FileName: string): string;
begin
  if StartsText(FProject, FileName) then
    Result := FileName.Substring(FProject.Length)
  else
    Result := FileName.Replace(':', '');
  Result := Result + '.ts';
end;

/// file:///D:/Proje/output/Proje.debug/Birim.pas.ts
function TSourceMap.UrlOf(const Title: string): string;
var
  B: Byte;
  Path: string;
begin
  Path := TPath.Combine(FFolder, Title).Replace('\', '/');
  if Path.StartsWith('//') then
    Result := 'file:'
  else
    Result := 'file:///';
  for B in TEncoding.UTF8.GetBytes(Path) do
    if CharInSet(Char(B), ['A' .. 'Z', 'a' .. 'z', '0' .. '9', '/', ':', '.', '-', '_', '~', '(', ')', '+', ',', '@']) then
      Result := Result + Char(B)
    else
      Result := Result + '%' + IntToHex(B, 2);
end;

procedure TSourceMap.Save(const Title, Text: string);
var
  F: string;
begin
  F := TPath.Combine(FFolder, Title);
  TDirectory.CreateDirectory(TPath.GetDirectoryName(F));
  TFile.WriteAllBytes(F, TEncoding.UTF8.GetBytes(Text));
end;

/// Öncekinden farkı, base64 VLQ
procedure TSourceMap.Add(V, Field: Integer);
var
  D, B: Integer;
begin
  D := V - FPrev[Field];
  FPrev[Field] := V;
  if D < 0 then
    D := (-D shl 1) or 1
  else
    D := D shl 1;
  repeat
    B := D and 31;
    D := D shr 5;
    if D <> 0 then
      B := B or 32;
    FText := FText + BASE64[B + 1];
  until D = 0;
end;

procedure TSourceMap.Mark(Ofs: Integer; const FileName: string; Line, Col: Integer);
var
  F: Integer;
begin
  F := FileIndex(FileName);
  if F = 0 then
  begin
    Line := 1;
    Col := 1;
  end;
  if FText <> '' then
    FText := FText + ',';
  Add(Ofs, 0);
  Add(F, 1);
  Add(Line - 1, 2);
  Add(Col - 1, 3);
end;

/// Geliştirici araçlarında gösterilen metin. "Result := X" ve "E: Exception" TypeScript'te
/// etikettir, Chrome etiketin üzerinde imleçle değer göstermez. Noktasız bir addan sonra
/// gelen ":" aynı görünen COLON ile yazılır. "<>" de kimi yerde HTML sanılıp dosyanın
/// devamında değer gösterilmesini engelliyordu, ">" yerine GREATER yazılır. Satır ve
/// sütunlar değişmez. Seçenekler Chrome'un çözümleyicisiyle 9.289 adda denendi: değer
/// gösterilemeyenler %17'den %4'e indi
function ShownText(const S: string): string;
const
  COLON = #$A789; // chrome-extension\pascal.js de bilir
  GREATER = #$203A;
var
  I, J, Depth: Integer;
  Prev: Char;

  function Letter(I: Integer): Boolean;
  begin
    Result := (I <= Length(S)) and (S[I].IsLetterOrDigit or (S[I] = '_'));
  end;

  /// I'den sonraki Stop'un sonrası
  function After(const Stop: string): Integer;
  begin
    Result := PosEx(Stop, S, I);
    if Result = 0 then
      Result := Length(S) + 1
    else
      Inc(Result, Length(Stop));
  end;

begin
  Result := S;
  Prev := #0;  // boşluk ve açıklama dışındaki son karakter
  Depth := 0;
  I := 1;
  while I <= Length(S) do
    if S[I] = '{' then
      I := After('}')
    else if (S[I] = '(') and (S[I + 1] = '*') then
      I := After('*)')
    else if (S[I] = '/') and (S[I + 1] = '/') then
      I := After(#10)
    else if S[I] = '''' then
    begin
      Inc(I);
      while (I <= Length(S)) and not CharInSet(S[I], ['''', #13, #10]) do
        Inc(I);
      Inc(I);
      Prev := '''';
    end
    else if Letter(I) then
    begin
      while Letter(I) do
        Inc(I);
      J := I;
      // Parametre olarak yazılmış işlevin (Olay(procedure var ... begin) içi yeniden deyimdir
      if (J <= Length(S)) and CharInSet(S[J], [#13, #10]) then
        Depth := 0;
      while (J <= Length(S)) and CharInSet(S[J], [' ', #9]) do
        Inc(J);
      // İlk parametrenin (A: Integer) türü etiket sayılmaz
      if (J <= Length(S)) and (S[J] = ':') and (Prev <> '.') and ((Depth = 0) or (Prev = ';') or (S[J + 1] = '=')) then
        Result[J] := COLON;
      Prev := 'a';
    end
    else if (S[I] = '<') and (S[I + 1] = '>') then
    begin
      Result[I + 1] := GREATER;
      Prev := '>';
      Inc(I, 2);
    end
    else
    begin
      if CharInSet(S[I], ['(', '[']) then
        Inc(Depth)
      else if CharInSet(S[I], [')', ']']) and (Depth > 0) then
        Dec(Depth);
      if S[I] > ' ' then
        Prev := S[I];
      Inc(I);
    end;
end;

function TSourceMap.Url: string;
var
  Sources, Texts, Name: string;
  Text: string;
  I: Integer;
  Encoder: TBase64Encoding;
begin
  Text := '// Code of the Delphi run-time library; stepping skips it.' + #10;
  Sources := JsonText(UrlOf(LIB_TITLE));
  Texts := JsonText(Text);
  Save(LIB_TITLE, Text);
  for I := 1 to FPaths.Count - 1 do
  begin
    Name := TitleOf(FPaths[I]);
    Text := ShownText(ReadSource(FPaths[I]));
    Save(Name, Text);
    Sources := Sources + ',' + JsonText(UrlOf(Name));
    Texts := Texts + ',' + JsonText(Text);
  end;
  Encoder := TBase64Encoding.Create(0);
  try
    Result := 'data:application/json;base64,' + Encoder.Encode('{"version":3,"sources":[' + Sources +
      '],"sourcesContent":[' + Texts + '],"names":[],"ignoreList":[0],"x_google_ignoreList":[0],' +
      IfThen(Info <> '', '"x_wasmbuilder":' + Info + ',') + '"mappings":"' + FText + '"}');
  finally
    Encoder.Free;
  end;
end;

end.
