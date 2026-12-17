{ System.SysUtils içindeki, Delphi kaynağı henüz doğrudan derlenemeyen (assembler,
  Windows çağrısı, sınıf yardımcısı kullanan) fonksiyonların WASM karşılıkları.
  Sonuçlar Delphi'nin Win64 derleyicisiyle karşılaştırılarak sınanmıştır.

  Buradaki "var" bildirimleri, Delphi'nin birim başlangıcında doldurduğu
  değişkenlere değer verir. FormatSettings'i derleyicinin kendisi yazar. }

var
  TrueBoolStrs: array of string = nil;
  FalseBoolStrs: array of string = nil;
  SysLocale: TSysLocale = (DefaultLCID: 0; PriLangID: 0; SubLangID: 0; FarEast: False; MiddleEast: False);

const
  // Büyük/küçük harf çiftleri: ilk harf, (son - ilk) * 2 + yalnızca ikişer mi, fark
  UPPER_MAP: array[0..401] of Word = (
    97, 50, 65504, 224, 44, 65504, 248, 12, 65504, 255, 0, 121, 257, 93, 65535,
    307, 9, 65535, 314, 29, 65535, 331, 89, 65535, 378, 9, 65535, 384, 0, 195,
    387, 5, 65535, 392, 0, 65535, 396, 0, 65535, 402, 0, 65535, 405, 0, 97,
    409, 0, 65535, 410, 0, 163, 414, 0, 130, 417, 9, 65535, 424, 0, 65535,
    429, 0, 65535, 432, 0, 65535, 436, 5, 65535, 441, 0, 65535, 445, 0, 65535,
    447, 0, 56, 454, 0, 65534, 457, 0, 65534, 460, 0, 65534, 462, 29, 65535,
    477, 0, 65457, 479, 33, 65535, 499, 0, 65534, 501, 0, 65535, 505, 77, 65535,
    547, 33, 65535, 572, 0, 65535, 578, 0, 65535, 583, 17, 65535, 592, 0, 10783,
    593, 0, 10780, 595, 0, 65326, 596, 0, 65330, 598, 2, 65331, 601, 0, 65334,
    603, 0, 65333, 608, 0, 65331, 611, 0, 65329, 616, 0, 65327, 617, 0, 65325,
    619, 0, 10743, 623, 0, 65325, 625, 0, 10749, 626, 0, 65323, 629, 0, 65322,
    637, 0, 10727, 640, 0, 65318, 643, 0, 65318, 648, 0, 65318, 649, 0, 65467,
    650, 2, 65319, 652, 0, 65465, 658, 0, 65317, 881, 5, 65535, 887, 0, 65535,
    891, 4, 130, 940, 0, 65498, 941, 4, 65499, 945, 32, 65504, 963, 16, 65504,
    972, 0, 65472, 973, 2, 65473, 983, 0, 65528, 985, 45, 65535, 1010, 0, 7,
    1016, 0, 65535, 1019, 0, 65535, 1072, 62, 65504, 1104, 30, 65456, 1121, 65, 65535,
    1163, 105, 65535, 1218, 25, 65535, 1231, 0, 65521, 1233, 165, 65535, 1377, 74, 65488,
    7545, 0, 35332, 7549, 0, 3814, 7681, 297, 65535, 7841, 189, 65535, 7936, 14, 8,
    7952, 10, 8, 7968, 14, 8, 7984, 14, 8, 8000, 10, 8, 8017, 13, 8,
    8032, 14, 8, 8048, 2, 74, 8050, 6, 86, 8054, 2, 100, 8056, 2, 128,
    8058, 2, 112, 8060, 2, 126, 8064, 14, 8, 8080, 14, 8, 8096, 14, 8,
    8112, 2, 8, 8115, 0, 9, 8131, 0, 9, 8144, 2, 8, 8160, 2, 8,
    8165, 0, 7, 8179, 0, 9, 8526, 0, 65508, 8560, 30, 65520, 8580, 0, 65535,
    9424, 50, 65510, 11312, 92, 65488, 11361, 0, 65535, 11365, 0, 54741, 11366, 0, 54744,
    11368, 9, 65535, 11379, 0, 65535, 11382, 0, 65535, 11393, 197, 65535, 11520, 74, 58272,
    42561, 61, 65535, 42595, 21, 65535, 42625, 45, 65535, 42787, 25, 65535, 42803, 121, 65535,
    42874, 5, 65535, 42879, 17, 65535, 42892, 0, 65535, 65345, 50, 65504);
  LOWER_MAP: array[0..401] of Word = (
    65, 50, 32, 192, 44, 32, 216, 12, 32, 256, 93, 1, 306, 9, 1,
    313, 29, 1, 330, 89, 1, 376, 0, 65415, 377, 9, 1, 385, 0, 210,
    386, 5, 1, 390, 0, 206, 391, 0, 1, 393, 2, 205, 395, 0, 1,
    398, 0, 79, 399, 0, 202, 400, 0, 203, 401, 0, 1, 403, 0, 205,
    404, 0, 207, 406, 0, 211, 407, 0, 209, 408, 0, 1, 412, 0, 211,
    413, 0, 213, 415, 0, 214, 416, 9, 1, 422, 0, 218, 423, 0, 1,
    425, 0, 218, 428, 0, 1, 430, 0, 218, 431, 0, 1, 433, 2, 217,
    435, 5, 1, 439, 0, 219, 440, 0, 1, 444, 0, 1, 452, 0, 2,
    455, 0, 2, 458, 0, 2, 461, 29, 1, 478, 33, 1, 497, 0, 2,
    500, 0, 1, 502, 0, 65439, 503, 0, 65480, 504, 77, 1, 544, 0, 65406,
    546, 33, 1, 570, 0, 10795, 571, 0, 1, 573, 0, 65373, 574, 0, 10792,
    577, 0, 1, 579, 0, 65341, 580, 0, 69, 581, 0, 71, 582, 17, 1,
    880, 5, 1, 886, 0, 1, 902, 0, 38, 904, 4, 37, 908, 0, 64,
    910, 2, 63, 913, 32, 32, 931, 16, 32, 975, 0, 8, 984, 45, 1,
    1015, 0, 1, 1017, 0, 65529, 1018, 0, 1, 1021, 4, 65406, 1024, 30, 80,
    1040, 62, 32, 1120, 65, 1, 1162, 105, 1, 1216, 0, 15, 1217, 25, 1,
    1232, 165, 1, 1329, 74, 48, 4256, 74, 7264, 7680, 297, 1, 7840, 189, 1,
    7944, 14, 65528, 7960, 10, 65528, 7976, 14, 65528, 7992, 14, 65528, 8008, 10, 65528,
    8025, 13, 65528, 8040, 14, 65528, 8072, 14, 65528, 8088, 14, 65528, 8104, 14, 65528,
    8120, 2, 65528, 8122, 2, 65462, 8124, 0, 65527, 8136, 6, 65450, 8140, 0, 65527,
    8152, 2, 65528, 8154, 2, 65436, 8168, 2, 65528, 8170, 2, 65424, 8172, 0, 65529,
    8184, 2, 65408, 8186, 2, 65410, 8188, 0, 65527, 8498, 0, 28, 8544, 30, 16,
    8579, 0, 1, 9398, 50, 26, 11264, 92, 48, 11360, 0, 1, 11362, 0, 54793,
    11363, 0, 61722, 11364, 0, 54809, 11367, 9, 1, 11373, 0, 54756, 11374, 0, 54787,
    11375, 0, 54753, 11378, 0, 1, 11381, 0, 1, 11392, 197, 1, 42560, 61, 1,
    42594, 21, 1, 42624, 45, 1, 42786, 25, 1, 42802, 121, 1, 42873, 5, 1,
    42877, 0, 30204, 42878, 17, 1, 42891, 0, 1, 65313, 50, 32);

{ --- tam sayılar --- }

function _IntToStr32(Value: Cardinal; Negative: Boolean): string;
begin
  Result := _StrUInt32(Value, Negative);
end;

function _IntToStr64(Value: UInt64; Negative: Boolean): string;
begin
  if Value <= High(Cardinal) then
    Exit(_StrUInt32(Cardinal(Value), Negative));
  Result := _StrUInt(Value, 0);
  if Negative then
    Result := '-' + Result;
end;

function _UInt64ToHexString(UValue: UInt64; Digits: Integer; NewLen: Integer; FillCh: Char): string;
var
  P: PChar;
  D: Integer;
begin
  if Digits < NewLen then
    Digits := NewLen;
  Result := StringOfChar(FillCh, Digits);
  P := PChar(Result);
  while NewLen > 0 do
  begin
    Dec(NewLen);
    Dec(Digits);
    D := Integer(UValue and 15);
    if D > 9 then
      Inc(D, 7);
    P[Digits] := Char(48 + D);
    UValue := UValue shr 4;
  end;
end;

function _UInt32ToHexString(UValue: UInt32; Digits: Integer; NewLen: Integer; FillCh: Char): string;
begin
  Result := _UInt64ToHexString(UValue, Digits, NewLen, FillCh);
end;

{ --- ondalık sayıdan metne --- }

/// Kuruş ayırıcısı, binlik ayırıcı ve basamaklar: 1.234,50
function WasmNumber(D: PChar; Count, Exp, Digits: Integer; Group: Boolean;
  const FS: TFormatSettings): string;
var
  I: Integer;

  procedure PutAt(Index: Integer);
  begin
    if (Index >= 0) and (Index < Count) then
      Result := Result + D[Index]
    else
      Result := Result + '0';
  end;

begin
  Result := '';
  if Digits > 17 then
    Digits := 17;
  if Exp <= 0 then
    Result := '0'
  else
    for I := 0 to Exp - 1 do
    begin
      PutAt(I);
      if Group and (I < Exp - 1) and ((Exp - 1 - I) mod 3 = 0) and (FS.ThousandSeparator <> #0) then
        Result := Result + FS.ThousandSeparator;
    end;
  if Digits = 0 then
    Exit;
  if FS.DecimalSeparator <> #0 then
    Result := Result + FS.DecimalSeparator;
  if Digits < 0 then
  begin
    if Exp < 0 then
      Result := Result + StringOfChar('0', -Exp);
    Exit;
  end;
  if Exp > 0 then
    for I := Exp to Exp + Digits - 1 do
      PutAt(I)
  else
    for I := Exp to Exp + Digits - 1 do
      PutAt(I);
end;

function WasmExponent(Count, Exp, Digits: Integer; Plus: Boolean): string;
var
  E: Integer;
  Num: string;
begin
  if Digits > 4 then
    Digits := 0;
  E := 0;
  if Count > 0 then
    E := Exp - 1;
  Result := 'E';
  if E < 0 then
    Result := 'E-'
  else if Plus then
    Result := 'E+';
  Num := _StrInt(Abs(E), 0);
  Result := Result + StringOfChar('0', Digits - Length(Num)) + Num;
end;

/// D: basamaklar, değer 0,DDD * 10^Exp. Precision: anlamlı basamak sınırı.
function WasmToText(D: PChar; Count, Exp: Integer; Neg: Boolean; Format: TFloatFormat;
  Precision, Digits: Integer; const FS: TFormatSettings): string;
var
  I, N, First: Integer;
  Pattern: string;
  Sci: Boolean;

  function DigitAt(Index: Integer): Char;
  begin
    Result := '0';
    if Index < Count then
      Result := D[Index];
  end;

begin
  Result := '';
  if (Exp = $7FF) or (Exp = $800) then
  begin
    if Neg then
      Result := '-';
    if Exp = $7FF then
      Exit(Result + 'INF');
    Exit(Result + 'NAN');
  end;
  if (Exp > Precision) and (Format <> ffExponent) then
    Format := ffGeneral;
  if Neg and (Format <> ffCurrency) then
    Result := '-';
  case Format of
    ffExponent:
      begin
        Result := Result + DigitAt(0) + FS.DecimalSeparator;
        for I := 1 to Precision - 1 do
          Result := Result + DigitAt(I);
        Result := Result + WasmExponent(Count, Exp, Digits, True);
      end;
    ffFixed, ffNumber:
      Result := Result + WasmNumber(D, Count, Exp, Digits, Format = ffNumber, FS);
    ffCurrency:
      begin
        // $: para birimi, 1: tutar
        if Neg then
          case FS.NegCurrFormat of
            0: Pattern := '($1)';
            1: Pattern := '-$1';
            2: Pattern := '$-1';
            3: Pattern := '$1-';
            4: Pattern := '(1$)';
            5: Pattern := '-1$';
            6: Pattern := '1-$';
            7: Pattern := '1$-';
            8: Pattern := '-1 $';
            9: Pattern := '-$ 1';
            10: Pattern := '1 $-';
            11: Pattern := '$ 1-';
            12: Pattern := '$ -1';
            13: Pattern := '1- $';
            14: Pattern := '($ 1)';
          else
            Pattern := '(1 $)';
          end
        else
          case FS.CurrencyFormat of
            0: Pattern := '$1';
            1: Pattern := '1$';
            2: Pattern := '$ 1';
          else
            Pattern := '1 $';
          end;
        for I := 1 to Length(Pattern) do
          if Pattern[I] = '$' then
            Result := Result + FS.CurrencyString
          else if Pattern[I] = '1' then
            Result := Result + WasmNumber(D, Count, Exp, Digits, True, FS)
          else
            Result := Result + Pattern[I];
      end;
  else
    // ffGeneral: gereksiz sıfır yazılmaz
    Sci := (Exp > Precision) or (Exp < -3);
    N := Exp;
    if Sci then
      N := 1;
    First := 0;
    if N > 0 then
      First := N;
    if N > 0 then
      for I := 0 to N - 1 do
        Result := Result + DigitAt(I)
    else
      Result := Result + '0';
    if Count > First then
    begin
      Result := Result + FS.DecimalSeparator;
      if N < 0 then
        Result := Result + StringOfChar('0', -N);
      for I := First to Count - 1 do
        Result := Result + D[I];
    end;
    if Sci then
      Result := Result + WasmExponent(Count, Exp, Digits, False);
  end;
end;

function FloatToStrF(Value: Extended; Format: TFloatFormat; Precision, Digits: Integer;
  const AFormatSettings: TFormatSettings): string;
var
  D: array[0..19] of Char;
  Count, Exp, Decimals: Integer;
  Neg: Boolean;
begin
  if Precision < 2 then
    Precision := 2
  else if Precision > 17 then
    Precision := 17;
  Decimals := Digits;
  if (Format = ffGeneral) or (Format = ffExponent) then
    Decimals := 9999;
  Count := _ExtDigits(Value, Precision, Decimals, @D[0], Exp, Neg);
  Result := WasmToText(@D[0], Count, Exp, Neg, Format, Precision, Digits, AFormatSettings);
end;

function CurrToStrF(Value: Currency; Format: TFloatFormat; Digits: Integer;
  const AFormatSettings: TFormatSettings): string;
var
  D: array[0..19] of Char;
  Count, Exp, Decimals: Integer;
  Neg: Boolean;
begin
  Decimals := Digits;
  if (Format = ffGeneral) or (Format = ffExponent) then
    Decimals := 9999;
  Count := _CurDigits(PInt64(@Value)^, Decimals, @D[0], Exp, Neg);
  Result := WasmToText(@D[0], Count, Exp, Neg, Format, 19, Digits, AFormatSettings);
end;

function FloatToStr(Value: Extended; const AFormatSettings: TFormatSettings): string;
begin
  Result := FloatToStrF(Value, ffGeneral, 15, 0, AFormatSettings);
end;

function CurrToStr(Value: Currency; const AFormatSettings: TFormatSettings): string;
begin
  Result := CurrToStrF(Value, ffGeneral, 0, AFormatSettings);
end;

{ --- FormatFloat, FormatCurr --- }

/// Format'ın "artı;eksi;sıfır" bölümlerinden Index'incinin başı; yoksa 1
function WasmSection(const Format: string; Index: Integer): Integer;
var
  I, N: Integer;
  Q: Char;
begin
  Result := 1;
  N := 0;
  I := 1;
  while (N < Index) and (I <= Length(Format)) do
  begin
    Q := Format[I];
    Inc(I);
    if Q = ';' then
      Inc(N)
    else if (Q = '"') or (Q = '''') then
    begin
      while (I <= Length(Format)) and (Format[I] <> Q) do
        Inc(I);
      Inc(I);
    end;
  end;
  if (N = Index) and (I <= Length(Format)) then
    Result := I;
end;

function WasmFormat(const Format: string; Sign: Integer; ExtValue: Double; CurValue: Int64;
  IsCurrency: Boolean; const FS: TFormatSettings): string;
var
  D: array[0..19] of Char;
  First, Last: Integer;       // bölümün sınırları
  Total, Point, MinInt, MinFrac: Integer;
  Group, Sci, Neg: Boolean;
  Count, Exp, Next, Place, Extra, I, Zeros, E: Integer;
  C, S: Char;
  Num: string;

  /// Bölümü tarar: basamak yerleri, virgülün yeri, zorunlu sıfırlar
  procedure Scan;
  var
    FirstZero, LastZero: Integer;
  begin
    Group := False;
    Sci := False;
    Total := 0;
    Point := -1;
    FirstZero := 32767;
    LastZero := 0;
    I := First;
    while (I <= Length(Format)) and (Format[I] <> ';') do
    begin
      C := Format[I];
      Inc(I);
      case C of
        ',': Group := True;
        '.':
          if Point < 0 then
            Point := Total;
        '"', '''':
          begin
            while (I <= Length(Format)) and (Format[I] <> C) do
              Inc(I);
            if I <= Length(Format) then
              Inc(I);
          end;
        'e', 'E':
          if (I <= Length(Format)) and ((Format[I] = '-') or (Format[I] = '+')) then
          begin
            Sci := True;
            Inc(I);
            while (I <= Length(Format)) and (Format[I] = '0') do
              Inc(I);
          end;
        '#': Inc(Total);
        '0':
          begin
            if Total < FirstZero then
              FirstZero := Total;
            Inc(Total);
            LastZero := Total;
          end;
      end;
    end;
    Last := I - 1;
    if Point < 0 then
      Point := Total;
    MinInt := Point - FirstZero;
    if MinInt < 0 then
      MinInt := 0;
    MinFrac := Point - LastZero;
    if MinFrac > 0 then
      MinFrac := 0;
  end;

  procedure Digit(Ch: Char);
  begin
    if Place = 0 then
      Result := Result + FS.DecimalSeparator;
    Result := Result + Ch;
    Dec(Place);
    if Group and (Place > 1) and (Place mod 3 = 0) then
      Result := Result + FS.ThousandSeparator;
  end;

  procedure NextDigit;
  begin
    if Next < Count then
    begin
      Digit(D[Next]);
      Inc(Next);
    end
    else if Place <= MinFrac then
      Dec(Place)
    else
      Digit('0');
  end;

begin
  First := WasmSection(Format, Sign);
  Scan;
  if Last < First then
  begin
    First := 1;
    Scan;
  end;

  if not Sci then
    E := Total - Point
  else
    E := 9999;
  if IsCurrency then
    Count := _CurDigits(CurValue, E, @D[0], Exp, Neg)
  else if Sci then
    Count := _ExtDigits(ExtValue, Total, E, @D[0], Exp, Neg)
  else
    Count := _ExtDigits(ExtValue, 17, E, @D[0], Exp, Neg);

  if (Format = '') or (Format[1] = ';') or (Exp >= 18) and not Sci or
     (Exp = $7FF) or (Exp = $800) then
  begin
    if IsCurrency then
    begin
      Count := _CurDigits(CurValue, 4, @D[0], Exp, Neg);
      Exit(WasmToText(@D[0], Count, Exp, Neg, ffGeneral, 19, 0, FS));
    end;
    Count := _ExtDigits(ExtValue, 15, 9999, @D[0], Exp, Neg);
    Exit(WasmToText(@D[0], Count, Exp, Neg, ffGeneral, 15, 0, FS));
  end;

  Result := '';
  if Neg and (First = 1) then
    Result := '-';
  Place := Point;
  Extra := 0;
  if not Sci then
  begin
    Extra := Exp - Point;
    if Extra >= 0 then
      Place := Exp;
  end;
  Next := 0;
  I := First;
  while I <= Last do
  begin
    C := Format[I];
    Inc(I);
    case C of
      '0', '#':
        if Extra < 0 then
        begin
          Inc(Extra);
          if Place <= MinInt then
            Digit('0')
          else
            Dec(Place);
        end
        else
        begin
          while Extra > 0 do
          begin
            NextDigit;
            Dec(Extra);
          end;
          NextDigit;
        end;
      '.', ',': ;
      '"', '''':
        begin
          while (I < Last) and (Format[I] <> C) do
          begin
            Result := Result + Format[I];
            Inc(I);
          end;
          Inc(I);
        end;
      'e', 'E':
        if (I <= Last) and ((Format[I] = '+') or (Format[I] = '-')) then
        begin
          S := Format[I];
          Inc(I);
          Zeros := 0;
          while (I <= Last) and (Format[I] = '0') do
          begin
            Inc(I);
            if Zeros < 4 then
              Inc(Zeros);
          end;
          E := Exp - Point;
          Result := Result + C;
          if E < 0 then
            Result := Result + '-'
          else if S = '+' then
            Result := Result + '+';
          Num := _StrInt(Abs(E), 0);
          Result := Result + StringOfChar('0', Zeros - Length(Num)) + Num;
        end
        else
          Result := Result + C;
    else
      Result := Result + C;
    end;
  end;
end;

function WasmSign(Value: Double): Integer;
begin
  Result := 2;
  if Value > 0 then
    Result := 0
  else if Value < 0 then
    Result := 1;
end;

function FormatFloat(const Format: string; Value: Extended;
  const AFormatSettings: TFormatSettings): string;
begin
  Result := WasmFormat(Format, WasmSign(Value), Value, 0, False, AFormatSettings);
end;

function FormatCurr(const Format: string; Value: Currency;
  const AFormatSettings: TFormatSettings): string;
begin
  Result := WasmFormat(Format, WasmSign(Value), 0, PInt64(@Value)^, True, AFormatSettings);
end;

{ --- metinden ondalık sayıya --- }

/// INF, NAN yazımları
function WasmSpecial(P: PChar; var Value: Extended): Boolean;
var
  S: string;
begin
  S := UpperCase(string(P));
  Result := True;
  if S = 'NAN' then
    PInt64(@Value)^ := Int64($FFF8000000000000)
  else if (S = 'INF') or (S = '+INF') then
    PInt64(@Value)^ := $7FF0000000000000
  else if S = '-INF' then
    PInt64(@Value)^ := Int64($FFF0000000000000)
  else
    Result := False;
end;

function TextToFloat(const S: string; var Value: Extended;
  const AFormatSettings: TFormatSettings): Boolean;
var
  P, Start: PChar;
  V: Extended;
  IntCount, FracCount, Power, E, N: Integer;
  Neg, NegE: Boolean;

  function ReadDigits: Integer;
  var
    L: UInt64;
  begin
    Result := 0;
    if V = 0 then
    begin
      // İlk 19 basamak tam sayı olarak toplanır, yuvarlama olmaz
      L := 0;
      while (P^ >= '0') and (P^ <= '9') and (L <= UInt64(1844674407370955152)) do
      begin
        L := L * 10 + UInt64(Ord(P^) - 48);
        Inc(P);
        Inc(Result);
      end;
      V := L;
    end;
    while (P^ >= '0') and (P^ <= '9') do
    begin
      V := V * 10;
      V := V + Ord(P^) - 48;
      Inc(P);
      Inc(Result);
    end;
  end;

begin
  P := PChar(S);
  while P^ = ' ' do
    Inc(P);
  if P^ = #0 then
    Exit(False);
  Start := P;
  Neg := P^ = '-';
  if Neg or (P^ = '+') then
    Inc(P);
  if P^ = #0 then
    Exit(False);
  V := 0;
  Power := 0;
  FracCount := 0;
  IntCount := ReadDigits;
  if P^ = AFormatSettings.DecimalSeparator then
  begin
    Inc(P);
    FracCount := ReadDigits;
    Power := -FracCount;
  end;
  if (P^ = 'e') or (P^ = 'E') then
  begin
    Inc(P);
    NegE := P^ = '-';
    if NegE or (P^ = '+') then
      Inc(P);
    E := 0;
    N := 0;
    while (P^ >= '0') and (P^ <= '9') do
    begin
      Inc(N);
      E := E * 10 + Ord(P^) - 48;
      if E > 1024 then
      begin
        E := 1024;
        Break;
      end;
      Inc(P);
    end;
    if N = 0 then
      Exit(False);
    if NegE then
      E := -E;
    Inc(Power, E);
  end;
  Result := False;
  if IntCount + FracCount > 0 then
  begin
    while P^ = ' ' do
      Inc(P);
    if P^ = #0 then
    begin
      if (V <> 0) and (Power < 632) then
        V := Power10(V, Power)
      else if V <> 0 then
        PInt64(@V)^ := $7FF0000000000000;
      if Neg then
        V := -V;
      Value := V;
      Result := Abs(V) <= 1.7976931348623157E308;
    end;
  end;
  if not Result then
    Result := WasmSpecial(Start, Value);
end;

function TextToFloat(const S: string; var Value: Double;
  const AFormatSettings: TFormatSettings): Boolean;
var
  V: Extended;
begin
  V := 0;
  Result := TextToFloat(S, V, AFormatSettings);
  Value := V;
end;

{ Currency ondalık sayıya çevrilmeden, basamak basamak okunur. }
function TextToFloat(const S: string; var Value: Currency;
  const AFormatSettings: TFormatSettings): Boolean;
var
  P: PChar;
  Digits: string;
  IntCount, E, I, Code: Integer;
  U: UInt64;
  Neg, NegE, Up: Boolean;

  procedure Read;
  begin
    while (P^ >= '0') and (P^ <= '9') do
    begin
      Digits := Digits + P^;
      Inc(P);
    end;
  end;

begin
  Result := False;
  P := PChar(S);
  while P^ = ' ' do
    Inc(P);
  Neg := P^ = '-';
  if Neg or (P^ = '+') then
    Inc(P);
  if P^ = #0 then
    Exit;
  Digits := '';
  Read;
  IntCount := Length(Digits);
  if P^ = AFormatSettings.DecimalSeparator then
  begin
    Inc(P);
    Read;
  end;
  E := 0;
  if (P^ = 'e') or (P^ = 'E') then
  begin
    Inc(P);
    NegE := P^ = '-';
    if NegE or (P^ = '+') then
      Inc(P);
    while (P^ >= '0') and (P^ <= '9') do
    begin
      if E < 100000 then
        E := E * 10 + Ord(P^) - 48;
      Inc(P);
    end;
    if NegE then
      E := -E;
  end;
  if Digits = '' then
    Exit;
  while P^ = ' ' do
    Inc(P);
  if P^ <> #0 then
    Exit;

  Inc(IntCount, E + 4); // 10000 ile çarpılı değerin tam kısmı
  if IntCount < 0 then
  begin
    Digits := '';
    IntCount := 0;
  end;
  I := 1;
  while (I <= Length(Digits)) and (Digits[I] = '0') do
    Inc(I);
  if I > Length(Digits) then
    U := 0
  else
  begin
    if IntCount > Length(Digits) + 20 then
      Exit;
    Digits := Digits + StringOfChar('0', IntCount - Length(Digits));
    U := 0;
    if IntCount > 0 then
    begin
      U := _ValUInt64(Copy(Digits, 1, IntCount), Code);
      if Code <> 0 then
        Exit;
    end;
    if U > UInt64($8000000000000000) then
      Exit;
    if (IntCount < Length(Digits)) and (Digits[IntCount + 1] >= '5') then
    begin
      Up := (Digits[IntCount + 1] > '5') or (U and 1 <> 0);
      for I := IntCount + 2 to Length(Digits) do
        if Digits[I] <> '0' then
          Up := True;
      if Up then
        Inc(U);
    end;
  end;
  if U > UInt64($7FFFFFFFFFFFFFFF) + UInt64(Ord(Neg)) then
    Exit;
  if Neg then
    PInt64(@Value)^ := -Int64(U)
  else
    PInt64(@Value)^ := Int64(U);
  Result := True;
end;

{ --- metin --- }

function TrimLeft(const S: string): string;
var
  I: Integer;
begin
  I := 1;
  while (I <= Length(S)) and (S[I] <= ' ') do
    Inc(I);
  if I = 1 then
    Result := S
  else
    Result := Copy(S, I, MaxInt);
end;

function TrimRight(const S: string): string;
var
  N: Integer;
begin
  N := Length(S);
  while (N > 0) and (S[N] <= ' ') do
    Dec(N);
  if N = Length(S) then
    Result := S
  else
    Result := Copy(S, 1, N);
end;

function Trim(const S: string): string;
var
  I, N: Integer;
begin
  N := Length(S);
  while (N > 0) and (S[N] <= ' ') do
    Dec(N);
  I := 1;
  while (I <= N) and (S[I] <= ' ') do
    Inc(I);
  if (I = 1) and (N = Length(S)) then
    Result := S
  else
    Result := Copy(S, I, N - I + 1);
end;

function WasmMapChar(C: Integer; Map: PWord; Count: Integer): Integer;
var
  Lo, Hi, Mid, First, Span: Integer;
begin
  Result := C;
  Lo := 0;
  Hi := Count div 3 - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    First := Map[Mid * 3];
    Span := Map[Mid * 3 + 1];
    if C < First then
      Hi := Mid - 1
    else if C > First + Span div 2 then
      Lo := Mid + 1
    else
    begin
      if not Odd(Span) or not Odd(C - First) then
        Result := (C + Map[Mid * 3 + 2]) and $FFFF;
      Exit;
    end;
  end;
end;

function AnsiUpperCase(const S: string): string;
var
  I: Integer;
  P: PChar;
begin
  Result := S;
  UniqueString(Result);
  P := PChar(Result);
  for I := 0 to Length(S) - 1 do
    P[I] := Char(WasmMapChar(Ord(P[I]), PWord(@UPPER_MAP[0]), Length(UPPER_MAP)));
end;

function AnsiLowerCase(const S: string): string;
var
  I: Integer;
  P: PChar;
begin
  Result := S;
  UniqueString(Result);
  P := PChar(Result);
  for I := 0 to Length(S) - 1 do
    P[I] := Char(WasmMapChar(Ord(P[I]), PWord(@LOWER_MAP[0]), Length(LOWER_MAP)));
end;

function CompareStr(const S1, S2: string): Integer;
var
  I, N: Integer;
begin
  N := Length(S1);
  if Length(S2) < N then
    N := Length(S2);
  for I := 1 to N do
    if S1[I] <> S2[I] then
      Exit(Ord(S1[I]) - Ord(S2[I]));
  Result := Length(S1) - Length(S2);
end;

function LastDelimiter(const Delimiters, S: string): Integer;
begin
  Result := Length(S);
  while (Result > 0) and ((S[Result] = #0) or (Pos(S[Result], Delimiters) = 0)) do
    Dec(Result);
end;

function StringReplace(const Source, OldPattern, NewPattern: string; Flags: TReplaceFlags): string;
var
  Text, Old: string;
  From, At, First, N, Len, OldLen, Put: Integer;
begin
  if (Source = '') or (OldPattern = '') then
    Exit(Source);
  Text := Source;
  Old := OldPattern;
  if rfIgnoreCase in Flags then
  begin
    Text := AnsiUpperCase(Text);
    Old := AnsiUpperCase(Old);
  end;
  First := Pos(Old, Text);
  if First = 0 then
    Exit(Source);
  // Önce sayılır, sonra sonuç tek seferde tam boyunda ayrılır
  OldLen := Length(Old);
  Len := Length(NewPattern);
  N := 1;
  if rfReplaceAll in Flags then
  begin
    At := Pos(Old, Text, First + OldLen);
    while At > 0 do
    begin
      Inc(N);
      At := Pos(Old, Text, At + OldLen);
    end;
  end;
  SetLength(Result, Length(Source) + N * (Len - OldLen));
  Put := 0;
  From := 1;
  At := First;
  while N > 0 do
  begin
    Move(PChar(Source)[From - 1], PChar(Result)[Put], (At - From) * 2);
    Inc(Put, At - From);
    Move(PChar(NewPattern)^, PChar(Result)[Put], Len * 2);
    Inc(Put, Len);
    From := At + OldLen;
    Dec(N);
    if N > 0 then
      At := Pos(Old, Text, From);
  end;
  Move(PChar(Source)[From - 1], PChar(Result)[Put], (Length(Source) - From + 1) * 2);
end;

{ --- tarih --- }

function WasmPad(Value, Width: Integer): string;
begin
  Result := _StrInt(Value, 0);
  while Length(Result) < Width do
    Result := '0' + Result;
end;

/// S'nin I'den başlayan parçası, büyük/küçük harf ayırmadan Word mü
function WasmAt(const S: string; I: Integer; const Word: string): Boolean;
begin
  Result := UpperCase(Copy(S, I, Length(Word))) = Word;
end;

function WasmDateText(const Format: string; DateTime: TDateTime; const FS: TFormatSettings;
  Level: Integer): string;
var
  I, N, Start, P: Integer;
  C, Token, Last: Char;
  Year, Month, Day, Hour, Min, Sec, MSec: Word;
  Half, Quoted: Boolean;

  /// Aynı harfin art arda sayısı
  procedure Count;
  begin
    N := 1;
    while (I <= Length(Format)) and (Format[I] = C) do
    begin
      Inc(I);
      Inc(N);
    end;
  end;

begin
  Result := '';
  if Level > 2 then
    Exit;
  DecodeDate(DateTime, Year, Month, Day);
  DecodeTime(DateTime, Hour, Min, Sec, MSec);
  Last := ' ';
  Half := False;
  I := 1;
  while I <= Length(Format) do
  begin
    C := Format[I];
    Inc(I);
    Token := UpCase(C);
    if (Token >= 'A') and (Token <= 'Z') then
    begin
      // hh:mm yazımında mm dakikadır
      if (Token = 'M') and (Last = 'H') then
        Token := 'N';
      Last := Token;
    end;
    case Token of
      'Y':
        begin
          Count;
          if N <= 2 then
            Result := Result + WasmPad(Year mod 100, 2)
          else
            Result := Result + WasmPad(Year, 4);
        end;
      'M':
        begin
          Count;
          if N <= 2 then
            Result := Result + WasmPad(Month, N)
          else if N = 3 then
            Result := Result + FS.ShortMonthNames[Month]
          else
            Result := Result + FS.LongMonthNames[Month];
        end;
      'D':
        begin
          Count;
          if N <= 2 then
            Result := Result + WasmPad(Day, N)
          else if N = 3 then
            Result := Result + FS.ShortDayNames[DayOfWeek(DateTime)]
          else if N = 4 then
            Result := Result + FS.LongDayNames[DayOfWeek(DateTime)]
          else if N = 5 then
            Result := Result + WasmDateText(FS.ShortDateFormat, DateTime, FS, Level + 1)
          else
            Result := Result + WasmDateText(FS.LongDateFormat, DateTime, FS, Level + 1);
        end;
      'H':
        begin
          Count;
          // Arkada AM/PM varsa 12 saatlik yazım
          Quoted := False;
          P := I;
          while P <= Length(Format) do
          begin
            Token := UpCase(Format[P]);
            if (Token = 'A') and not Quoted then
            begin
              if WasmAt(Format, P, 'AM/PM') or WasmAt(Format, P, 'A/P') or
                 WasmAt(Format, P, 'AMPM') then
                Half := True;
              Break;
            end;
            if Token = 'H' then
              Break;
            if (Token = '"') or (Token = '''') then
              Quoted := not Quoted;
            Inc(P);
          end;
          P := Hour;
          if Half then
            if P = 0 then
              P := 12
            else if P > 12 then
              Dec(P, 12);
          if N > 2 then
            N := 2;
          Result := Result + WasmPad(P, N);
        end;
      'N', 'S':
        begin
          Count;
          if N > 2 then
            N := 2;
          if Token = 'N' then
            Result := Result + WasmPad(Min, N)
          else
            Result := Result + WasmPad(Sec, N);
        end;
      'Z':
        begin
          Count;
          if N > 3 then
            N := 3;
          Result := Result + WasmPad(MSec, N);
        end;
      'T':
        begin
          Count;
          if N = 1 then
            Result := Result + WasmDateText(FS.ShortTimeFormat, DateTime, FS, Level + 1)
          else
            Result := Result + WasmDateText(FS.LongTimeFormat, DateTime, FS, Level + 1);
        end;
      'C':
        begin
          Count;
          Result := Result + WasmDateText(FS.ShortDateFormat, DateTime, FS, Level + 1);
          if Hour + Min + Sec + MSec <> 0 then
            Result := Result + ' ' + WasmDateText(FS.LongTimeFormat, DateTime, FS, Level + 1);
        end;
      'A':
        begin
          P := I - 1;
          if WasmAt(Format, P, 'AM/PM') then
          begin
            if Hour >= 12 then
              Inc(P, 3);
            Result := Result + Copy(Format, P, 2);
            Inc(I, 4);
            Half := True;
          end
          else if WasmAt(Format, P, 'A/P') then
          begin
            if Hour >= 12 then
              Inc(P, 2);
            Result := Result + Copy(Format, P, 1);
            Inc(I, 2);
            Half := True;
          end
          else if WasmAt(Format, P, 'AMPM') then
          begin
            if Hour >= 12 then
              Result := Result + FS.TimePMString
            else
              Result := Result + FS.TimeAMString;
            Inc(I, 3);
            Half := True;
          end
          else if WasmAt(Format, P, 'AAAA') then
          begin
            Result := Result + FS.LongDayNames[DayOfWeek(DateTime)];
            Inc(I, 3);
          end
          else if WasmAt(Format, P, 'AAA') then
          begin
            Result := Result + FS.ShortDayNames[DayOfWeek(DateTime)];
            Inc(I, 2);
          end
          else
            Result := Result + C;
        end;
      'G', 'E':
        // Japon/Tayvan takvimi: yanlış sonuç vermektense durur
        raise ENotSupportedException.Create('FormatDateTime: G, E');
      '/':
        if FS.DateSeparator <> #0 then
          Result := Result + FS.DateSeparator;
      ':':
        if FS.TimeSeparator <> #0 then
          Result := Result + FS.TimeSeparator;
      '"', '''':
        begin
          Start := I;
          while (I <= Length(Format)) and (Format[I] <> C) do
            Inc(I);
          Result := Result + Copy(Format, Start, I - Start);
          Inc(I);
        end;
    else
      Result := Result + C;
    end;
  end;
end;

procedure DateTimeToString(var Result: string; const Format: string; DateTime: TDateTime;
  const AFormatSettings: TFormatSettings);
begin
  if Format = '' then
    Result := WasmDateText('C', DateTime, AFormatSettings, 1)
  else
    Result := WasmDateText(Format, DateTime, AFormatSettings, 1);
end;

function TryStrToFloat(const S: string; out Value: Double;
  const AFormatSettings: TFormatSettings): Boolean;
var
  V: Extended;
begin
  Result := TextToFloat(S, V, AFormatSettings);
  if Result then
    Value := V;
end;

function TryStrToFloat(const S: string; out Value: Single;
  const AFormatSettings: TFormatSettings): Boolean;
var
  V: Extended;
begin
  Result := TextToFloat(S, V, AFormatSettings);
  // Sonsuz geçerlidir, Single'a sığmayan sayı değildir
  if Result and (Abs(V) > Single.MaxValue) and (Abs(V) <= Double.MaxValue) then
    Result := False;
  if Result then
    Value := V;
end;

var
  WasmBaked: TFormatSettings;        // derlemeyi yapan bilgisayarınki
  WasmHasBaked: Boolean = False;

/// Adı verilen dilin biçimleri (boş ad: geçerli dil); WasmUnpackLocale okur
function JsLocale(const Name: string): string; external 'wasmbuilder' name 'locale';

/// Yükleyicideki localeText'in #1 ile ayrılmış sonucu; boşsa derleyen bilgisayarın ayarı
function WasmUnpackLocale(const S: string): TFormatSettings;
var
  P, I: Integer;

  function Next: string;
  var
    Start: Integer;
  begin
    Start := P;
    while (P <= Length(S)) and (S[P] <> #1) do
      Inc(P);
    Result := Copy(S, Start, P - Start);
    Inc(P);
  end;

begin
  Result := WasmBaked;
  if S = '' then
    Exit;
  P := 1;
  Result.CurrencyString := Next;
  Result.CurrencyFormat := StrToInt(Next);
  Result.NegCurrFormat := StrToInt(Next);
  Result.CurrencyDecimals := StrToInt(Next);
  Result.DecimalSeparator := Next[1];
  Result.ThousandSeparator := Next[1];
  Result.ListSeparator := Next[1];
  Result.DateSeparator := Next[1];
  Result.TimeSeparator := Next[1];
  Result.ShortDateFormat := Next;
  Result.LongDateFormat := Next;
  Result.ShortTimeFormat := Next;
  Result.LongTimeFormat := Next;
  Result.TimeAMString := Next;
  Result.TimePMString := Next;
  for I := 1 to 12 do
    Result.ShortMonthNames[I] := Next;
  for I := 1 to 12 do
    Result.LongMonthNames[I] := Next;
  for I := 1 to 7 do
    Result.ShortDayNames[I] := Next;
  for I := 1 to 7 do
    Result.LongDayNames[I] := Next;
end;

/// Yükleyici, initialization bölümlerinden önce ve wasm.locale değişince çağırır
procedure _SetLocale(const Language, Formats: string);
begin
  if not WasmHasBaked then
  begin
    WasmBaked := FormatSettings;
    WasmHasBaked := True;
  end;
  WasmLanguage := Language;
  FormatSettings := WasmUnpackLocale(Formats);
end;

class function TFormatSettings.Create(const LocaleName: string): TFormatSettings;
begin
  Result := WasmUnpackLocale(JsLocale(LocaleName));
end;

/// Büyük/küçük harf eşleşmesi Windows'taki gibi i = I, ama İ ve ı ayrıdır
/// Türkçe ve Azericede i/İ ile ı/I eşleşir
function WasmCase(const S: string; Upper: Boolean): string;
var
  I: Integer;
  Dotted: Boolean;
begin
  Dotted := (WasmLanguage = 'tr') or (WasmLanguage = 'az');
  if Upper then
    Result := AnsiUpperCase(S)
  else
    Result := AnsiLowerCase(S);
  if Dotted then
    for I := 1 to Length(S) do
      if Upper then
      begin
        if S[I] = 'i' then
          Result[I] := #$130
        else if S[I] = #$131 then
          Result[I] := 'I';
      end
      else if S[I] = 'I' then
        Result[I] := #$131
      else if S[I] = #$130 then
        Result[I] := 'i';
end;

function TStringHelper.ToUpper(LocaleID: TLocaleID): string;
begin
  Result := WasmCase(Self, True);
end;

function TStringHelper.ToLower(LocaleID: TLocaleID): string;
begin
  Result := WasmCase(Self, False);
end;

function TStringHelper.EndsWith(const Value: string; IgnoreCase: Boolean): Boolean;
var
  S: string;
begin
  if Value = '' then
    Exit(True);
  if System.Length(Value) > System.Length(Self) then
    Exit(False);
  S := System.Copy(Self, System.Length(Self) - System.Length(Value) + 1, System.Length(Value));
  if IgnoreCase then
    Result := AnsiSameText(S, Value)
  else
    Result := S = Value;
end;

class function TStringHelper.StartsText(const ASubText, AText: string): Boolean;
begin
  Result := (System.Length(ASubText) <= System.Length(AText)) and
    AnsiSameText(System.Copy(AText, 1, System.Length(ASubText)), ASubText);
end;

function TStringHelper.ToUpperInvariant: string;
begin
  Result := AnsiUpperCase(Self);
end;

function TStringHelper.ToLowerInvariant: string;
begin
  Result := AnsiLowerCase(Self);
end;

{ --- saat --- }

function JsNow: Double; external 'wasmbuilder' name 'now';

/// Gün ve günün milisaniyesi
function WasmNow(out Msec: Integer): Integer;
var
  T: Double;
begin
  T := JsNow;
  Result := Trunc(T / 86400000);
  Msec := Trunc(T - Result * 86400000.0);
  Inc(Result, 25569);
end;

function Now: TDateTime;
var
  D, M: Integer;
begin
  D := WasmNow(M);
  Result := D + M / MSecsPerDay;
end;

function Date: TDateTime;
var
  M: Integer;
begin
  Result := WasmNow(M);
end;

function Time: TDateTime;
var
  M: Integer;
begin
  WasmNow(M);
  Result := M / MSecsPerDay;
end;

function CurrentYear: Word;
var
  Y, M, D: Word;
begin
  DecodeDate(Date, Y, M, D);
  Result := Y;
end;

{ --- Format --- }

procedure WasmFormatError(const Format: string; Missing: Boolean);
var
  S: string;
begin
  S := Copy(Format, 1, 31);
  // Format'ın kendisi çağrılmaz: iletilerde yalnızca bir %s vardır
  if Missing then
    raise EConvertError.Create(StringReplace(SArgumentMissing, '%s', S, []))
  else
    raise EConvertError.Create(StringReplace(SInvalidFormat, '%s', S, []));
end;

function WasmFormatFloat(const Arg: TVarRec; Kind: Char; Precision: Integer;
  const FS: TFormatSettings): string;
var
  D: array[0..19] of Char;
  Count, Exp, Digits: Integer;
  Neg: Boolean;
  Fmt: TFloatFormat;
begin
  Digits := 3;
  if (Kind = 'G') or (Kind = 'E') then
  begin
    if Cardinal(Precision) > 18 then
      Precision := 15;
    Fmt := ffGeneral;
    if Kind = 'E' then
      Fmt := ffExponent;
  end
  else
  begin
    Digits := Precision;
    if Cardinal(Precision) > 18 then
    begin
      Digits := 2;
      if Kind = 'M' then
        Digits := FS.CurrencyDecimals;
    end;
    Precision := 18;
    Fmt := ffFixed;
    if Kind = 'N' then
      Fmt := ffNumber
    else if Kind = 'M' then
      Fmt := ffCurrency;
  end;
  if Arg.VType = vtExtended then
    Exit(FloatToStrF(Arg.VExtended^, Fmt, Precision, Digits, FS));
  Count := Digits;
  if Fmt in [ffGeneral, ffExponent] then
    Count := 9999;
  Count := _CurDigits(PInt64(Arg.VCurrency)^, Count, @D[0], Exp, Neg);
  // Currency'de anlamlı basamak sınırına bakılmaz
  Result := WasmToText(@D[0], Count, Exp, Neg, Fmt, 19, Digits, FS);
end;

/// Delphi kaynağındaki WideFormatBuf ile aynı kurallar
procedure FmtStr(var Result: string; const Format: string; const Args: array of const;
  const AFormatSettings: TFormatSettings);
var
  R, S, Sign: string;
  I, Start, Len, Index, Width, Precision, Max: Integer;
  Left: Boolean;
  Kind: Char;

  function Number: Integer;
  var
    V: Int64;
  begin
    V := 0;
    while (I <= Len) and (Format[I] >= '0') and (Format[I] <= '9') do
    begin
      V := V * 10 + Ord(Format[I]) - 48;
      if V > MaxInt then
        WasmFormatError(Format, False);
      Inc(I);
    end;
    Result := V;
  end;

  function IsDigit: Boolean;
  begin
    Result := (I <= Len) and (Format[I] >= '0') and (Format[I] <= '9');
  end;

  /// "*": değer listeden alınır
  function Star: Integer;
  begin
    if Index > High(Args) then
      WasmFormatError(Format, True);
    Result := 0;
    if Args[Index].VType = vtInteger then
      Result := Args[Index].VInteger
    else if (Args[Index].VType = vtInt64) and (Args[Index].VInt64^ <= MaxInt) and
            (Args[Index].VInt64^ >= -2147483648) then
      Result := Args[Index].VInt64^
    else
      WasmFormatError(Format, False);
    Inc(Index);
  end;

  procedure Need(Ok: Boolean);
  begin
    if not Ok then
      WasmFormatError(Format, False);
  end;

begin
  R := '';
  Len := Length(Format);
  Index := -1;
  I := 1;
  while I <= Len do
  begin
    Start := I;
    while (I <= Len) and (Format[I] <> '%') do
      Inc(I);
    if I > Start then
      R := R + Copy(Format, Start, I - Start);
    Inc(I);
    if I > Len then
      Break;
    if Format[I] = '%' then
    begin
      R := R + '%';
      Inc(I);
      Continue;
    end;
    Width := -1;
    Precision := -1;
    Inc(Index);
    if IsDigit then
    begin
      Max := Number;
      if (I <= Len) and (Format[I] = ':') then
      begin
        Inc(I);
        Index := Max;
      end
      else
        Width := Max;
    end
    else if Format[I] = ':' then
    begin
      Index := 0;
      Inc(I);
    end;
    Left := (I <= Len) and (Format[I] = '-');
    if Left then
      Inc(I);
    if (I <= Len) and (Format[I] = '*') then
    begin
      Width := -2;
      Inc(I);
    end
    else if IsDigit then
      Width := Number;
    if (I <= Len) and (Format[I] = '.') then
    begin
      Inc(I);
      if I > Len then
        Break;
      if Format[I] = '*' then
      begin
        Precision := -2;
        Inc(I);
      end
      else if IsDigit then
        Precision := Number;
    end;
    if I > Len then
      Break;
    Kind := UpCase(Format[I]);
    if (Kind < 'A') or (Kind > 'Z') then
      Break;
    Inc(I);
    if Width = -2 then
    begin
      Width := Star;
      if Width < 0 then
      begin
        Left := not Left;
        Width := -Width;
      end;
    end;
    if Precision = -2 then
      Precision := Star;
    if Index > High(Args) then
      WasmFormatError(Format, True);

    S := '';
    case Args[Index].VType of
      vtInteger:
        case Kind of
          'D': S := IntToStr(Args[Index].VInteger);
          'U': S := UIntToStr(Cardinal(Args[Index].VInteger));
          'X': S := IntToHex(Args[Index].VInteger, 0);
        else
          Need(False);
        end;
      vtInt64:
        case Kind of
          'D': S := IntToStr(Args[Index].VInt64^);
          'U': S := UIntToStr(UInt64(Args[Index].VInt64^));
          'X': S := IntToHex(Args[Index].VInt64^, 0);
        else
          Need(False);
        end;
      vtExtended, vtCurrency:
        begin
          Need((Kind = 'G') or (Kind = 'E') or (Kind = 'F') or (Kind = 'N') or (Kind = 'M'));
          S := WasmFormatFloat(Args[Index], Kind, Precision, AFormatSettings);
          Precision := 0;
        end;
      vtPointer:
        begin
          Need(Kind = 'P');
          S := IntToHex(Integer(Args[Index].VPointer), 8);
        end;
      vtWideChar:
        S := Args[Index].VWideChar;
      vtChar:
        S := Char(Ord(Args[Index].VChar));
      vtPWideChar:
        S := Args[Index].VPWideChar;
      vtString:
        S := string(Args[Index].VString^);
      vtPChar:
        S := string(Args[Index].VPChar);
      vtAnsiString:
        S := string(AnsiString(Args[Index].VAnsiString));
      vtUnicodeString:
        S := PString(@Args[Index].VUnicodeString)^;
      vtVariant:
        // Variant kullanmayan program System.Variants'ı içine almasın
        if Assigned(_VarText) then
          S := _VarText(Args[Index].VVariant)
        else
          Need(False);
    else
      Need(False);
    end;
    if Args[Index].VType in [vtWideChar, vtChar, vtPWideChar, vtPChar, vtString, vtAnsiString, vtUnicodeString, vtVariant] then
    begin
      Need(Kind = 'S');
      if (Precision > -1) and (Length(S) > Precision) then
        S := Copy(S, 1, Precision);
      Precision := 0;
    end;

    Sign := '';
    if (Kind <> 'S') and (S <> '') and (S[1] = '-') then
    begin
      Sign := '-';
      Delete(S, 1, 1);
    end;
    if Precision > Length(S) then
      S := StringOfChar('0', Precision - Length(S)) + S;
    S := Sign + S;
    if Length(S) < Width then
      if Left then
        S := S + StringOfChar(' ', Width - Length(S))
      else
        S := StringOfChar(' ', Width - Length(S)) + S;
    R := R + S;
  end;
  Result := R;
end;

{ --- exception --- }

/// Derleyicinin ürettiği denetimler
procedure _RunError(Code: Integer);
begin
  case Code of
    1: raise EDivByZero.Create(SDivByZero);
    3: raise EInvalidCast.Create(SInvalidCast);
    4: raise EAbstractError.Create(SAbstractError);
    7: raise EIntfCastError.Create(SIntfCastError);
    8: raise EInvalidPointer.Create(SInvalidPointer);
    9: raise ERangeError.Create(SRangeError);
  else
    raise EAccessViolation.Create(SAccessViolationNoArg);
  end;
end;

/// Assert'in koşulu sağlanmadı
procedure _AssertFail(const Msg, FileName: string; Line: Integer);
var
  S: string;
begin
  S := Msg;
  if S = '' then
    S := SAssertionFailed;
  raise EAssertionFailed.CreateFmt(SAssertError, [S, FileName, Line]);
end;

/// raise'den hemen önce
procedure _Raising(E: TObject);
begin
  if E is Exception then
    Exception(E).RaisingException(nil);
end;

/// Pascal'da yakalanmayan exception JavaScript'e böyle geçer: sınıf, satır sonu, ileti
function _ErrorText(E: TObject): string;
begin
  if E is Exception then
    Result := E.ClassName + #10 + Exception(E).Message
  else
    Result := E.ClassName + #10;
  E.Free;
end;

/// JavaScript fonksiyonunun hatası Pascal'a böyle geçer
function _NewError(const Msg: string): TObject;
begin
  Result := Exception.Create(Msg);
end;
procedure OutOfMemoryError;
begin
  raise EOutOfMemory.Create(SOutOfMemory);
end;

{ --- TEncoding ---
  Windows'un kod sayfası tablolarını (WasmAnsiPage...) derleyici yazar: önce $80..$FF
  baytlarının harfleri, sonra #0'a kadar (harf, bayt) çiftleri: tabloda olmayan ama
  Windows'un benzerine çevirdiği harfler. }

function MakeWord(A, B: Byte): Word;
begin
  Result := A or B shl 8;
end;

type
  TWasmPage = record
    CodePage: Cardinal;
    Table: PChar;
  end;

var
  WasmPages: array[0..2] of TWasmPage = ((CodePage: 0; Table: nil), (CodePage: 0; Table: nil), (CodePage: 0; Table: nil));

procedure WasmUsePage(Index: Integer; CodePage: Cardinal; const Table: string);
begin
  WasmPages[Index].CodePage := CodePage;
  WasmPages[Index].Table := PChar(Table);
end;

procedure WasmUsePages;
begin
  WasmUsePage(0, WasmACP, WasmAnsiPage);
  WasmUsePage(1, 20127, WasmAsciiPage);
  WasmUsePage(2, 28591, WasmLatinPage);
end;

function WasmPage(CodePage: Cardinal): PChar;
var
  I: Integer;
begin
  for I := 0 to 2 do
    if WasmPages[I].CodePage = CodePage then
      Exit(WasmPages[I].Table);
  Result := nil;
end;

/// Harfin kod sayfasındaki baytı; yoksa Windows gibi '?'
function WasmCharToByte(C: Char; Table: PChar): Byte;
var
  I: Integer;
begin
  if C < #$80 then
    Exit(Ord(C));
  if (C <= #$FF) and (Table[Ord(C) - $80] = C) then
    Exit(Ord(C));
  for I := 0 to 127 do
    if Table[I] = C then
      Exit(I + $80);
  if (C >= #$FF01) and (C <= #$FF5E) then
    Exit(Ord(C) - $FEE0);
  Inc(Table, 128);
  while Table^ <> #0 do
  begin
    if Table^ = C then
      Exit(Ord(Table[1]));
    Inc(Table, 2);
  end;
  Result := Ord('?');
end;

function WasmEncode(CodePage: Cardinal; Src: PChar; Count: Integer; Dst: PByte; Room: Integer): Integer;
var
  I: Integer;
  T: PChar;
begin
  if CodePage = CP_UTF8 then
    Exit(_ToUtf8(Src, Count, Dst, Room));
  if Dst <> nil then
  begin
    if Room < Count then
      Exit(0);
    T := WasmPage(CodePage);
    for I := 0 to Count - 1 do
      Dst[I] := WasmCharToByte(Src[I], T);
  end;
  Result := Count;
end;

function WasmDecode(CodePage, Flags: Cardinal; Src: PByte; Count: Integer; Dst: PChar; Room: Integer): Integer;
var
  I: Integer;
  T: PChar;
begin
  if CodePage = CP_UTF8 then
    Exit(_FromUtf8(Src, Count, Dst, Room, Flags <> 0));
  if Dst <> nil then
  begin
    if Room < Count then
      Exit(0);
    T := WasmPage(CodePage);
    for I := 0 to Count - 1 do
      if Src[I] < $80 then
        Dst[I] := Char(Src[I])
      else
        Dst[I] := T[Src[I] - $80];
  end;
  Result := Count;
end;

constructor TMBCSEncoding.Create;
begin
  WasmUsePage(0, WasmACP, WasmAnsiPage);
  Create(WasmACP, 0, 0);
end;

constructor TMBCSEncoding.Create(CodePage: Integer);
begin
  WasmUsePages;
  Create(CodePage, 0, 0);
end;

constructor TMBCSEncoding.Create(CodePage, MBToWCharFlags, WCharToMBFlags: Integer);
begin
  inherited Create;
  if CodePage = 0 then
    FCodePage := WasmACP
  else
    FCodePage := CodePage;
  FMBToWCharFlags := MBToWCharFlags;
  FWCharToMBFlags := WCharToMBFlags;
  if FCodePage = CP_UTF8 then
    FMaxCharSize := 4
  else if WasmPage(FCodePage) <> nil then
    FMaxCharSize := 1
  else
    raise EEncodingError.CreateRes(@SInvalidCodePage);
  FIsSingleByte := FMaxCharSize = 1;
  FUseBOM := True;
end;

function TMBCSEncoding.GetByteCount(Chars: PChar; CharCount: Integer): Integer;
begin
  Result := WasmEncode(FCodePage, Chars, CharCount, nil, 0);
end;

function TMBCSEncoding.GetBytes(Chars: PChar; CharCount: Integer; Bytes: PByte; ByteCount: Integer): Integer;
begin
  if ByteCount = 0 then
    Bytes := nil;
  Result := WasmEncode(FCodePage, Chars, CharCount, Bytes, ByteCount);
end;

function TMBCSEncoding.GetCharCount(Bytes: PByte; ByteCount: Integer): Integer;
begin
  Result := WasmDecode(FCodePage, FMBToWCharFlags, Bytes, ByteCount, nil, 0);
end;

function TMBCSEncoding.GetChars(Bytes: PByte; ByteCount: Integer; Chars: PChar; CharCount: Integer): Integer;
begin
  if CharCount = 0 then
    Chars := nil;
  Result := WasmDecode(FCodePage, FMBToWCharFlags, Bytes, ByteCount, Chars, CharCount);
end;

function TMBCSEncoding.IsBufferValid(const Bytes: Pointer; ByteCount: Integer): Boolean;
var
  I: Integer;
begin
  if CodePage = CP_UTF8 then
    Exit(TEncoding.UTF8.IsBufferValid(Bytes, ByteCount));
  if CodePage = 20127 then
    for I := 0 to ByteCount - 1 do
      if PByte(Bytes)[I] > $7F then
        Exit(False);
  Result := True;
end;

class function TEncoding.GetANSI: TEncoding;
begin
  if FANSIEncoding = nil then
    FANSIEncoding := TMBCSEncoding.Create;
  Result := FANSIEncoding;
end;

class function TEncoding.GetASCII: TEncoding;
begin
  if FASCIIEncoding = nil then
  begin
    WasmUsePage(1, 20127, WasmAsciiPage);
    FASCIIEncoding := TMBCSEncoding.Create(20127, 0, 0);
  end;
  Result := FASCIIEncoding;
end;

class function TEncoding.GetDefault: TEncoding;
begin
  Result := ANSI;
end;

{ --- Windows'un dil sıralaması (CompareString) ---
  WasmSort'ta her harf için iki sayı durur:
    ağırlık, aksan + harf boyu * 256
    0, aksan        birleşen işaret: öncekinin aksanına eklenir
    1, ağırlık      tire ve kesme: yalnızca gerisi eşitse bakılır
    2, yer          birkaç harf gibi sıralanan (æ, ß): WasmSortExtra'da }

type
  TWasmSort = record
    P: PChar;
    Left: Integer;      // kalan harf
    Extra: PChar;       // açılan harfin kalanı
    ExtraLeft: Integer;
    Weight, Accent, Size: Integer;
  end;

function WasmSortSlot(C: Integer): Integer;
begin
  if C <= $24F then Result := C - 1
  else if C < $300 then Result := -1
  else if C <= $36F then Result := C - $300 + $24F
  else if C < $1E00 then Result := -1
  else if C <= $1EFF then Result := C - $1E00 + $2BF
  else if C < $2000 then Result := -1
  else if C <= $206F then Result := C - $2000 + $3BF
  else if C < $20A0 then Result := -1
  else if C <= $20BF then Result := C - $20A0 + $42F
  else if C < $2100 then Result := -1
  else if C <= $214F then Result := C - $2100 + $44F
  else if (C >= $FB00) and (C <= $FB06) then Result := C - $FB00 + $49F
  else Result := -1;
end;

/// Sıradaki ağırlığı okur; metin bittiyse False
function WasmSortNext(var S: TWasmSort; IgnoreCase: Boolean): Boolean;
var
  I, W, X: Integer;
  T: PChar;
begin
  T := PChar(WasmSort);
  S.Weight := -1;
  while True do
  begin
    if S.ExtraLeft > 0 then
    begin
      if S.Weight >= 0 then
        Break;
      S.Weight := Ord(S.Extra[0]);
      X := Ord(S.Extra[1]);
      S.Accent := X and $FF;
      S.Size := X shr 8;
      Inc(S.Extra, 2);
      Dec(S.ExtraLeft);
      Continue;
    end;
    if S.Left = 0 then
      Break;
    I := WasmSortSlot(Ord(S.P^));
    if I < 0 then
    begin
      if S.P^ <> #0 then
      begin
        if S.Weight >= 0 then
          Break;
        S.Weight := $10000 + Ord(S.P^);
        S.Accent := 2;
        S.Size := 2;
      end;
    end
    else
    begin
      W := Ord(T[I * 2]);
      X := Ord(T[I * 2 + 1]);
      if W = 0 then
        S.Accent := (S.Accent + X) and $FF
      else if W > 1 then
      begin
        if S.Weight >= 0 then
          Break;
        if W = 2 then
        begin
          S.Extra := PChar(WasmSortExtra) + X;
          S.ExtraLeft := Ord(S.Extra^);
          Inc(S.Extra);
        end
        else
        begin
          S.Weight := W;
          S.Accent := X and $FF;
          S.Size := X shr 8;
        end;
      end;
    end;
    Inc(S.P);
    Dec(S.Left);
  end;
  Result := S.Weight >= 0;
  if Result and IgnoreCase then
    S.Size := 2 + (S.Size - 2) and not $18;
end;

/// Sıradaki tire/kesme: önündeki ağırlık sayısı ve kendi ağırlığı
function WasmSortMark(var P: PChar; var Left, Before: Integer; out Mark: Integer): Boolean;
var
  I, W: Integer;
begin
  while Left > 0 do
  begin
    I := WasmSortSlot(Ord(P^));
    Inc(P);
    Dec(Left);
    if I < 0 then
      Inc(Before)
    else
    begin
      W := Ord(WasmSort[I * 2 + 1]);
      Mark := Ord(WasmSort[I * 2 + 2]);
      if W = 1 then
        Exit(True);
      if W = 2 then
        Inc(Before, Ord(WasmSortExtra[Mark + 1]))
      else if W > 2 then
        Inc(Before);
    end;
  end;
  Result := False;
end;

function WasmCompare(P1: PChar; L1: Integer; P2: PChar; L2: Integer; IgnoreCase: Boolean;
  IgnoreAccent: Boolean = False): Integer;
var
  A, B: TWasmSort;
  Accent, Size, N1, N2, M1, M2: Integer;
  HasA, HasB: Boolean;
begin
  FillChar(A, SizeOf(A), 0);
  FillChar(B, SizeOf(B), 0);
  A.P := P1;
  A.Left := L1;
  B.P := P2;
  B.Left := L2;
  Accent := 0;
  Size := 0;
  while True do
  begin
    HasA := WasmSortNext(A, IgnoreCase);
    HasB := WasmSortNext(B, IgnoreCase);
    if not (HasA and HasB) then
    begin
      if HasA <> HasB then
        Exit(Ord(HasA) - Ord(HasB));
      Break;
    end;
    if A.Weight <> B.Weight then
      if A.Weight < B.Weight then Exit(-1) else Exit(1);
    if Accent = 0 then
      Accent := A.Accent - B.Accent;
    if Size = 0 then
      Size := A.Size - B.Size;
  end;
  if IgnoreAccent then
    Accent := 0;
  if Accent = 0 then
    Accent := Size;
  if Accent <> 0 then
    if Accent < 0 then Exit(-1) else Exit(1);
  N1 := 0;
  N2 := 0;
  while True do
  begin
    HasA := WasmSortMark(P1, L1, N1, M1);
    HasB := WasmSortMark(P2, L2, N2, M2);
    if not (HasA and HasB) then
      Exit(Ord(HasA) - Ord(HasB));
    // Daha geride duran önce gelir
    if N1 <> N2 then
      if N1 > N2 then Exit(-1) else Exit(1);
    if M1 <> M2 then
      if M1 < M2 then Exit(-1) else Exit(1);
  end;
end;

function AnsiCompareStr(const S1, S2: string): Integer;
begin
  Result := WasmCompare(PChar(S1), Length(S1), PChar(S2), Length(S2), False);
end;

function AnsiSameStr(const S1, S2: string): Boolean;
begin
  Result := AnsiCompareStr(S1, S2) = 0;
end;

function AnsiCompareText(const S1, S2: string): Integer;
begin
  Result := WasmCompare(PChar(S1), Length(S1), PChar(S2), Length(S2), True);
end;

function AnsiSameText(const S1, S2: string): Boolean;
begin
  Result := AnsiCompareText(S1, S2) = 0;
end;

function AnsiStrComp(S1, S2: PWideChar): Integer;
begin
  Result := WasmCompare(S1, StrLen(S1), S2, StrLen(S2), False);
end;

function AnsiStrIComp(S1, S2: PWideChar): Integer;
begin
  Result := WasmCompare(S1, StrLen(S1), S2, StrLen(S2), True);
end;

function AnsiStrLComp(S1, S2: PWideChar; MaxLen: Cardinal): Integer;
begin
  Result := WasmCompare(S1, MaxLen, S2, MaxLen, False);
end;

function AnsiStrLIComp(S1, S2: PWideChar; MaxLen: Cardinal): Integer;
begin
  Result := WasmCompare(S1, MaxLen, S2, MaxLen, True);
end;

class function TStringHelper.InternalCompare(const StrA: string; IndexA: Integer; const StrB: string;
  IndexB, LengthA, LengthB: Integer; Options: TCompareOptions; LocaleID: TLocaleID): Integer;
begin
  if Options - [coLingIgnoreCase, coIgnoreCase, coLingIgnoreDiacritic, coIgnoreNonSpace] <> [] then
    raise ENotSupportedException.Create('TCompareOptions');
  if LengthA > StrA.Length - IndexA then
    LengthA := StrA.Length - IndexA;
  if LengthB > StrB.Length - IndexB then
    LengthB := StrB.Length - IndexB;
  Result := WasmCompare(PChar(StrA) + IndexA, LengthA, PChar(StrB) + IndexB, LengthB,
    Options * [coLingIgnoreCase, coIgnoreCase] <> [], Options * [coLingIgnoreDiacritic, coIgnoreNonSpace] <> []);
end;

/// SetString(Metin, PAnsiChar, Boy): Windows'un kod sayfasından çevirir
procedure _SetAnsi(out S: string; Buffer: PAnsiChar; Len: Integer);
begin
  if Len <= 0 then
    Exit;
  SetLength(S, Len);
  if Buffer = nil then
    Exit;
  WasmUsePages;
  WasmDecode(WasmACP, 0, PByte(Buffer), Len, PChar(S), Len);
end;

/// Delphi'deki gövde goto kullanıyor
function StringToGUID(const S: string): TGUID;
var
  I, P, K, D: Integer;
  B: Byte;
  Ok: Boolean;
begin
  Ok := (Length(S) = 38) and (S[1] = '{') and (S[10] = '-') and (S[15] = '-') and (S[20] = '-') and
    (S[25] = '-') and (S[38] = '}');
  for I := 0 to 15 do
    if Ok then
    begin
      P := GUIDHexIndexes[I] + 1;
      B := 0;
      for K := 0 to 1 do
      begin
        D := Ord(S[P + K]);
        case Char(D) of
          '0'..'9': Dec(D, 48);
          'A'..'F': Dec(D, 55);
          'a'..'f': Dec(D, 87);
        else
          Ok := False;
        end;
        B := B shl 4 or D and 15;
      end;
      PByte(@Result)[I] := B;
    end;
  if not Ok then
    raise EConvertError.CreateResFmt(@SInvalidGUID, [S]);
end;

{ --- iş parçacığı kilitleri: WASM'da tek iş parçacığı vardır --- }

constructor TMultiReadExclusiveWriteSynchronizer.Create;
begin
  inherited Create;
end;

destructor TMultiReadExclusiveWriteSynchronizer.Destroy;
begin
  inherited Destroy;
end;

function TMultiReadExclusiveWriteSynchronizer.BeginWrite: Boolean;
begin
  Result := True;
end;

procedure TMultiReadExclusiveWriteSynchronizer.EndWrite;
begin
end;

procedure TMultiReadExclusiveWriteSynchronizer.BeginRead;
begin
end;

procedure TMultiReadExclusiveWriteSynchronizer.EndRead;
begin
end;

/// Tarayıcıda dosya sistemi yoktur
function FileExists(const FileName: string; FollowLink: Boolean): Boolean;
begin
  Result := False;
end;

function DirectoryExists(const Directory: string; FollowLink: Boolean): Boolean;
begin
  Result := False;
end;

/// Delphi burada işletim sistemi hatalarını exception'a bağlar
class constructor Exception.Create;
begin
end;

{ --- AnsiString ile string arası (bkz. WC.Parser: AnsiCall) --- }

procedure WasmCheckPage(CP: Cardinal);
begin
  WasmUsePages;
  if (CP <> CP_UTF8) and (WasmPage(CP) = nil) then
    raise ENotSupportedException.CreateFmt('Code page %d', [CP]);
end;

function _AnsiFromStr(P, CP: Integer): Integer;
var
  N, Len: Integer;
begin
  if P = 0 then
    Exit(0);
  WasmCheckPage(CP);
  Len := PInteger(P - 4)^;
  N := WasmEncode(CP, PChar(P), Len, nil, 0);
  Result := _AnsiNew(N, CP);
  WasmEncode(CP, PChar(P), Len, PByte(Result), N);
end;

function _StrFromAnsi(P: Integer): Integer;
var
  N, Len, CP: Integer;
begin
  if P = 0 then
    Exit(0);
  CP := PWord(P - 14)^;
  WasmCheckPage(CP);
  Len := PInteger(P - 4)^;
  N := WasmDecode(CP, 0, PByte(P), Len, nil, 0);
  Result := _StrNew(N);
  WasmDecode(CP, 0, PByte(P), Len, PChar(Result), N);
end;

function _AnsiToCP(P, CP: Integer): Integer;
var
  S: Integer;
begin
  if (P = 0) or (PWord(P - 14)^ = CP) then
    Exit(_AddRef(P));
  S := _StrFromAnsi(P);
  Result := _AnsiFromStr(S, CP);
  _StrRelease(S);
end;

/// RawByteString: kod sayfaları farklı olabilir
function _AnsiCompareAny(A, B: Integer): Integer;
var
  X, Y: Integer;
begin
  if (A = 0) or (B = 0) or (PWord(A - 14)^ = PWord(B - 14)^) then
    Exit(_AnsiCompare(A, B));
  X := _StrFromAnsi(A);
  Y := _StrFromAnsi(B);
  Result := _StrCompare(X, Y);
  _StrRelease(X);
  _StrRelease(Y);
end;
