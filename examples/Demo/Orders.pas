unit Orders;

{ Classes, lists, interfaces and who owns the objects.
  Objects are copied between Pascal and JavaScript. }

interface

uses
  System.SysUtils, System.Generics.Collections, WasmBuilder.JavaScript;

type
  TOrderStatus = (Draft, Completed, Shipped, Cancelled);

  TProduct = class
  private
    FCode: Integer;
    FName: string;
    FPrice: Currency;
  public
    property Code: Integer read FCode write FCode;
    property Name: string read FName write FName;
    property Price: Currency read FPrice write FPrice;
  end;

  TOrderLine = class
  private
    FProduct: TProduct;
    FQuantity: Integer;
    function GetTotal: Currency;
    procedure SetQuantity(Value: Integer);
  public
    constructor Create;
    destructor Destroy; override;
    property Product: TProduct read FProduct;
    /// The setter runs for values from JavaScript too: 0 or less is an error
    property Quantity: Integer read FQuantity write SetQuantity;
    /// Calculated by Pascal, so it is read-only
    property Total: Currency read GetTotal;
  end;

  /// An interface can be used like a class. JavaScript may pass a plain object:
  /// { Name: "Ada", Points: 150 }
  ICustomer = interface
    ['{4C0B0C3A-6E0C-4B54-9C86-0F5D8D8C1E11}']
    function GetName: string;
    procedure SetName(const Value: string);
    function GetPoints: Integer;
    procedure SetPoints(Value: Integer);
    property Name: string read GetName write SetName;
    property Points: Integer read GetPoints write SetPoints;
  end;

  TCustomer = class(TInterfacedObject, ICustomer)
  private
    FName: string;
    FPoints: Integer;
    function GetName: string;
    procedure SetName(const Value: string);
    function GetPoints: Integer;
    procedure SetPoints(Value: Integer);
  end;

  TOrder = class
  private
    FNumber: Integer;
    FStatus: TOrderStatus;
    FCreated: TDateTime;
    FDeliveryDay: TDate;
    FLines: TObjectList<TOrderLine>;
    FNotes: TArray<string>;
    FDiscount: Currency;
    FTotal: Currency;
  public
    constructor Create;
    destructor Destroy; override;
    /// Given by SaveOrder
    property Number: Integer read FNumber write FNumber;
    property Status: TOrderStatus read FStatus write FStatus;
    /// Filled by the constructor: new wasm.models.TOrder() already has it
    property Created: TDateTime read FCreated write FCreated;
    /// null until the order is completed
    property DeliveryDay: TDate read FDeliveryDay write FDeliveryDay;
    /// An array in JavaScript
    property Lines: TObjectList<TOrderLine> read FLines;
    property Notes: TArray<string> read FNotes write FNotes;
    property Discount: Currency read FDiscount write FDiscount;
    property Total: Currency read FTotal write FTotal;
  end;

  /// Objects that point to each other keep their relation in JavaScript:
  /// employee.Reports[0].Manager === employee
  TEmployee = class
  private
    FName: string;
    FManager: TEmployee;
    FReports: TObjectList<TEmployee>;
  public
    constructor Create;
    destructor Destroy; override;
    property Name: string read FName write FName;
    property Manager: TEmployee read FManager write FManager;
    property Reports: TObjectList<TEmployee> read FReports;
  end;

/// <summary>An order with a few lines, to start with</summary>
[JSExport]
function SampleOrder: TOrder;

/// <summary>Calculates the total and the delivery day</summary>
/// <param name="Customer">From 100 points on the customer gets 10 percent discount</param>
/// <remarks>The objects are copies. Pascal frees its own after the call.</remarks>
[JSExport]
function CompleteOrder(Order: TOrder; const Customer: ICustomer): TOrder;

/// <summary>The order as text, in the language of wasm.locale</summary>
[JSExport]
function OrderSummary(Order: TOrder): string;

/// <summary>Keeps the order in the memory of Pascal and returns its number</summary>
/// <remarks>Wasm.Objects.Keep: the order is not freed when the call ends</remarks>
[JSExport(Wasm.Objects.Keep)]
function SaveOrder(Order: TOrder): Integer;

/// <summary>All saved orders</summary>
[JSExport]
function SavedOrders: TArray<TOrder>;

/// <summary>A saved order, or null if there is none</summary>
[JSExport]
function FindOrder(Number: Integer = 1): TOrder;

/// <summary>Deletes a saved order</summary>
/// <returns>False if it was not found</returns>
[JSExport]
function DeleteOrder(Number: Integer = 1): Boolean;

/// <summary>A small company: every employee knows the manager and the reports</summary>
[JSExport]
function Company: TEmployee;

implementation

uses
  System.DateUtils;

var
  Store: TObjectList<TOrder>;
  LastNumber: Integer;

{ TOrderLine }

constructor TOrderLine.Create;
begin
  inherited;
  FProduct := TProduct.Create;
  FQuantity := 1;
end;

destructor TOrderLine.Destroy;
begin
  FProduct.Free;
  inherited;
end;

function TOrderLine.GetTotal: Currency;
begin
  Result := FQuantity * FProduct.Price;
