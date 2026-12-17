unit AllTypes;

{ Every type that can travel to JavaScript, in one class. AnsiString and Variant cannot. }

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections, WasmBuilder.JavaScript, Orders;

type
  TColor = (Red, Green, Blue, Yellow);
  TColors = set of TColor;
  TThreeNumbers = array[0..2] of Integer;

  TPoint = record
    X, Y: Double;
  end;

  TAllTypes = class
  public
    // Whole numbers: number; the 64-bit types are BigInt
    ShortIntValue: ShortInt;
    ByteValue: Byte;
    SmallIntValue: SmallInt;
    WordValue: Word;
    IntegerValue: Integer;
    CardinalValue: Cardinal;
    Int64Value: Int64;
    UInt64Value: UInt64;
    // Fractions and money: number
    SingleValue: Single;
    DoubleValue: Double;
    CurrencyValue: Currency;
    // Text and logic
    BooleanValue: Boolean;
    CharValue: Char;
    StringValue: string;
    // An enumerated value is its number
    EnumValue: TColor;
    /// Each value is one bit: [Red, Blue] = 1 + 4 = 5
    SetValue: TColors;
    // Date and time
    DateValue: TDate;
    TimeValue: TTime;
    DateTimeValue: TDateTime;
    /// 0 in Pascal, null in JavaScript
    EmptyDate: TDateTime;
    // Arrays
    IntegerArray: TArray<Integer>;
    StringArray: TArray<string>;
    CurrencyArray: TArray<Currency>;
    DateArray: TArray<TDate>;
    EnumArray: TArray<TColor>;
    FixedArray: TThreeNumbers;
    Matrix: TArray<TArray<Integer>>;
    /// Uint8Array in JavaScript
    Bytes: TBytes;
    // Record, class and interface
    RecordValue: TPoint;
    RecordArray: TArray<TPoint>;
    ClassValue: TProduct;
    /// nil in Pascal, null in JavaScript
    EmptyClass: TProduct;
    InterfaceValue: ICustomer;
    // Lists are arrays
    ObjectList: TObjectList<TProduct>;
    NumberList: TList<Integer>;
    TextList: TStringList;
    /// Uint8Array in JavaScript
    Stream: TMemoryStream;
    constructor Create;
    destructor Destroy; override;
  end;

/// <summary>An object with random values in every field</summary>
/// <param name="Size">Number of elements in arrays and lists, 0 to 1000</param>
[JSExport]
function RandomData(Size: Integer = 3): TAllTypes;

/// <summary>Takes an object from JavaScript and returns it unchanged</summary>
[JSExport]
function EchoData(Data: TAllTypes): TAllTypes;

/// <summary>Compares the object with the last one made by RandomData, down to the last bit</summary>
/// <returns>The differences; an empty array means that nothing changed on the way</returns>
[JSExport]
function CompareData(Data: TAllTypes): TArray<string>;

implementation

uses
  System.DateUtils;

const
  NAMES: array[0..5] of string = ('Zoë', 'Çağrı', 'Ömer', 'Łukasz', '東京', 'Emma 🚀');
  PRODUCTS: array[0..4] of string = ('Notebook', 'Pencil', 'Eraser', 'Bag', 'Ruler');

var
  LastData: TArray<string>; // the last object of RandomData, see Describe

{ TAllTypes }

constructor TAllTypes.Create;
begin
  inherited;
  ObjectList := TObjectList<TProduct>.Create;
  NumberList := TList<Integer>.Create;
  TextList := TStringList.Create;
  Stream := TMemoryStream.Create;
end;

destructor TAllTypes.Destroy;
begin
  // A returned object is freed when the call ends. The objects inside belong to it,
  // as always in Delphi, so they are freed here
  ClassValue.Free;
  EmptyClass.Free;
  ObjectList.Free;
  NumberList.Free;
  TextList.Free;
  Stream.Free;
  inherited;
end;

{ Comparison }

/// All bits of a floating-point number, so that rounding cannot hide a difference
function Bits(const D: Double): string;
begin
  Result := Format('%g (%s)', [D, IntToHex(PInt64(@D)^, 16)]);
end;

function PointText(const P: TPoint): string;
begin
  Result := Bits(P.X) + ' ; ' + Bits(P.Y);
end;

function ProductText(P: TProduct): string;
begin
  if P = nil then
    Exit('nil');
  Result := Format('%d %s %s', [P.Code, P.Name, CurrToStr(P.Price)]);
end;

function BytesText(const Bytes: TBytes): string;
var
  B: Byte;
