// System.VarUtils'in WebAssembly eki: dizi belleği C kitaplığından değil bizden alınır

function SafeArrayAllocMem(const Size: Cardinal): Pointer;
begin
  Result := AllocMem(Size);
end;

procedure SafeArrayFreeMem(const Address: Pointer);
begin
  FreeMem(Address);
end;

/// Delphi bunu Windows'ta oleaut32'ye, diğer sistemlerde kendi Pascal haline bağlar
procedure InitializeVarUtils;
begin
  VariantChangeTypeEx := BackupVariantChangeTypeEx;
  VarNeg := UniUnimplemented;
  VarNot := UniUnimplemented;
  VarAdd := BiUnimplemented;
  VarSub := BiUnimplemented;
  VarMul := BiUnimplemented;
  VarDiv := BiUnimplemented;
  VarIDiv := BiUnimplemented;
  VarMod := BiUnimplemented;
  VarAnd := BiUnimplemented;
  VarOr := BiUnimplemented;
  VarXor := BiUnimplemented;
  VarCmp := CmpUnimplemented;
  VarI4FromStr := BackupVarI4FromStr;
  VarR4FromStr := BackupVarR4FromStr;
  VarR8FromStr := BackupVarR8FromStr;
  VarDateFromStr := BackupVarDateFromStr;
  VarCyFromStr := BackupVarCyFromStr;
  VarBoolFromStr := BackupVarBoolFromStr;
  VarBStrFromCy := BackupVarBStrFromCy;
  VarBStrFromDate := BackupVarBStrFromDate;
  VarBStrFromBool := BackupVarBStrFromBool;
end;

/// OLE kitaplığı metindeki binlik ayraçlarını atlar: Türkçe ayarda '1.5' 15 olur
function PlainNumber(const S: string): string;
var
  I: Integer;
begin
  Result := S.Trim;
  I := Pos(FormatSettings.DecimalSeparator, Result);
  if I = 0 then
    I := Length(Result) + 1;
  for I := I - 1 downto 2 do
    if Result[I] = FormatSettings.ThousandSeparator then
      Delete(Result, I, 1);
end;

function BackupVarR8FromStr(const strIn: _POleStr; LCID: Integer; dwFlags: Integer; out dblOut: Double): HRESULT; stdcall;
var
  V: Extended;
begin
  Result := VAR_TYPEMISMATCH;
  if TryStrToFloat(PlainNumber(strIn), V) then
  begin
    dblOut := V;
    Result := VAR_OK;
  end;
end;

function BackupVarCyFromStr(const strIn: _POleStr; LCID: DWORD; dwFlags: Integer; out cyOut: Currency): HRESULT; stdcall;
var
  V: Currency;
begin
  Result := VAR_TYPEMISMATCH;
  if TryStrToCurr(PlainNumber(strIn), V) then
  begin
    cyOut := V;
    Result := VAR_OK;
  end;
end;
