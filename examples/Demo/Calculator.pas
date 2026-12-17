unit Calculator;

{ Numbers, records, default parameters, exceptions and static class methods. }

interface

uses
  System.SysUtils, WasmBuilder.JavaScript;

type
  /// One monthly payment of a loan
  TPayment = record
    /// Payment number, starting with 1
    Number: Integer;
    Due: TDate;
    Amount: Currency;
    /// The part of the amount that is interest
    Interest: Currency;
    /// The part of the amount that reduces the debt
    Principal: Currency;
    /// Debt that remains after the payment
    Balance: Currency;
  end;

  /// Summary of a list of numbers
  TStatistics = record
    Count: Integer;
    Sum: Double;
    Average: Double;
    Median: Double;
    Minimum: Double;
    Maximum: Double;
    /// Standard deviation of the whole population
    Deviation: Double;
  end;

  /// The expression could not be calculated; the message tells the position
  EExpressionError = class(Exception);

  TTemperature = class
  public
    /// Celsius to Fahrenheit. Static class methods can be exported like functions
    [JSExport]
    class function ToFahrenheit(Celsius: Double = 20): Double; static;
    /// Fahrenheit to Celsius
    [JSExport]
    class function ToCelsius(Fahrenheit: Double = 68): Double; static;
  end;

/// <summary>Adds two numbers</summary>
[JSExport]
function Add(A: Integer = 2; B: Integer = 3): Integer;

/// <summary>Divides two numbers</summary>
/// <exception cref="EDivByZero">B is zero; JavaScript gets it as an Error</exception>
[JSExport]
function Divide(A: Integer = 17; B: Integer = 5): Integer;

/// <summary>Product of the numbers from 1 to N</summary>
/// <param name="N">0 to 20; larger results do not fit in Int64</param>
/// <returns>Int64, which is a BigInt in JavaScript</returns>
[JSExport]
function Factorial(N: Integer = 20): Int64;

/// <summary>Calculates an expression such as 2 * (3 + 4) ^ 2</summary>
/// <param name="Expression">Numbers, + - * / ^, parentheses, pi, sqrt, abs, sin, cos, ln, exp</param>
/// <exception cref="EExpressionError">The expression has an error</exception>
[JSExport]
function Evaluate(const Expression: string = '2 * (3 + 4) ^ 2'): Double;

/// <summary>Average, median and other figures of a list of numbers</summary>
[JSExport]
function Statistics(const Values: TArray<Double>): TStatistics;

/// <summary>Payment plan of a loan with equal monthly payments</summary>
/// <param name="Amount">The borrowed money</param>
/// <param name="YearlyRate">Interest in percent per year</param>
/// <param name="Months">Number of payments, 1 to 600</param>
/// <param name="Start">The first payment is one month later; empty means today</param>
[JSExport]
function LoanPlan(Amount: Currency = 12000; YearlyRate: Double = 6.5; Months: Integer = 24;
  Start: TDate = 0): TArray<TPayment>;

implementation

uses
  System.Math, System.DateUtils, System.Generics.Collections;

{ TTemperature }

class function TTemperature.ToFahrenheit(Celsius: Double): Double;
begin
  Result := Celsius * 9 / 5 + 32;
end;

class function TTemperature.ToCelsius(Fahrenheit: Double): Double;
begin
  Result := (Fahrenheit - 32) * 5 / 9;
end;

function Add(A, B: Integer): Integer;
begin
  Result := A + B;
end;

function Divide(A, B: Integer): Integer;
begin
  if B = 0 then
    raise EDivByZero.Create('Division by zero');
  Result := A div B;
end;

function Factorial(N: Integer): Int64;
var
  I: Integer;
begin
  if (N < 0) or (N > 20) then
    raise EArgumentOutOfRangeException.Create('N must be between 0 and 20');
  Result := 1;
  for I := 2 to N do
    Result := Result * I;
end;

{ Expressions: each level handles the operators of one priority }

type
  TExpression = record
  private
    FText: string;
    FPos: Integer;
    procedure Fail(const Reason: string);
    function Next: Char;
    function Accept(C: Char): Boolean;
    procedure Expect(C: Char);
    function Sum: Double;
    function Product: Double;
    function Sign: Double;
    function Power: Double;
    function Value: Double;
    function Number: Double;
    function Name: Double;
  public
    function Calculate(const Text: string): Double;
  end;

procedure TExpression.Fail(const Reason: string);
begin
  raise EExpressionError.CreateFmt('%s at position %d', [Reason, FPos]);
end;

/// The next character that is not a space; #0 at the end
function TExpression.Next: Char;
begin
  while (FPos <= Length(FText)) and (FText[FPos] <= ' ') do
    Inc(FPos);
  if FPos <= Length(FText) then
    Result := FText[FPos]
  else
    Result := #0;
end;

function TExpression.Accept(C: Char): Boolean;
begin
  Result := Next = C;
  if Result then
    Inc(FPos);
end;

procedure TExpression.Expect(C: Char);
begin
  if not Accept(C) then
    Fail(Format('"%s" expected', [C]));
end;

function TExpression.Sum: Double;
begin
  Result := Product;
  while True do
    if Accept('+') then
      Result := Result + Product
    else if Accept('-') then
      Result := Result - Product
    else
      Break;
end;

function TExpression.Product: Double;
var
  Divisor: Double;
