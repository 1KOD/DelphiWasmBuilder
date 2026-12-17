{ System.Classes içindeki, Windows'a bağlı parçaların WASM karşılıkları. Geri kalan her
  şey (TStringList, TStream, TCollection, TComponent...) Delphi'nin kaynağından derlenir. }

class function TThread.GetTickCount64: UInt64;
begin
  Result := Trunc(_Tick);
end;

/// Form dosyası okunmadığı için bekleyen bağlantı yoktur
procedure RemoveFixups(const Instance: TPersistent);
begin
end;

procedure TStream.ReadError;
begin
  raise EReadError.Create(SReadError);
end;

procedure TStream.WriteError;
begin
  raise EWriteError.Create(SWriteError);
end;

/// Delphi burada sahibin aynı adlı published alanını nil yapar. Form tasarımı
/// olmadığından published alan tablosu yazılmıyor.
procedure TComponent.SetReference(Enable: Boolean);
begin
end;

{ --- dosyalar: tarayıcıda dosya sistemi yoktur, dosya açılamaz --- }

constructor TFileStream.Create(const AFileName: string; Mode: Word);
begin
  Create(AFileName, Mode, 0);
end;

constructor TFileStream.Create(const AFileName: string; Mode: Word; Rights: Cardinal);
begin
  if Mode and $FF00 = $FF00 then
    raise EFCreateError.CreateFmt(SFCreateErrorEx, [AFileName, 'WASM has no file system'])
  else
    raise EFOpenError.CreateFmt(SFOpenErrorEx, [AFileName, 'WASM has no file system']);
end;

destructor TFileStream.Destroy;
begin
  inherited Destroy;
end;

function THandleStream.Read(var Buffer; Count: Longint): Longint;
begin
  raise EReadError.Create(SReadError);
end;

function THandleStream.Write(const Buffer; Count: Longint): Longint;
begin
  raise EWriteError.Create(SWriteError);
end;

function THandleStream.Seek(const Offset: Int64; Origin: TSeekOrigin): Int64;
begin
  raise EReadError.Create(SReadError);
end;

procedure THandleStream.SetSize(const NewSize: Int64);
begin
  raise EWriteError.Create(SWriteError);
end;