begin
  Result := '';
  for B in Bytes do
    Result := Result + IntToHex(B, 2);
end;

/// Every field as a 'Field = value' line
function Describe(Data: TAllTypes): TArray<string>;
var
  Lines: TArray<string>;

  procedure Add(const Field, Value: string);
  begin
    Lines := Lines + [Field + ' = ' + Value];
  end;

  procedure AddItem(const Field: string; Index: Integer; const Value: string);
  begin
    Add(Format('%s[%d]', [Field, Index]), Value);
  end;

var
  I, J: Integer;
  C: TColor;
  Content: TBytes;
begin
  Lines := nil;
  Add('ShortIntValue', IntToStr(Data.ShortIntValue));
  Add('ByteValue', IntToStr(Data.ByteValue));
  Add('SmallIntValue', IntToStr(Data.SmallIntValue));
  Add('WordValue', IntToStr(Data.WordValue));
  Add('IntegerValue', IntToStr(Data.IntegerValue));
  Add('CardinalValue', UIntToStr(Data.CardinalValue));
  Add('Int64Value', IntToStr(Data.Int64Value));
  Add('UInt64Value', UIntToStr(Data.UInt64Value));
  Add('SingleValue', Bits(Data.SingleValue));
  Add('DoubleValue', Bits(Data.DoubleValue));
  Add('CurrencyValue', CurrToStr(Data.CurrencyValue));
  Add('BooleanValue', BoolToStr(Data.BooleanValue, True));
  Add('CharValue', Data.CharValue);
  Add('StringValue', Data.StringValue);
  Add('EnumValue', IntToStr(Ord(Data.EnumValue)));
  for C := Low(TColor) to High(TColor) do
    AddItem('SetValue', Ord(C), BoolToStr(C in Data.SetValue, True));
  Add('DateValue', Bits(Data.DateValue));
  Add('TimeValue', Bits(Data.TimeValue));
  Add('DateTimeValue', Bits(Data.DateTimeValue));
  Add('EmptyDate', Bits(Data.EmptyDate));
  for I := 0 to High(Data.IntegerArray) do
    AddItem('IntegerArray', I, IntToStr(Data.IntegerArray[I]));
  for I := 0 to High(Data.StringArray) do
    AddItem('StringArray', I, Data.StringArray[I]);
  for I := 0 to High(Data.CurrencyArray) do
    AddItem('CurrencyArray', I, CurrToStr(Data.CurrencyArray[I]));
  for I := 0 to High(Data.DateArray) do
    AddItem('DateArray', I, Bits(Data.DateArray[I]));
  for I := 0 to High(Data.EnumArray) do
    AddItem('EnumArray', I, IntToStr(Ord(Data.EnumArray[I])));
  for I := 0 to High(Data.FixedArray) do
    AddItem('FixedArray', I, IntToStr(Data.FixedArray[I]));
  for I := 0 to High(Data.Matrix) do
    for J := 0 to High(Data.Matrix[I]) do
      AddItem(Format('Matrix[%d]', [I]), J, IntToStr(Data.Matrix[I, J]));
  Add('Bytes', BytesText(Data.Bytes));
  Add('RecordValue', PointText(Data.RecordValue));
  for I := 0 to High(Data.RecordArray) do
    AddItem('RecordArray', I, PointText(Data.RecordArray[I]));
  Add('ClassValue', ProductText(Data.ClassValue));
  Add('EmptyClass', ProductText(Data.EmptyClass));
  if Data.InterfaceValue = nil then
    Add('InterfaceValue', 'nil')
  else
    Add('InterfaceValue', Format('%s %d', [Data.InterfaceValue.Name, Data.InterfaceValue.Points]));
  for I := 0 to Data.ObjectList.Count - 1 do
    AddItem('ObjectList', I, ProductText(Data.ObjectList[I]));
  for I := 0 to Data.NumberList.Count - 1 do
    AddItem('NumberList', I, IntToStr(Data.NumberList[I]));
  for I := 0 to Data.TextList.Count - 1 do
    AddItem('TextList', I, Data.TextList[I]);
  SetLength(Content, Data.Stream.Size);
  Data.Stream.Position := 0;
  Data.Stream.ReadBuffer(Content, Length(Content));
  Add('Stream', BytesText(Content));
  Result := Lines;
end;

{ Random values }

function RandomMoney(Limit: Integer): Currency;
begin
  Result := Random(Limit * 100) / 100;
end;

function RandomDay: TDate;
begin
  Result := IncDay(Date, Random(730) - 365);
end;

