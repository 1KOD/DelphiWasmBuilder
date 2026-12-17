// System.Generics.Defaults'un WASM karşılıkları. Delphi'deki varsayılan
// karşılaştırıcılar elle kurulmuş işaretçi tablolarıdır; burada sınıflar kullanılır.
// Sonuçlar (sıra, hash) Delphi ile aynıdır.

type
  PObject = ^TObject;

function WasmHash(P: PByte; Len: Integer; Seed: Cardinal): Integer;
var
  H: Cardinal;
begin
  H := Seed;
  while Len > 0 do
  begin
    H := (H xor P^) * $01000193;
    Inc(P);
    Dec(Len);
  end;
  Result := Integer(H);
end;

const
  WASM_SEED = Cardinal($811C9DC5);

function WasmHashFloat(V: Double): Integer;
var
  M: Extended;
  E: Integer;
begin
  Frexp(V, M, E);
  if M = 0 then
    M := Abs(M);
  Result := WasmHash(@M, SizeOf(M), WASM_SEED);
  Result := WasmHash(@E, SizeOf(E), Cardinal(Result));
end;

/// Bellekteki baytların karşılaştırılması; 1, 2, 4 baytta değer olarak
function WasmCompareBytes(L, R: Pointer; Size: Integer): Integer;
begin
  case Size of
    1: Result := PByte(L)^ - PByte(R)^;
    2: Result := PWord(L)^ - PWord(R)^;
    4: Result := Ord(PCardinal(L)^ > PCardinal(R)^) - Ord(PCardinal(L)^ < PCardinal(R)^);
  else
    Result := BinaryCompare(L, R, Size);
    if Size = 8 then
      Result := Ord(Result > 0) - Ord(Result < 0);
  end;
end;

function WasmLen(P: Pointer): Integer;
begin
  if P = nil then
    Result := 0
  else
    Result := PInteger(PByte(P) - 4)^;
end;

function WasmSameObject(L, R: TObject): Boolean;
begin
  if L <> nil then
    Result := L.Equals(R)
  else if R <> nil then
    Result := R.Equals(L)
  else
    Result := True;
end;

type
  TWasmComparer<T> = class(TInterfacedObject, IComparer<T>)
  public
    class var FDefault: IComparer<T>;
    class function Get: Pointer; static;
    function Compare(const Left, Right: T): Integer;
  end;

  TWasmEquality<T> = class(TInterfacedObject, IEqualityComparer<T>)
  public
    class var FDefault: IEqualityComparer<T>;
    class function Get: Pointer; static;
    function Equals(const Left, Right: T): Boolean; reintroduce;
    function GetHashCode(const Value: T): Integer; reintroduce;
  end;

class function TWasmComparer<T>.Get: Pointer;
begin
  if FDefault = nil then
    FDefault := TWasmComparer<T>.Create;
  Result := Pointer(FDefault);
end;

function TWasmComparer<T>.Compare(const Left, Right: T): Integer;
var
  L, R, N: Integer;
begin
  case GetTypeKind(T) of
    tkInteger, tkEnumeration, tkWChar, tkInt64, tkFloat, tkPointer, tkClassRef:
      Result := __Compare(Left, Right);
    tkUString:
      Result := CompareStr(PString(@Left)^, PString(@Right)^);
    tkClass:
      if WasmSameObject(PObject(@Left)^, PObject(@Right)^) then
        Result := 0
      else
        Result := WasmCompareBytes(@Left, @Right, 4);
    tkInterface, tkProcedure:
      Result := WasmCompareBytes(@Left, @Right, 4);
    tkMethod:
      if PMethod(@Left)^ < PMethod(@Right)^ then
        Result := -1
      else
        Result := Ord(PMethod(@Left)^ > PMethod(@Right)^);
    tkDynArray:
      begin
        L := WasmLen(PPointer(@Left)^);
        R := WasmLen(PPointer(@Right)^);
        N := L;
        if R < N then
          N := R;
        Result := BinaryCompare(PPointer(@Left)^, PPointer(@Right)^, N * __ElemSize(T));
        if Result = 0 then
          Result := Ord(L > R) - Ord(L < R);
      end;
  else
    Result := WasmCompareBytes(@Left, @Right, SizeOf(T));
  end;
end;

class function TWasmEquality<T>.Get: Pointer;
begin
  if FDefault = nil then
    FDefault := TWasmEquality<T>.Create;
  Result := Pointer(FDefault);
end;

function TWasmEquality<T>.Equals(const Left, Right: T): Boolean;
var
  N: Integer;
begin
  case GetTypeKind(T) of
    tkInteger, tkEnumeration, tkWChar, tkInt64, tkFloat, tkPointer, tkClassRef, tkUString, tkInterface,
    tkProcedure:
      Result := __Equal(Left, Right);
    tkClass:
      Result := WasmSameObject(PObject(@Left)^, PObject(@Right)^);
    tkDynArray:
      begin
        N := WasmLen(PPointer(@Left)^);
        Result := (N = WasmLen(PPointer(@Right)^)) and
          CompareMem(PPointer(@Left)^, PPointer(@Right)^, N * __ElemSize(T));
      end;
  else
    Result := CompareMem(@Left, @Right, SizeOf(T));
  end;
end;

function TWasmEquality<T>.GetHashCode(const Value: T): Integer;
begin
  case GetTypeKind(T) of
    tkUString:
      Result := WasmHash(PPointer(@Value)^, Length(PString(@Value)^) * 2, WASM_SEED);
    tkClass:
      if PObject(@Value)^ = nil then
        Result := 42
      else
        Result := PObject(@Value)^.GetHashCode;
    tkDynArray:
      Result := WasmHash(PPointer(@Value)^, WasmLen(PPointer(@Value)^) * __ElemSize(T), WASM_SEED);
    tkFloat:
      if __IsCurrency(T) then
        Result := WasmHash(@Value, 8, WASM_SEED)
      else if SizeOf(T) = 4 then
        Result := WasmHashFloat(PSingle(@Value)^)
      else
        Result := WasmHashFloat(PDouble(@Value)^);
  else
    Result := WasmHash(@Value, SizeOf(T), WASM_SEED);
  end;
end;

class function TComparer<T>._Default: Pointer;
begin
  Result := TWasmComparer<T>.Get;
end;

class function TComparer<T>.Construct(const Comparison: TComparison<T>): IComparer<T>;
begin
  Result := TDelegatedComparer<T>.Create(Comparison);
end;

class function TEqualityComparer<T>._Default: Pointer;
begin
  Result := TWasmEquality<T>.Get;
end;

class function TEqualityComparer<T>.Construct(
  const EqualityComparison: TEqualityComparison<T>;
  const Hasher: THasher<T>): IEqualityComparer<T>;
begin
  Result := TDelegatedEqualityComparer<T>.Create(EqualityComparison, Hasher);
end;
