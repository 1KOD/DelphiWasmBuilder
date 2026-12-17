{ System.TypInfo, Delphi'nin kendi kaynağından gelir; burada yalnızca WASM'da
  farklı olan yerler var. Tür bilgilerinin biçimi: WC.CodeGen, RttiAddr. }

/// Sade metodun tablo numarası 256'dan küçük olabilir; True/False ile
/// karışmasın diye derleyici üstüne $01000000 ekler.
function IsStoredPropRTTI(Instance: TObject; PropInfo: PPropInfo): Boolean;
type
  TStoredProc = function: Boolean of object;
  TIdxStoredProc = function(Index: Integer): Boolean of object;
var
  M: TMethod;
  P: Integer;
begin
  P := Integer(PropInfo^.StoredProc);
  if P and $FFFFFF00 = 0 then
    Exit(P <> 0);
  if IsField(Pointer(P)) then
    Exit(PBoolean(GetField(Instance, Pointer(P)))^);
  if P shr 24 = 1 then
    M.Code := Pointer(P and $FFFFFF)
  else
    M.Code := GetCodePointer(Instance, Pointer(P));
  M.Data := Instance;
  if PropInfo^.Index = Low(PropInfo^.Index) then
    Result := TStoredProc(M)()
  else
    Result := TIdxStoredProc(M)(PropInfo^.Index);
end;