end;

procedure TOrderLine.SetQuantity(Value: Integer);
begin
  if Value <= 0 then
    raise EArgumentOutOfRangeException.Create('Quantity must be positive');
  FQuantity := Value;
end;

{ TCustomer }

function TCustomer.GetName: string;
begin
  Result := FName;
end;

procedure TCustomer.SetName(const Value: string);
begin
  FName := Value;
end;

function TCustomer.GetPoints: Integer;
begin
  Result := FPoints;
end;

procedure TCustomer.SetPoints(Value: Integer);
begin
  FPoints := Value;
end;

{ TOrder }

constructor TOrder.Create;
begin
  inherited;
  FLines := TObjectList<TOrderLine>.Create;
  FCreated := Now;
end;

destructor TOrder.Destroy;
begin
  FLines.Free;
  inherited;
end;

{ TEmployee }

constructor TEmployee.Create;
begin
  inherited;
  FReports := TObjectList<TEmployee>.Create;
end;

destructor TEmployee.Destroy;
begin
  FReports.Free;
  inherited;
end;

procedure AddLine(Order: TOrder; Code: Integer; const Name: string; Price: Currency; Quantity: Integer);
var
  Line: TOrderLine;
begin
  Line := TOrderLine.Create;
  Order.Lines.Add(Line);
  Line.Product.Code := Code;
  Line.Product.Name := Name;
  Line.Product.Price := Price;
  Line.Quantity := Quantity;
end;

function SampleOrder: TOrder;
begin
  Result := TOrder.Create;
  AddLine(Result, 1001, 'Notebook', 4.95, 3);
  AddLine(Result, 1002, 'Fountain pen', 24.50, 1);
  AddLine(Result, 1003, 'Desk lamp', 39.90, 2);
  Result.Notes := ['Gift wrap', 'Call before delivery'];
end;

function CompleteOrder(Order: TOrder; const Customer: ICustomer): TOrder;
var
  Line: TOrderLine;
  Sum: Currency;
begin
  if Order = nil then
    raise EArgumentNilException.Create('Order is empty');
  if Customer = nil then
    raise EArgumentNilException.Create('Customer is empty');
  if Order.Lines.Count = 0 then
    raise EArgumentException.Create('The order has no lines');
  Sum := 0;
  for Line in Order.Lines do
    Sum := Sum + Line.Total;
  Order.Discount := 0;
  if Customer.Points >= 100 then
    Order.Discount := Sum * 10 / 100;
  Order.Total := Sum - Order.Discount;
  Order.DeliveryDay := IncDay(DateOf(Order.Created), 3);
  Order.Status := Completed;
  Result := Order;
end;

function OrderSummary(Order: TOrder): string;
var
  Line: TOrderLine;
begin
  if Order = nil then
    raise EArgumentNilException.Create('Order is empty');
  Result := '';
  for Line in Order.Lines do
    Result := Result + Format('%d x %s = %s', [Line.Quantity, Line.Product.Name,
      CurrToStrF(Line.Total, ffNumber, 2)]) + sLineBreak;
  if Order.Discount > 0 then
    Result := Result + 'Discount: ' + CurrToStrF(Order.Discount, ffNumber, 2) + sLineBreak;
  Result := Result + 'Total: ' + CurrToStrF(Order.Total, ffNumber, 2);
  if Order.DeliveryDay > 0 then
    Result := Result + sLineBreak + 'Delivery: ' + FormatDateTime('dddddd', Order.DeliveryDay);
end;

function FindOrder(Number: Integer): TOrder;
var
  Order: TOrder;
begin
  for Order in Store do
    if Order.Number = Number then
      Exit(Order);
  Result := nil;
end;

function SaveOrder(Order: TOrder): Integer;
var
  Old: TOrder;
begin
  if Order = nil then
    raise EArgumentNilException.Create('Order is empty');
  Old := FindOrder(Order.Number);
  if Old <> nil then
    Store.Remove(Old) // the new version takes its place
  else
  begin
    Inc(LastNumber);
    Order.Number := LastNumber;
  end;
  Store.Add(Order);
  Result := Order.Number;
end;

function SavedOrders: TArray<TOrder>;
begin
  Result := Store.ToArray;
end;

function DeleteOrder(Number: Integer): Boolean;
var
  Order: TOrder;
begin
  Order := FindOrder(Number);
  Result := Order <> nil;
  if Result then
    Store.Remove(Order);
end;

function Company: TEmployee;

  function Hire(Manager: TEmployee; const Name: string): TEmployee;
  begin
    Result := TEmployee.Create;
    Result.Name := Name;
    Result.Manager := Manager;
    if Manager <> nil then
      Manager.Reports.Add(Result);
  end;

var
  Lead: TEmployee;
begin
  Result := Hire(nil, 'Grace');
  Lead := Hire(Result, 'Alan');
  Hire(Lead, 'Linus');
  Hire(Lead, 'Margaret');
  Hire(Result, 'Ada');
end;

initialization
  Store := TObjectList<TOrder>.Create;

finalization
  Store.Free;

end.