begin
  Result := Sign;
  while True do
    if Accept('*') then
      Result := Result * Sign
    else if Accept('/') then
    begin
      Divisor := Sign;
      if Divisor = 0 then
        Fail('Division by zero');
      Result := Result / Divisor;
    end
    else
      Break;
end;

function TExpression.Sign: Double;
begin
  if Accept('-') then
    Result := -Sign
  else
    Result := Power;
end;

function TExpression.Power: Double;
begin
  Result := Value;
  if Accept('^') then
    Result := System.Math.Power(Result, Sign); // 2 ^ 3 ^ 2 = 2 ^ 9
end;

function TExpression.Value: Double;
begin
  Result := 0;
  if Accept('(') then
  begin
    Result := Sum;
    Expect(')');
  end
  else if CharInSet(Next, ['0'..'9', '.']) then
    Result := Number
  else if CharInSet(Next, ['a'..'z', 'A'..'Z']) then
    Result := Name
  else
    Fail('Number expected');
end;

function TExpression.Number: Double;
var
  Start: Integer;
begin
  Start := FPos;
  while (FPos <= Length(FText)) and CharInSet(FText[FPos], ['0'..'9', '.']) do
    Inc(FPos);
  if not TryStrToFloat(Copy(FText, Start, FPos - Start), Result, TFormatSettings.Invariant) then
    Fail('Invalid number');
end;

function TExpression.Name: Double;
var
  Start: Integer;
  Id: string;
begin
  Start := FPos;
  while (FPos <= Length(FText)) and CharInSet(FText[FPos], ['a'..'z', 'A'..'Z']) do
    Inc(FPos);
  Id := LowerCase(Copy(FText, Start, FPos - Start));
  if Id = 'pi' then
    Exit(Pi);
  Expect('(');
  Result := Sum;
  Expect(')');
  if Id = 'sqrt' then
  begin
    if Result < 0 then
      Fail('Square root of a negative number');
    Result := Sqrt(Result);
  end
  else if Id = 'abs' then
    Result := Abs(Result)
  else if Id = 'sin' then
    Result := Sin(Result)
  else if Id = 'cos' then
    Result := Cos(Result)
  else if Id = 'exp' then
    Result := Exp(Result)
  else if Id = 'ln' then
  begin
    if Result <= 0 then
      Fail('Logarithm of a number that is not positive');
    Result := Ln(Result);
  end
  else
    Fail(Format('Unknown function "%s"', [Id]));
end;

function TExpression.Calculate(const Text: string): Double;
begin
  FText := Text;
  FPos := 1;
  Result := Sum;
  if Next <> #0 then
    Fail(Format('Unexpected "%s"', [Next]));
end;

function Evaluate(const Expression: string): Double;
var
  E: TExpression;
begin
  Result := E.Calculate(Expression);
end;

function Statistics(const Values: TArray<Double>): TStatistics;
var
  Sorted: TArray<Double>;
  V, Squares: Double;
  Middle: Integer;
begin
  if Values = nil then
    raise EArgumentException.Create('The list is empty');
  Sorted := Copy(Values);
  TArray.Sort<Double>(Sorted);
  Result := Default(TStatistics);
  Result.Count := Length(Sorted);
  Result.Minimum := Sorted[0];
  Result.Maximum := Sorted[High(Sorted)];
  for V in Sorted do
    Result.Sum := Result.Sum + V;
  Result.Average := Result.Sum / Result.Count;
  Middle := Result.Count div 2;
  if Odd(Result.Count) then
    Result.Median := Sorted[Middle]
  else
    Result.Median := (Sorted[Middle - 1] + Sorted[Middle]) / 2;
  Squares := 0;
  for V in Sorted do
    Squares := Squares + Sqr(V - Result.Average);
  Result.Deviation := Sqrt(Squares / Result.Count);
end;

function LoanPlan(Amount: Currency; YearlyRate: Double; Months: Integer; Start: TDate): TArray<TPayment>;
var
  Rate: Double;
  Monthly, Debt: Currency;
  I: Integer;
begin
  if Amount <= 0 then
    raise EArgumentException.Create('Amount must be positive');
  if (Months < 1) or (Months > 600) then
    raise EArgumentOutOfRangeException.Create('Months must be between 1 and 600');
  if YearlyRate < 0 then
    raise EArgumentOutOfRangeException.Create('YearlyRate cannot be negative');
  if Start = 0 then
    Start := Date;
  Rate := YearlyRate / 1200;
  if Rate = 0 then
    Monthly := SimpleRoundTo(Amount / Months, -2)
  else
    Monthly := SimpleRoundTo(Amount * Rate / (1 - Power(1 + Rate, -Months)), -2);
  Debt := Amount;
  SetLength(Result, Months);
  for I := 0 to Months - 1 do
  begin
    Result[I].Number := I + 1;
    Result[I].Due := IncMonth(Start, I + 1);
    Result[I].Interest := SimpleRoundTo(Debt * Rate, -2);
    if I = Months - 1 then
      Result[I].Principal := Debt // the last payment also clears the rounding difference
    else
      Result[I].Principal := Monthly - Result[I].Interest;
    Result[I].Amount := Result[I].Principal + Result[I].Interest;
    Debt := Debt - Result[I].Principal;
    Result[I].Balance := Debt;
  end;
end;

end.
