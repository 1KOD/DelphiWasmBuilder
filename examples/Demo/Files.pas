unit Files;

{ TBytes and TStream are Uint8Array in JavaScript. }

interface

uses
  System.SysUtils, System.Classes, WasmBuilder.JavaScript;

type
  TFileReport = record
    Size: Integer;
    Crc32: string;
    Md5: string;
    Sha1: string;
    Sha256: string;
  end;

/// <summary>Size and checksums of a file</summary>
[JSExport]
function InspectFile(Content: TStream): TFileReport;

/// <summary>Changes the bytes with a key; the same key changes them back</summary>
/// <remarks>Only an example, this is not real encryption</remarks>
[JSExport]
function Scramble(Content: TStream; const Key: string = 'secret'): TStream;

/// <summary>File to Base64 text, in one line</summary>
[JSExport]
function ToBase64(const Content: TBytes): string;

/// <summary>Base64 text to file</summary>
[JSExport]
function FromBase64(const Text: string = 'SGVsbG8gd29ybGQ='): TBytes;

/// <summary>The first bytes as hexadecimal numbers and letters</summary>
[JSExport]
function HexDump(const Content: TBytes; Limit: Integer = 128): string;

/// <summary>Draws a Mandelbrot picture and returns it as a BMP file</summary>
/// <param name="Zoom">1 shows the whole figure</param>
[JSExport]
function FractalImage(Width: Integer = 320; Height: Integer = 200; Zoom: Double = 1): TBytes;

implementation

uses
  System.Math, System.Hash, System.NetEncoding;

function Crc32Of(Content: TStream): Cardinal;
var
  Table: array[Byte] of Cardinal;
  Buffer: TBytes;
  C: Cardinal;
  I, J, Count: Integer;
begin
  for I := 0 to 255 do
  begin
    C := I;
    for J := 1 to 8 do
      if Odd(C) then
        C := (C shr 1) xor $EDB88320
      else
        C := C shr 1;
    Table[I] := C;
  end;
  Result := $FFFFFFFF;
  SetLength(Buffer, 65536);
  repeat
    Count := Content.Read(Buffer, Length(Buffer));
    for I := 0 to Count - 1 do
      Result := (Result shr 8) xor Table[Byte(Result) xor Buffer[I]];
  until Count = 0;
  Result := not Result;
end;

function InspectFile(Content: TStream): TFileReport;
begin
  if Content = nil then
    raise EArgumentNilException.Create('Content is empty');
  Result.Size := Content.Size;
  Result.Crc32 := LowerCase(IntToHex(Crc32Of(Content), 8));
  Content.Position := 0;
  Result.Md5 := THashMD5.GetHashString(Content);
  Content.Position := 0;
  Result.Sha1 := THashSHA1.GetHashString(Content);
  Content.Position := 0;
  Result.Sha256 := THashSHA2.GetHashString(Content);
end;

function Scramble(Content: TStream; const Key: string): TStream;
var
  Buffer, Mask: TBytes;
  Count, Place, I: Integer;
begin
  if Content = nil then
    raise EArgumentNilException.Create('Content is empty');
  Mask := TEncoding.UTF8.GetBytes(Key);
  if Mask = nil then
    raise EArgumentException.Create('Key is empty');
  Result := TMemoryStream.Create;
  try
    SetLength(Buffer, 65536);
    Place := 0;
    repeat
      Count := Content.Read(Buffer, Length(Buffer));
      for I := 0 to Count - 1 do
      begin
        Buffer[I] := Buffer[I] xor Mask[Place];
        Place := (Place + 1) mod Length(Mask);
      end;
      Result.WriteBuffer(Buffer, Count);
    until Count = 0;
  except
    Result.Free;
    raise;
  end;
end;

function ToBase64(const Content: TBytes): string;
begin
  // TNetEncoding.Base64 breaks the line after 76 letters, Base64String does not
  Result := TNetEncoding.Base64String.EncodeBytesToString(Content);
end;

function FromBase64(const Text: string): TBytes;
begin
  Result := TNetEncoding.Base64String.DecodeStringToBytes(Text);
end;

function HexDump(const Content: TBytes; Limit: Integer): string;
const
  PER_LINE = 16;
var
  Lines: TStringBuilder;
  Letters: string;
  I, J, Count: Integer;
begin
  Count := EnsureRange(Limit, 0, Length(Content));
  Lines := TStringBuilder.Create;
  try
    I := 0;
    while I < Count do
    begin
      Lines.Append(IntToHex(I, 6)).Append('  ');
      Letters := '';
      for J := I to I + PER_LINE - 1 do
        if J < Count then
        begin
          Lines.Append(IntToHex(Content[J], 2)).Append(' ');
          if Content[J] in [32..126] then
            Letters := Letters + Char(Content[J])
          else
            Letters := Letters + '.';
        end
        else
          Lines.Append('   ');
      Lines.Append(' ').Append(Letters).Append(sLineBreak);
      Inc(I, PER_LINE);
    end;
    Result := Lines.ToString.TrimRight;
  finally
    Lines.Free;
  end;
end;

procedure PutCardinal(var Data: TBytes; Place: Integer; Value: Cardinal);
var
  I: Integer;
begin
  for I := 0 to 3 do
    Data[Place + I] := Byte(Value shr (8 * I));
end;

function FractalImage(Width, Height: Integer; Zoom: Double): TBytes;
const
  HEADER = 54;
  MAX_STEPS = 300;
var
  X, Y, Row, Place, Step: Integer;
  Scale, CenterX, CenterY, Re, Im, A, B, Next, Light: Double;
begin
  if (Width < 1) or (Height < 1) or (Width > 2000) or (Height > 2000) then
    raise EArgumentOutOfRangeException.Create('Width and Height must be between 1 and 2000');
  if Zoom < 1 then
    raise EArgumentOutOfRangeException.Create('Zoom must be 1 or more');
  Row := (Width * 3 + 3) and not 3; // BMP rows are padded to 4 bytes
  Result := nil; // SetLength keeps old content, but the picture must start black
  SetLength(Result, HEADER + Row * Height);
  Result[0] := Ord('B');
  Result[1] := Ord('M');
  PutCardinal(Result, 2, Length(Result));
  PutCardinal(Result, 10, HEADER);
  PutCardinal(Result, 14, 40);
  PutCardinal(Result, 18, Width);
  PutCardinal(Result, 22, Height);
  Result[26] := 1;
  Result[28] := 24; // bits per pixel

  // Zooming in moves from the middle of the figure to an interesting place at its edge
  Scale := 3.2 / (Width * Zoom);
  CenterX := -0.743643887 + 0.143643887 / Zoom;
  CenterY := 0.131825904 - 0.131825904 / Zoom;
  for Y := 0 to Height - 1 do
    for X := 0 to Width - 1 do
    begin
      Re := CenterX + (X - Width / 2) * Scale;
      Im := CenterY + (Y - Height / 2) * Scale;
      A := 0;
      B := 0;
      Step := 0;
      while (Step < MAX_STEPS) and (A * A + B * B < 4) do
      begin
        Next := A * A - B * B + Re;
        B := 2 * A * B + Im;
        A := Next;
        Inc(Step);
      end;
      if Step = MAX_STEPS then
        Continue; // black
      Light := Sqrt(Step / MAX_STEPS);
      Place := HEADER + Y * Row + X * 3;
      Result[Place] := Round(255 * Min(1, Light * 2.5)); // blue
      Result[Place + 1] := Round(255 * Light);           // green
      Result[Place + 2] := Round(255 * Light * Light);   // red
    end;
end;

end.
