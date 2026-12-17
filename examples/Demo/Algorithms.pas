unit Algorithms;

{ Work for the processor: sorting with anonymous methods, search, simulation, timing. }

interface

uses
  System.SysUtils, WasmBuilder.JavaScript;

type
  {$SCOPEDENUMS ON}
  TPersonField = (Name, Age, City);
  {$SCOPEDENUMS OFF}

  TPerson = record
    Name: string;
    Age: Integer;
    City: string;
  end;

  TPrimeResult = record
    Count: Integer;
    Largest: Integer;
    /// Measured with TStopwatch
    Milliseconds: Double;
  end;

const
  SAMPLE_SUDOKU = '53..7....6..195....98....6.8...6...34..8.3..17...2...6.6....28....419..5....8..79';

/// <summary>A few people to sort</summary>
[JSExport]
function SamplePeople: TArray<TPerson>;

/// <summary>Sorts with TArray.Sort and an anonymous method</summary>
/// <param name="People">An empty list means SamplePeople</param>
[JSExport]
function SortPeople(const People: TArray<TPerson>; By: TPersonField = TPersonField.Name;
  Descending: Boolean = False): TArray<TPerson>;

/// <summary>Solves a Sudoku</summary>
/// <param name="Puzzle">81 characters, row by row; a dot or 0 is an empty cell. Spaces and
/// line breaks are allowed</param>
/// <returns>The solution in 9 lines</returns>
[JSExport]
function SolveSudoku(const Puzzle: string = SAMPLE_SUDOKU): string;

/// <summary>Finds the prime numbers with the sieve of Eratosthenes</summary>
/// <param name="Limit">2 to 50 000 000</param>
[JSExport]
function CountPrimes(Limit: Integer = 5000000): TPrimeResult;

/// <summary>Random cells for the Game of Life, one byte per cell</summary>
[JSExport]
function RandomCells(Width: Integer = 16; Height: Integer = 8; Percent: Integer = 30): TBytes;

/// <summary>Next generation in the Game of Life; opposite edges are connected</summary>
/// <param name="Cells">1 is alive, 0 is empty; row by row</param>
[JSExport]
function NextGeneration(const Cells: TBytes; Width: Integer): TBytes;

implementation

uses
  System.Diagnostics, System.Generics.Collections, System.Generics.Defaults;

function Person(const Name: string; Age: Integer; const City: string): TPerson;
begin
  Result.Name := Name;
  Result.Age := Age;
  Result.City := City;
end;

function SamplePeople: TArray<TPerson>;
begin
  Result := [Person('Maria', 34, 'Lisbon'), Person('Kenji', 27, 'Osaka'), Person('Emma', 41, 'Oslo'),
    Person('Omar', 19, 'Cairo'), Person('Zeynep', 30, 'Izmir'), Person('Lucas', 52, 'Recife')];
end;

function SortPeople(const People: TArray<TPerson>; By: TPersonField; Descending: Boolean): TArray<TPerson>;
begin
  if People = nil then
    Result := SamplePeople
  else
    Result := Copy(People);
  TArray.Sort<TPerson>(Result, TComparer<TPerson>.Construct(
    function(const L, R: TPerson): Integer
    begin
      case By of
        TPersonField.Age: Result := L.Age - R.Age;
        TPersonField.City: Result := CompareStr(L.City, R.City);
      else
        Result := CompareStr(L.Name, R.Name);
      end;
      if Descending then
        Result := -Result;
    end));
end;

{ Sudoku: each row, column and box remembers its digits as bits }

type
  TSudoku = record
  private
    FCells: array[0..80] of Integer;
    FRows, FColumns, FBoxes: array[0..8] of Integer;
    procedure Flip(Cell, Digit: Integer);
    function Choices(Cell: Integer): Integer;
    function Solve: Boolean;
  end;

/// Puts the digit in the cell, or takes it out again
procedure TSudoku.Flip(Cell, Digit: Integer);
var
  Bit, Row, Column, Box: Integer;
begin
  Bit := 1 shl Digit;
  Row := Cell div 9;
  Column := Cell mod 9;
  Box := Row div 3 * 3 + Column div 3;
  FRows[Row] := FRows[Row] xor Bit;
  FColumns[Column] := FColumns[Column] xor Bit;
  FBoxes[Box] := FBoxes[Box] xor Bit;
end;

/// Digits that fit in the cell, as bits 1 to 9
function TSudoku.Choices(Cell: Integer): Integer;
var
  Row, Column: Integer;
begin
  Row := Cell div 9;
  Column := Cell mod 9;
  Result := $3FE and not (FRows[Row] or FColumns[Column] or FBoxes[Row div 3 * 3 + Column div 3]);
end;

