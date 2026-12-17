{ System.DateUtils içindeki, Windows'a bağlı parçaların WASM karşılıkları }

/// t anında (UTC, 1970'ten beri milisaniye) yerel saatin UTC'den farkı, dakika
function JsTz(T: Double): Double; external 'wasmbuilder' name 'tz';

type
  /// Tarayıcının saat dilimi
  TWasmTimeZone = class(TTimeZone)
  protected
    procedure DoGetOffsetsAndType(const ADateTime: TDateTime; out AOffset, ADstSave: Int64;
      out AType: TLocalTimeType); override;
    function DoGetDisplayName(const ADateTime: TDateTime; const ForceDaylight: Boolean): string; override;
    function DoGetID: string; override;
  end;

procedure TWasmTimeZone.DoGetOffsetsAndType(const ADateTime: TDateTime; out AOffset, ADstSave: Int64;
  out AType: TLocalTimeType);
var
  Year, Month, Day: Word;
  T, Jan, Jul, Before, After: Double;
  First, Second: Boolean;

  function Ms(const D: TDateTime): Double;
  begin
    Result := MilliSecondsBetween(D, UnixDateDelta);
    if D < UnixDateDelta then
      Result := -Result;
  end;

begin
  DecodeDate(ADateTime, Year, Month, Day);
  Jan := JsTz(Ms(EncodeDate(Year, 1, 1)));
  Jul := JsTz(Ms(EncodeDate(Year, 7, 1)));
  T := Ms(ADateTime);
  Before := JsTz(T - 86400000);
  After := JsTz(T + 86400000);
  First := JsTz(T - Before * 60000) = Before;
  Second := JsTz(T - After * 60000) = After;
  // Standart saat küçük olandır
  if Jul < Jan then
    Jan := Jul;
  AOffset := Round(Jan * 60);
  ADstSave := 0;
  if Before <> After then
    ADstSave := Round(Abs(Before - After) * 60);
  AType := lttStandard;
  if First and Second and (Before <> After) then
    AType := lttAmbiguous
  else if not First and not Second then
    AType := lttInvalid
  else
  begin
    if not First then
      Before := After;
    if Before > Jan then
    begin
      AType := lttDaylight;
      ADstSave := Round((Before - Jan) * 60);
    end;
  end;
end;

function TWasmTimeZone.DoGetDisplayName(const ADateTime: TDateTime; const ForceDaylight: Boolean): string;
begin
  raise ENotSupportedException.Create('TTimeZone.DisplayName');
end;

function TWasmTimeZone.DoGetID: string;
begin
  raise ENotSupportedException.Create('TTimeZone.ID');
end;

class constructor TTimeZone.Create;
begin
  FLocal := TWasmTimeZone.Create;
end;
