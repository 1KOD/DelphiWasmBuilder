// System.Variants'ın WebAssembly eki. Hesap, karşılaştırma ve dönüşüm kuralları
// Delphi kurulumundaki System.Variants kaynağından derlenir; burada yalnızca
// derleyicinin çağırdığı ince geçişler vardır.

/// Windows'un hata metinleri burada yok; yalnızca bilinmeyen hata numarasında sorulur
function SysErrorMessage(Code: Integer): string;
begin
  Result := '';
end;

/// Variant alanı ömrünü doldurdu / baytları kopyalandı (bkz. System._Finalize)
procedure _VarDrop(P: Integer);
begin
  _VarClear(PVarData(P)^);
end;

procedure _VarKeep(P: Integer);
var
  Old: TVarData;
begin
  // Kopya kendi payını alır; baytlar eski sahibinindir
  Old := PVarData(P)^;
  PVarData(P)^.VType := varEmpty;
  _VarCopy(PVarData(P)^, Old);
end;

function _VarOfOrd(const V: Int64; T: Integer): Variant;
begin
  _VarClear(TVarData(Result));
  TVarData(Result).VType := T;
  TVarData(Result).VInt64 := V;
end;

function _VarOfBool(V: Boolean): Variant;
begin
  _VarFromBool(TVarData(Result), V);
end;

function _VarOfReal(const V: Double): Variant;
begin
  _VarFromDouble(TVarData(Result), V);
end;

function _VarOfDate(const V: TDateTime): Variant;
begin
  _VarFromDate(TVarData(Result), V);
end;

function _VarOfCurr(const V: Currency): Variant;
begin
  _VarFromCurrency(TVarData(Result), V);
end;

function _VarOfStr(const V: string): Variant;
begin
  _VarFromUStr(TVarData(Result), V);
end;

function _VarOfWide(const V: string): Variant;
begin
  _VarFromWStr(TVarData(Result), V);
end;

function _VarOfAnsi(const V: RawByteString): Variant;
begin
  _VarFromLStr(TVarData(Result), V);
end;

function _VarOfIntf(const V: IInterface): Variant;
begin
  _VarFromIntf(TVarData(Result), V);
end;

function _VarOfDyn(P, Info: Pointer): Variant;
begin
  DynArrayToVariant(Result, P, Info);
  if TVarData(Result).VType = varEmpty then
    VarCastError;
end;

function _VarOle(const V: Variant): Variant;
begin
  _OleVarFromVar(TVarData(Result), TVarData(V));
end;

function _VarInt(const V: Variant): Integer;
begin
  Result := _VarToInteger(TVarData(V));
end;

function _VarI64(const V: Variant): Int64;
begin
  Result := _VarToInt64(TVarData(V));
end;

function _VarU64(const V: Variant): UInt64;
begin
  Result := _VarToUInt64(TVarData(V));
end;

function _VarBool(const V: Variant): Boolean;
begin
  Result := _VarToBoolean(TVarData(V));
end;

function _VarReal(const V: Variant): Extended;
begin
  Result := _VarToDouble(TVarData(V));
end;

function _VarCurr(const V: Variant): Currency;
begin
  Result := _VarToCurrency(TVarData(V));
end;

function _VarStr(const V: Variant): string;
begin
  _VarToUStr(Result, TVarData(V));
end;

function _VarAnsi(const V: Variant; CP: Integer): RawByteString;
begin
  _VarToLStr(Result, TVarData(V), CP);
end;

function _VarIntf(const V: Variant): IInterface;
begin
  _VarToIntf(Result, TVarData(V));
end;

function _VarDyn(const V: Variant; Info: Pointer): TArray<Byte>;
begin
  DynArrayFromVariant(Pointer(Result), V, Info);
  if (Result = nil) and (TVarData(V).VType and varArray = 0) and (TVarData(V).VType > varNull) then
    VarCastError;
end;

/// A op B; Op, System'deki opAdd... sabitlerinden
function _VarCalc(const A, B: Variant; Op: Integer): Variant;
begin
  _VarCopy(TVarData(Result), TVarData(A));
  _VarOp(TVarData(Result), TVarData(B), Op);
end;

function _VarTest(const A, B: Variant; Op: Integer): Boolean;
begin
  case Op of
    opCmpEQ: Result := _VarCmpEQ(TVarData(A), TVarData(B));
    opCmpNE: Result := _VarCmpNE(TVarData(A), TVarData(B));
    opCmpLT: Result := _VarCmpLT(TVarData(A), TVarData(B));
    opCmpLE: Result := _VarCmpLE(TVarData(A), TVarData(B));
    opCmpGT: Result := _VarCmpGT(TVarData(A), TVarData(B));
  else
    Result := _VarCmpGE(TVarData(A), TVarData(B));
  end;
end;

function _VarSign(const V: Variant): Variant;
begin
  _VarCopy(TVarData(Result), TVarData(V));
  _VarNeg(TVarData(Result));
end;

function _VarInvert(const V: Variant): Variant;
begin
  _VarCopy(TVarData(Result), TVarData(V));
  _VarNot(TVarData(Result));
end;

function _VarItem(const A: Variant; const Idx: array of Integer): Variant;
begin
  Result := VarArrayGet(A, Idx);
end;

procedure _VarPut(var A: Variant; const V: Variant; const Idx: array of Integer);
begin
  VarArrayPut(A, V, Idx);
end;

{ --- System birimindeki Variant yordamları --- }

procedure WipeVar(var V: Variant);
begin
  _VarClear(TVarData(V));
end;

procedure CastVar(var Dest: Variant; const Source: Variant; AVarType: Integer);
begin
  _VarCast(TVarData(Dest), TVarData(Source), AVarType);
end;

procedure RedimVar(var A: Variant; HighBound: Integer);
begin
  _VarArrayRedim(TVarData(A), HighBound);
end;

/// Soldaki WideString ise sonuç da odur (string ile aynı tutulduğu için burada ayrılır)
procedure VarStrCat(var Dest: Variant; const Source: Variant);
begin
  case TVarData(Dest).VType of
    varUString: Dest := string(Dest) + string(Source);
    varString: Dest := AnsiString(Dest) + AnsiString(Source);
  else
    _VarFromWStr(TVarData(Dest), string(Dest) + string(Source));
  end;
end;

function _VarDisp(const V: Variant): IDispatch;
begin
  _VarToDisp(Result, TVarData(V));
end;

/// Delphi Boolean adlarını işletim sisteminin OLE kitaplığından alır; onlar da bunlardır
procedure InitVariantConstants;
var
  I: Integer;
begin
  VarBooleanStr[False, bsrAsIs] := 'False';
  VarBooleanStr[False, bsrLower] := 'false';
  VarBooleanStr[False, bsrUpper] := 'FALSE';
  VarBooleanStr[True, bsrAsIs] := 'True';
  VarBooleanStr[True, bsrLower] := 'true';
  VarBooleanStr[True, bsrUpper] := 'TRUE';
  for I := Low(ByteShortToStr) to High(ByteShortToStr) do
    ByteShortToStr[I] := IntToStr(I);
end;

function VariantText(P: Pointer): string;
begin
  if TVarData(P^).VType > varNull then
    Result := PVariant(P)^
  else
    Result := '';
end;

/// array of const içine konan Variant'ın adresi
function _VarArg(P: Pointer): Pointer;
begin
  _VarText := @VariantText;
  Result := P;
end;
