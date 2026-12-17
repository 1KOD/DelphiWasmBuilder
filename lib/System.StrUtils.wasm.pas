{ System.StrUtils içindeki, Delphi kaynağı henüz doğrudan derlenemeyen
  fonksiyonların WASM karşılıkları. }

function DupeString(const AText: string; ACount: Integer): string;
begin
  Result := '';
  while ACount > 0 do
  begin
    Result := Result + AText;
    Dec(ACount);
  end;
end;
