{ System.Rtti, Delphi'nin kendi kaynağından gelir; burada yalnızca WASM'da
  farklı olan yerler var. Delphi, TValue'nun içindeki değeri elle kurulmuş
  yöntem tablolarıyla tutar; burada sıradan bir sınıf aynı işi görür. }

type
  /// Değeri kaydın içine sığan türlerde FValueData'nın yerini tutan boş nesne
  TNopValue = class(TObject, IInterface, IValueData)
    function QueryInterface(const IID: TGUID; out Obj): HResult; stdcall;
    function _AddRef: Integer; stdcall;
    function _Release: Integer; stdcall;
    function GetDataSize: Integer;
    procedure ExtractRawData(ABuffer: Pointer);
    procedure ExtractRawDataNoCopy(ABuffer: Pointer);
    function GetReferenceToRawData: Pointer;
  end;

function TNopValue.QueryInterface(const IID: TGUID; out Obj): HResult;
begin
  Result := E_NOINTERFACE;
end;

function TNopValue._AddRef: Integer;
begin
  Result := -1;
end;

function TNopValue._Release: Integer;
begin
  Result := -1;
end;

function TNopValue.GetDataSize: Integer;
begin
  Result := 0;
end;

procedure TNopValue.ExtractRawData(ABuffer: Pointer);
begin
end;

procedure TNopValue.ExtractRawDataNoCopy(ABuffer: Pointer);
begin
end;

function TNopValue.GetReferenceToRawData: Pointer;
begin
  Result := nil;
end;

var
  NopValue: IValueData;

/// array of const içinde Variant geçmesi, Format'ın Variant desteğini bağlar
procedure LinkVariant(const Args: array of const);
begin
end;

function Nop_Instance: Pointer;
var
  V: Variant;
begin
  if NopValue = nil then
  begin
    NopValue := TNopValue.Create;
    LinkVariant([V]);
  end;
  Result := Pointer(NopValue);
end;

class procedure TValue.InitData(var AValue: TValue);
begin
  AValue.FAsMethod.Code := nil;
  AValue.FAsMethod.Data := nil;
end;

class function TValue.Create(ATypeInfo: PTypeInfo): TValue;
begin
  Result.FTypeInfo := ATypeInfo;
  Result.FValueData := IValueData(Nop_Instance);
  InitData(Result);
end;

class operator TValue.Implicit(const Value: string): TValue;
begin
  Result := TValue.Create(System.TypeInfo(string));
  Result.FValueData := TValueDataImpl.Create(@Value, SizeOf(Pointer), System.TypeInfo(string));
end;

class procedure TValue.Make(ABuffer: Pointer; ATypeInfo: PTypeInfo; var Result: TValue);
var
  Valid: Boolean;
  Size: Integer;
begin
  Result.FTypeInfo := ATypeInfo;
  Result.FValueData := IValueData(Nop_Instance);
  InitData(Result);
  Size := GetInlineSize(ATypeInfo, Valid);
  if not Valid then
    Exit;
  if Size <= 0 then
    Result.FValueData := TValueDataImpl.Create(ABuffer, -Size, ATypeInfo)
  else if ABuffer <> nil then
  begin
    Move(ABuffer^, Result.FAsUByte, Size);
    // Nesnenin gerçek sınıfı, değişkenin türünden daha kesin bilgi verir
    if (ATypeInfo^.Kind = tkClass) and (Result.FAsObject <> nil) then
      Result.FTypeInfo := TObject(Result.FAsObject).ClassInfo;
  end;
end;

class procedure TValue.Make(AValue: NativeInt; ATypeInfo: PTypeInfo; var Result: TValue);
var
  Valid: Boolean;
begin
  Result.FTypeInfo := ATypeInfo;
  Result.FValueData := IValueData(Nop_Instance);
  InitData(Result);
  if GetInlineSize(ATypeInfo, Valid) > 0 then
    Result.FAsPointer := Pointer(AValue)
  else
    Result.FValueData := TValueDataImpl.Create(@AValue, SizeOf(AValue), ATypeInfo);
end;

class procedure TValue.MakeWithoutCopy(ABuffer: Pointer; ATypeInfo: PTypeInfo; var Result: TValue;
  IsMoved: Boolean);
var
  Valid: Boolean;
begin
  if not IsManaged(ATypeInfo) then
  begin
    Make(ABuffer, ATypeInfo, Result);
    Exit;
  end;
  Result.FTypeInfo := ATypeInfo;
  Result.FValueData := TValueDataImpl.CreateWithoutCopy(ABuffer, -GetInlineSize(ATypeInfo, Valid),
    ATypeInfo, IsMoved);
  InitData(Result);
end;

function TValue.TryCast(ATypeInfo: PTypeInfo; out AResult: TValue; const EmptyAsAnyType: Boolean): Boolean;
var
  Valid: Boolean;
  Size: Integer;
begin
  if EmptyAsAnyType and IsEmpty then
  begin
    // Boş değer her türe çevrilir ve o türün sıfırı olur
    AResult := TValue.Empty;
    if ATypeInfo = nil then
      Exit(True);
    AResult.FTypeInfo := ATypeInfo;
    Size := GetInlineSize(ATypeInfo, Valid);
    if Size <= 0 then
      AResult.FValueData := TValueDataImpl.CreateEmpty(-Size, ATypeInfo);
    Exit(True);
  end;
  if FTypeInfo = nil then
    Exit(False);
  if FTypeInfo = ATypeInfo then
  begin
    AResult := Self;
    Exit(True);
  end;
  if ATypeInfo = nil then
    Exit(False);
  if ATypeInfo = System.TypeInfo(TValue) then
  begin
    TValue.Make(@Self, ATypeInfo, AResult);
    Exit(True);
  end;
  Result := Conversions[FTypeInfo^.Kind, ATypeInfo^.Kind](Self, ATypeInfo, AResult);
end;
