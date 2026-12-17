unit WC.Docs;

{ Bildirimin üstündeki /// açıklaması, deneme sayfası için. Sözcük çözümleyici yorumları
  atar; açıklama bu yüzden bildirimin satırından yukarı doğru kaynağın kendisinden okunur. }

interface

uses
  System.Generics.Collections;

type
  TDocs = class
  private
    FFiles: TDictionary<string, TArray<string>>;
    function Lines(const FileName: string): TArray<string>;
  public
    constructor Create;
    destructor Destroy; override;
    /// Line: bildirimin satırı (1'den başlar). Arada yalnızca [JSExport] gibi nitelik ve
    /// derleyici yönergesi bulunabilir. Açıklama yoksa boş
    function Comment(const FileName: string; Line: Integer): string;
  end;

implementation

uses
  System.SysUtils, System.IOUtils, WC.Lexer;

constructor TDocs.Create;
begin
  inherited;
  FFiles := TDictionary<string, TArray<string>>.Create;
end;

destructor TDocs.Destroy;
begin
  FFiles.Free;
  inherited;
end;

function TDocs.Lines(const FileName: string): TArray<string>;
begin
  if FFiles.TryGetValue(FileName, Result) then
    Exit;
  Result := [];
  // Derleyicinin ürettiği kodun dosyası yoktur
  if (FileName <> '') and TFile.Exists(FileName) then
    Result := ReadSource(FileName).Split([#10]);
  FFiles.Add(FileName, Result);
end;

/// Satırda yalnızca nitelik veya yönerge mi var? "[JSExport] function A: Integer;" başka bir
/// bildirimdir, onun açıklaması alttakine geçmemeli
function IsAttribute(const S: string): Boolean;
begin
  if S.StartsWith('[') then
    Result := S.Substring(S.LastIndexOf(']') + 1).Trim.StartsWith('//') or S.EndsWith(']')
  else
    Result := S.StartsWith('{$') and S.EndsWith('}');
end;

function TDocs.Comment(const FileName: string; Line: Integer): string;
var
  L: TArray<string>;
  S: string;
  I: Integer;
begin
  Result := '';
  if Line <= 0 then
    Exit;
  L := Lines(FileName);
  for I := Line - 2 downto 0 do
  begin
    if I > High(L) then
      Exit;
    S := L[I].Trim;
    if S.StartsWith('///') then
    begin
      S := S.Substring(3);
      if S.StartsWith(' ') then
        S := S.Substring(1);
      Result := S + #10 + Result;
    end
    else if (Result <> '') or not IsAttribute(S) then
      Break;
  end;
  Result := Result.TrimRight;
end;

end.
