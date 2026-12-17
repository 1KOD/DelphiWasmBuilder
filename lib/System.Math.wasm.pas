{ System.Math içindeki, gövdesi yalnızca Windows/Linux için yazılmış
  fonksiyonların WASM karşılıkları. WASM her zaman en yakına yuvarlar. }

function SetRoundMode(const RoundMode: TRoundingMode): TRoundingMode;
begin
  Result := rmNearest;
end;

function GetRoundMode: TRoundingMode;
begin
  Result := rmNearest;
end;