function TSudoku.Solve: Boolean;
var
  Cell, Best, BestCount, Count, Bits, Digit: Integer;
begin
  // Continue with the empty cell that has the fewest choices
  Best := -1;
  BestCount := 10;
  for Cell := 0 to 80 do
    if FCells[Cell] = 0 then
    begin
      Bits := Choices(Cell);
      Count := 0;
      while Bits <> 0 do
      begin
        Bits := Bits and (Bits - 1);
        Inc(Count);
      end;
      if Count < BestCount then
      begin
        Best := Cell;
        BestCount := Count;
      end;
    end;
  if Best < 0 then
    Exit(True);
  for Digit := 1 to 9 do
    if Choices(Best) and (1 shl Digit) <> 0 then
    begin
      FCells[Best] := Digit;
      Flip(Best, Digit);
      if Solve then
        Exit(True);
      Flip(Best, Digit);
      FCells[Best] := 0;
    end;
  Result := False;
end;

function SolveSudoku(const Puzzle: string): string;
var
  Board: TSudoku;
  C: Char;
  Cell, Digit: Integer;
begin
  Board := Default(TSudoku);
  Cell := 0;
  for C in Puzzle do
  begin
    if C <= ' ' then
      Continue;
    if not CharInSet(C, ['0'..'9', '.']) or (Cell > 80) then
      raise EArgumentException.Create('The puzzle must have 81 digits or dots');
    if CharInSet(C, ['1'..'9']) then
    begin
      Digit := Ord(C) - Ord('0');
      if Board.Choices(Cell) and (1 shl Digit) = 0 then
        raise EArgumentException.CreateFmt('%d appears twice (row %d, column %d)',
          [Digit, Cell div 9 + 1, Cell mod 9 + 1]);
      Board.FCells[Cell] := Digit;
      Board.Flip(Cell, Digit);
    end;
    Inc(Cell);
  end;
  if Cell <> 81 then
    raise EArgumentException.CreateFmt('The puzzle must have 81 digits or dots, but it has %d', [Cell]);
  if not Board.Solve then
    raise EArgumentException.Create('This puzzle has no solution');
  Result := '';
  for Cell := 0 to 80 do
  begin
    if (Cell > 0) and (Cell mod 9 = 0) then
      Result := Result + sLineBreak;
    Result := Result + IntToStr(Board.FCells[Cell]);
  end;
end;

function CountPrimes(Limit: Integer): TPrimeResult;
var
  Watch: TStopwatch;
  Crossed: TArray<Boolean>;
  I, J: Integer;
begin
  if (Limit < 2) or (Limit > 50000000) then
    raise EArgumentOutOfRangeException.Create('Limit must be between 2 and 50000000');
  Watch := TStopwatch.StartNew;
  Result := Default(TPrimeResult);
  SetLength(Crossed, Limit + 1);
  for I := 2 to Limit do
    if not Crossed[I] then
    begin
      Inc(Result.Count);
      Result.Largest := I;
      if I <= Limit div I then
      begin
        J := I * I;
        while J <= Limit do
        begin
          Crossed[J] := True;
          Inc(J, I);
        end;
      end;
    end;
  Result.Milliseconds := Watch.Elapsed.TotalMilliseconds;
end;

function RandomCells(Width, Height, Percent: Integer): TBytes;
var
  I: Integer;
begin
  if (Width < 1) or (Height < 1) or (Width > 1000) or (Height > 1000) then
    raise EArgumentOutOfRangeException.Create('Width and Height must be between 1 and 1000');
  SetLength(Result, Width * Height);
  for I := 0 to High(Result) do
    Result[I] := Ord(Random(100) < Percent);
end;

function NextGeneration(const Cells: TBytes; Width: Integer): TBytes;
var
  Height, X, Y, Left, Right, Up, Here, Down, Neighbors: Integer;
begin
  if (Width < 1) or (Length(Cells) mod Width <> 0) then
    raise EArgumentException.Create('The number of cells does not match the width');
  Height := Length(Cells) div Width;
  SetLength(Result, Length(Cells));
  for Y := 0 to Height - 1 do
  begin
    Up := (Y + Height - 1) mod Height * Width;
    Here := Y * Width;
    Down := (Y + 1) mod Height * Width;
    for X := 0 to Width - 1 do
    begin
      Left := (X + Width - 1) mod Width;
      Right := (X + 1) mod Width;
      Neighbors := Cells[Up + Left] + Cells[Up + X] + Cells[Up + Right] + Cells[Here + Left] +
        Cells[Here + Right] + Cells[Down + Left] + Cells[Down + X] + Cells[Down + Right];
      Result[Here + X] := Ord((Neighbors = 3) or ((Neighbors = 2) and (Cells[Here + X] = 1)));
    end;
  end;
end;

initialization
  Randomize;

end.
