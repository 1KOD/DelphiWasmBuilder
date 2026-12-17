{ Delphi'deki gövde "goto" ve doğrudan 4 baytlık okuma kullanıyor. Aynı hesap (Bob
  Jenkins'in kamuya açık lookup3 algoritması) baytları tek tek okuyarak yazıldı. }

class function THashBobJenkins.HashLittle(const Data; Len, InitVal: Integer): Integer;
var
  P: PByte;
  V: array[0..2] of Cardinal;
  A, B, C: Cardinal;
  I: Integer;

  function Rot(X, K: Cardinal): Cardinal; inline;
  begin
    Result := (X shl K) or (X shr (32 - K));
  end;

begin
  A := $DEADBEEF + Cardinal(Len) + Cardinal(InitVal);
  B := A;
  C := A;
  P := @Data;
  if Len = 0 then
    Exit(Integer(C));
  while True do
  begin
    V[0] := 0;
    V[1] := 0;
    V[2] := 0;
    for I := 0 to 11 do
      if I < Len then
        V[I shr 2] := V[I shr 2] or Cardinal(P[I]) shl ((I and 3) * 8);
    A := A + V[0];
    B := B + V[1];
    C := C + V[2];
    if Len <= 12 then
      Break;
    A := (A - C) xor Rot(C, 4);
    C := C + B;
    B := (B - A) xor Rot(A, 6);
    A := A + C;
    C := (C - B) xor Rot(B, 8);
    B := B + A;
    A := (A - C) xor Rot(C, 16);
    C := C + B;
    B := (B - A) xor Rot(A, 19);
    A := A + C;
    C := (C - B) xor Rot(B, 4);
    B := B + A;
    Inc(P, 12);
    Dec(Len, 12);
  end;
  C := (C xor B) - Rot(B, 14);
  A := (A xor C) - Rot(C, 11);
  B := (B xor A) - Rot(A, 25);
  C := (C xor B) - Rot(B, 16);
  A := (A xor C) - Rot(C, 4);
  B := (B xor A) - Rot(A, 14);
  C := (C xor B) - Rot(B, 24);
  Result := Integer(C);
end;
