library calculator;

{ Delphi (Pascal) -> WebAssembly. C++ (engines/cpp/calculator.cpp) ve C# sürümleriyle
  birebir aynı algoritmalar.

  Delphi 13'te WasmBuilder ile derlenir (Shift+F9). Çıktı otomatik olarak
  Wasm.Web/wwwroot/delphi klasörüne kopyalanır. }

// İki sayıyı toplar.
function Add(A, B: Double): Double;
begin
  Result := A + B;
end;

// Hız testi: 2..N arasındaki asal sayıları sayar (deneme bölmesi).
function CountPrimes(N: Integer): Integer;
var
  I, D: Integer;
  Prime: Boolean;
begin
  Result := 0;
  I := 2;
  while I <= N do
  begin
    Prime := True;
    D := 2;
    while D * D <= I do
    begin
      if I mod D = 0 then
      begin
        Prime := False;
        Break;
      end;
      Inc(D);
    end;
    if Prime then
      Inc(Result);
    Inc(I);
  end;
end;

// ===================== İkili ağaçlar: bellek ayırma ve bırakma =====================
// Benchmarks Game'deki binary-trees. Her düğüm ayrı ayrı New ile alınır, Dispose ile bırakılır.

type
  PNode = ^TNode;
  TNode = record
    Left, Right: PNode;
  end;

function BuildTree(Depth: Integer): PNode;
begin
  New(Result);
  if Depth > 0 then
  begin
    Result^.Left := BuildTree(Depth - 1);
    Result^.Right := BuildTree(Depth - 1);
  end
  else
  begin
    Result^.Left := nil;
    Result^.Right := nil;
  end;
end;

// Ağaçtaki düğümleri sayar.
function CheckTree(Node: PNode): Integer;
begin
  if Node^.Left = nil then
    Result := 1
  else
    Result := 1 + CheckTree(Node^.Left) + CheckTree(Node^.Right);
end;

procedure FreeTree(Node: PNode);
begin
  if Node^.Left <> nil then
  begin
    FreeTree(Node^.Left);
    FreeTree(Node^.Right);
  end;
  Dispose(Node);
end;

// Oluşturulan bütün ağaçlardaki toplam düğüm sayısını döndürür.
function BinaryTrees(MaxDepth: Integer): Integer;
var
  LongLived, Tree: PNode;
  Depth, I, Count: Integer;
begin
  Tree := BuildTree(MaxDepth + 1);
  Result := CheckTree(Tree);
  FreeTree(Tree);

  LongLived := BuildTree(MaxDepth);
  Depth := 4;
  while Depth <= MaxDepth do
  begin
    Count := 1 shl (MaxDepth - Depth + 4);
    for I := 1 to Count do
    begin
      Tree := BuildTree(Depth);
      Inc(Result, CheckTree(Tree));
      FreeTree(Tree);
    end;
    Inc(Depth, 2);
  end;
  Inc(Result, CheckTree(LongLived));
  FreeTree(LongLived);
end;

// ===================== Canvas: Mandelbrot çizimi =====================
// Pikseller WASM belleğindeki bu tampona RGBA olarak yazılır; JS tarafı
// kopyalamadan ImageData olarak canvas'a basar.

const
  MAX_PIXELS = 1920 * 1080;

type
  TPixels = array[0..MAX_PIXELS - 1] of Cardinal;
  PPixels = ^TPixels;

var
  Pixels: TPixels;

function GetPixels: PPixels;
begin
  Result := @Pixels;
end;

// Yinelenme sayısını renge çevirir. Bellekte R,G,B,A sırası.
function Palette(K: Integer): Cardinal; inline;
var
  T, U: Double;
  R, G, B: Integer;
begin
  T := (K and 255) / 255.0;
  U := 1.0 - T;
  R := Trunc(9.0 * U * T * T * T * 255.0);
  G := Trunc(15.0 * U * U * T * T * 255.0);
  B := Trunc(8.5 * U * U * U * T * 255.0);
  Result := $FF000000 or (Cardinal(B) shl 16) or (Cardinal(G) shl 8) or Cardinal(R);
end;

procedure RenderMandelbrot(Width, Height: Integer; CenterX, CenterY, Scale: Double;
  MaxIter, ColorOffset: Integer);
var
  HalfW, HalfH, Ci, Cr, Zr, Zi, Zr2, Zi2: Double;
  X, Y, I: Integer;
  Pixel: PCardinal;
begin
  if Width * Height > MAX_PIXELS then
    Exit;

  HalfW := Width * 0.5;
  HalfH := Height * 0.5;
  for Y := 0 to Height - 1 do
  begin
    Ci := CenterY + (Y - HalfH) * Scale;
    Pixel := @Pixels[Y * Width];
    for X := 0 to Width - 1 do
    begin
      Cr := CenterX + (X - HalfW) * Scale;
      Zr := 0;
      Zi := 0;
      Zr2 := 0;
      Zi2 := 0;
      I := 0;
      while (I < MaxIter) and (Zr2 + Zi2 <= 4.0) do
      begin
        Zi := 2.0 * Zr * Zi + Ci;
        Zr := Zr2 - Zi2 + Cr;
        Zr2 := Zr * Zr;
        Zi2 := Zi * Zi;
        Inc(I);
      end;
      if I = MaxIter then
        Pixel^ := $FF000000
      else
        Pixel^ := Palette(I + ColorOffset);
      Inc(Pixel);
    end;
  end;
end;

exports
  Add name 'add',
  CountPrimes name 'countPrimes',
  BinaryTrees name 'binaryTrees',
  GetPixels name 'getPixels',
  RenderMandelbrot name 'renderMandelbrot';

begin
end.