function RandomPoint: TPoint;
begin
  Result.X := Random * 100;
  Result.Y := Random * 100;
end;

function RandomProduct: TProduct;
begin
  Result := TProduct.Create;
  Result.Code := 1000 + Random(9000);
  Result.Name := PRODUCTS[Random(Length(PRODUCTS))];
  Result.Price := RandomMoney(500);
end;

function RandomInt64: Int64;
begin
  Result := (Int64(Random(MaxInt)) shl 32) or Random(MaxInt);
end;

function RandomData(Size: Integer): TAllTypes;
var
  I, J: Integer;
  Customer: ICustomer;
begin
  if (Size < 0) or (Size > 1000) then
    raise EArgumentOutOfRangeException.Create('Size must be between 0 and 1000');
  Result := TAllTypes.Create;

  Result.ShortIntValue := Random(256) - 128;
  Result.ByteValue := Random(256);
  Result.SmallIntValue := Random(65536) - 32768;
  Result.WordValue := Random(65536);
  Result.IntegerValue := Random(MaxInt) - MaxInt div 2;
  Result.CardinalValue := Cardinal(Random(MaxInt)) * 2;
  Result.Int64Value := -RandomInt64;
  Result.UInt64Value := UInt64(RandomInt64) * 2;

  Result.SingleValue := Random * 1000;
  Result.DoubleValue := Random * 1000000;
  Result.CurrencyValue := RandomMoney(100000);

  Result.BooleanValue := Random(2) = 1;
  Result.CharValue := Char(Ord('A') + Random(26));
  Result.StringValue := NAMES[Random(Length(NAMES))] + ' ' + IntToStr(Random(100));

  Result.EnumValue := TColor(Random(Ord(High(TColor)) + 1));
  for I := 0 to Ord(High(TColor)) do
    if Random(2) = 1 then
      Include(Result.SetValue, TColor(I));

  Result.DateValue := RandomDay;
  Result.TimeValue := EncodeTime(Random(24), Random(60), Random(60), 0);
  Result.DateTimeValue := IncSecond(RandomDay, Random(SecsPerDay));

  SetLength(Result.IntegerArray, Size);
  SetLength(Result.StringArray, Size);
  SetLength(Result.CurrencyArray, Size);
  SetLength(Result.DateArray, Size);
  SetLength(Result.EnumArray, Size);
  SetLength(Result.Matrix, Size, 2);
  SetLength(Result.Bytes, Size);
  SetLength(Result.RecordArray, Size);
  for I := 0 to Size - 1 do
  begin
    Result.IntegerArray[I] := Random(1000);
    Result.StringArray[I] := NAMES[Random(Length(NAMES))];
    Result.CurrencyArray[I] := RandomMoney(1000);
    Result.DateArray[I] := RandomDay;
    Result.EnumArray[I] := TColor(Random(Ord(High(TColor)) + 1));
    for J := 0 to 1 do
      Result.Matrix[I, J] := Random(100);
    Result.Bytes[I] := Random(256);
    Result.RecordArray[I] := RandomPoint;
    Result.ObjectList.Add(RandomProduct);
    Result.NumberList.Add(Random(1000));
    Result.TextList.Add(PRODUCTS[Random(Length(PRODUCTS))]);
  end;
  Result.Stream.WriteBuffer(Result.Bytes, Size);
  for I := 0 to High(Result.FixedArray) do
    Result.FixedArray[I] := Random(1000);

  Result.RecordValue := RandomPoint;
  Result.ClassValue := RandomProduct;
  Customer := TCustomer.Create;
  Customer.Name := NAMES[Random(Length(NAMES))];
  Customer.Points := Random(200);
  Result.InterfaceValue := Customer;

  LastData := Describe(Result);
end;

function EchoData(Data: TAllTypes): TAllTypes;
begin
  Result := Data;
end;

function CompareData(Data: TAllTypes): TArray<string>;
var
  Lines: TArray<string>;
  I: Integer;
begin
  if LastData = nil then
    raise EInvalidOpException.Create('Call RandomData first');
  if Data = nil then
    raise EArgumentNilException.Create('Data is empty');
  Lines := Describe(Data);
  if Length(Lines) <> Length(LastData) then
  begin
    Result := [Format('The number of elements differs: %d sent, %d received', [Length(LastData), Length(Lines)])];
    Exit;
  end;
  Result := nil;
  for I := 0 to High(Lines) do
    if Lines[I] <> LastData[I] then
      Result := Result + ['sent ' + LastData[I] + ', received ' + Lines[I]];
end;

initialization
  Randomize;

end.
