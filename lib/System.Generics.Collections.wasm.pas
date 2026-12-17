// System.Generics.Collections'ın WASM karşılıkları. Sözlük, küme ve sıralama
// Delphi'nin kendi kaynağından derlenir; yalnızca elemanlara ham bellek olarak
// erişen liste, kuyruk ve yığın gövdeleri burada yeniden yazıldı. Büyüme,
// hata metinleri ve bildirim sırası Delphi ile aynıdır.

{ TArray }

class function TArray.DoIndexOf<T>(const Values: array of T; const Item: T;
  const Comparer: IComparer<T>; Base, Count: NativeInt; Direction: TDirection): NativeInt;
var
  I, Step: NativeInt;
  C: IComparer<T>;
begin
  C := Comparer;
  if (C = nil) and (GetTypeKind(T) in [tkFloat, tkRecord, tkMRecord, tkArray, tkDynArray, tkMethod, tkSet]) then
    C := IComparer<T>(TComparer<T>._Default);
  if Direction = TDirection.FromBeginning then
  begin
    I := Base;
    Step := 1;
  end
  else
  begin
    I := Base + Count - 1;
    Step := -1;
  end;
  while Count > 0 do
  begin
    if C <> nil then
    begin
      if C.Compare(Values[I], Item) = 0 then
        Exit(I);
    end
    else if not (GetTypeKind(T) in [tkFloat, tkRecord, tkMRecord, tkArray, tkDynArray, tkMethod, tkSet]) then
      if __Equal(Values[I], Item) then
        Exit(I);
    Inc(I, Step);
    Dec(Count);
  end;
  Result := -1;
end;

class procedure TArray.Copy<T>(const Source: array of T; var Destination: array of T; SourceIndex, DestIndex, Count: NativeInt);
var
  I: NativeInt;
begin
  CheckArrays(Pointer(@Source[0]), Pointer(@Destination[0]), SourceIndex, Length(Source), DestIndex, Length(Destination), Count);
  if IsManagedType(T) then
    for I := 0 to Count - 1 do
      Destination[DestIndex + I] := Source[SourceIndex + I]
  else
    System.Move(Pointer(@Source[SourceIndex])^, Pointer(@Destination[DestIndex])^, Count * SizeOf(T));
end;

class procedure TArray.FreeValues<T>(const Values: array of T);
var
  I: NativeInt;
begin
  if GetTypeKind(T) = tkClass then
    for I := 0 to High(Values) do
      FreeAndNil(PObject(@Values[I])^)
  else if GetTypeKind(T) in [tkDynArray, tkArray] then
    DoFreeValues(@Values, Length(Values), TypeInfo(T));
end;

class procedure TArray.FreeValues<T>(var Values: TArray<T>);
var
  I: NativeInt;
begin
  if GetTypeKind(T) = tkClass then
    for I := 0 to High(Values) do
      FreeAndNil(PObject(@Values[I])^)
  else if GetTypeKind(T) in [tkDynArray, tkArray] then
    DoFreeValues(Values, Length(Values), TypeInfo(T));
end;

{ TList<T> }

procedure WasmCheckInsert(Index, Count: Integer; List: TObject);
begin
  if Cardinal(Index) > Cardinal(Count) then
    ErrorArgumentOutOfRange(Index, Count, List);
end;

procedure WasmCheckDelete(Index, Delta, Count: Integer);
begin
  if (Index < 0) or (Delta < 0) or (Index + Delta > Count) or (Index + Delta < 0) then
    ErrorArgumentOutOfRange;
end;

procedure TList<T>.SetCount(Value: NativeInt);
begin
  if Value < 0 then
    ErrorArgumentOutOfRange;
  if Value > Length(FItems) then
    SetLength(FItems, Value);
  if Value < FCount then
    DeleteRange(Value, FCount - Value);
  FCount := Value;
end;

procedure TList<T>.SetCapacity(Value: NativeInt);
begin
  if Value < Count then
    Count := Value;
  SetLength(FItems, Value);
end;

procedure TList<T>.SetItem(Index: NativeInt; const Value: T);
var
  Old: T;
begin
  CheckItemRange(Index);
  Old := FItems[Index];
  FItems[Index] := Value;
  Notify(Old, cnRemoved);
  Notify(Value, cnAdded);
end;

procedure TList<T>.GrowCheck(ACount: NativeInt);
begin
  if ACount > Length(FItems) then
    SetLength(FItems, GrowCollection(Length(FItems), ACount))
  else if ACount < 0 then
    OutOfMemoryError;
end;

procedure TList<T>.Pack;
begin
  Pack(
    function(const L, R: T): Boolean
    begin
      Result := FComparer.Compare(L, R) = 0;
    end);
end;

procedure TList<T>.Pack(const IsEmpty: TEmptyFunc);
var
  I, N: NativeInt;
begin
  N := 0;
  for I := 0 to FCount - 1 do
    if not IsEmpty(FItems[I], Default(T)) then
    begin
      if I <> N then
        FItems[N] := FItems[I];
      Inc(N);
    end;
  for I := N to FCount - 1 do
    FItems[I] := Default(T);
  FCount := N;
end;

constructor TList<T>.Create(const AComparer: IComparer<T>);
begin
  inherited Create;
  UpdateComparer(AComparer);
end;

function TList<T>.Add(const Value: T): NativeInt;
begin
  Result := FCount;
  if Result = Length(FItems) then
    SetLength(FItems, GrowCollection(Result, Result + 1));
  FItems[Result] := Value;
  Inc(FCount);
  Notify(Value, cnAdded);
end;

procedure TList<T>.Insert(Index: NativeInt; const Value: T);
begin
  WasmCheckInsert(Index, FCount, Self);
  if FCount = Length(FItems) then
    SetLength(FItems, GrowCollection(FCount, FCount + 1));
  if Index <> FCount then
  begin
    System.Move(FItems[Index], FItems[Index + 1], (FCount - Index) * SizeOf(T));
    FillChar(FItems[Index], SizeOf(T), 0);
  end;
  FItems[Index] := Value;
  Inc(FCount);
  Notify(Value, cnAdded);
end;

procedure TList<T>.InsertRange(Index: NativeInt; const Values: array of T; Count: NativeInt);
var
  I: NativeInt;
begin
  WasmCheckInsert(Index, FCount, Self);
  GrowCheck(FCount + Count);
  if Index <> FCount then
  begin
    System.Move(FItems[Index], FItems[Index + Count], (FCount - Index) * SizeOf(T));
    FillChar(FItems[Index], Count * SizeOf(T), 0);
  end;
  for I := 0 to Count - 1 do
    FItems[Index + I] := Values[I];
  Inc(FCount, Count);
  for I := 0 to Count - 1 do
    Notify(Values[I], cnAdded);
end;

procedure TList<T>.UpdateComparer(const AComparer: IComparer<T>);
begin
  // FTypeInfo <> nil: elemanlar karşılaştırıcı olmadan, doğrudan karşılaştırılabilir
  if AComparer = nil then
  begin
    FComparer := IComparer<T>(TComparer<T>._Default);
    if not (GetTypeKind(T) in [tkFloat, tkRecord, tkMRecord, tkArray, tkDynArray, tkMethod, tkSet]) then
      FTypeInfo := Pointer(1);
  end
  else
    FComparer := AComparer;
end;

procedure TList<T>.SetOnNotify(const Value: TCollectionNotifyEvent<T>);
begin
  FOnNotify := Value;
end;

procedure TList<T>.Exchange(Index1, Index2: NativeInt);
var
  Temp: T;
begin
  Temp := FItems[Index1];
  FItems[Index1] := FItems[Index2];
  FItems[Index2] := Temp;
end;

procedure TList<T>.DoDelete(Index: NativeInt; Notification: TCollectionNotification);
var
  Old: T;
begin
  CheckItemRange(Index);
  Old := FItems[Index];
  if IsManagedType(T) then
    FItems[Index] := Default(T);
  Dec(FCount);
  if Index <> FCount then
    System.Move(FItems[Index + 1], FItems[Index], (FCount - Index) * SizeOf(T));
  FillChar(FItems[FCount], SizeOf(T), 0);
  Notify(Old, Notification);
end;

function TList<T>.ExtractItem(const Value: T; Direction: TDirection): T;
var
  I: NativeInt;
begin
  I := IndexOfItem(Value, Direction);
  if I < 0 then
    Exit(Default(T));
  Result := FItems[I];
  DoDelete(I, cnExtracted);
end;

function TList<T>.RemoveItem(const Value: T; Direction: TDirection): NativeInt;
begin
  Result := IndexOfItem(Value, Direction);
  if Result >= 0 then
    DoDelete(Result, cnRemoved);
end;

procedure TList<T>.DeleteRange(AIndex, ACount: NativeInt);
var
  Old: TArray<T>;
  I: NativeInt;
begin
  WasmCheckDelete(AIndex, ACount, FCount);
  if ACount = 0 then
    Exit;
  SetLength(Old, ACount);
  System.Move(FItems[AIndex], Old[0], ACount * SizeOf(T));
  Dec(FCount, ACount);
  if AIndex < FCount then
    System.Move(FItems[AIndex + ACount], FItems[AIndex], (FCount - AIndex) * SizeOf(T));
  FillChar(FItems[FCount], ACount * SizeOf(T), 0);
  for I := 0 to ACount - 1 do
    Notify(Old[I], cnRemoved);
end;

procedure TList<T>.Clear;
begin
  SetCount(0);
  SetLength(FItems, 0);
end;

function TList<T>.IndexOfItem(const Value: T; Direction: TDirection): NativeInt;
var
  I: NativeInt;
begin
  if not (GetTypeKind(T) in [tkFloat, tkRecord, tkMRecord, tkArray, tkDynArray, tkMethod, tkSet]) then
    if FTypeInfo <> nil then
    begin
      if Direction = TDirection.FromBeginning then
      begin
        for I := 0 to FCount - 1 do
          if __Equal(FItems[I], Value) then
            Exit(I);
      end
      else
        for I := FCount - 1 downto 0 do
          if __Equal(FItems[I], Value) then
            Exit(I);
      Exit(-1);
    end;
  if Direction = TDirection.FromBeginning then
  begin
    for I := 0 to FCount - 1 do
      if FComparer.Compare(FItems[I], Value) = 0 then
        Exit(I);
  end
  else
    for I := FCount - 1 downto 0 do
      if FComparer.Compare(FItems[I], Value) = 0 then
        Exit(I);
  Result := -1;
end;

procedure TList<T>.Move(CurIndex, NewIndex: NativeInt);
var
  Temp: T;
begin
  if CurIndex = NewIndex then
    Exit;
  CheckItemRange(CurIndex);
  CheckItemRange(NewIndex);
  Temp := FItems[CurIndex];
  if IsManagedType(T) then
    FItems[CurIndex] := Default(T);
  if CurIndex < NewIndex then
    System.Move(FItems[CurIndex + 1], FItems[CurIndex], (NewIndex - CurIndex) * SizeOf(T))
  else
    System.Move(FItems[NewIndex], FItems[NewIndex + 1], (CurIndex - NewIndex) * SizeOf(T));
  FillChar(FItems[NewIndex], SizeOf(T), 0);
  FItems[NewIndex] := Temp;
end;

procedure TList<T>.Reverse;
var
  B, E: NativeInt;
begin
  B := 0;
  E := FCount - 1;
  while B < E do
  begin
    Exchange(B, E);
    Inc(B);
    Dec(E);
  end;
end;

function TList<T>.ToArray: TArray<T>;
begin
  Result := System.Copy(FItems, 0, FCount);
end;

procedure TList<T>.TrimExcess;
begin
  SetLength(FItems, FCount);
end;

{ TQueue<T> }

constructor TQueue<T>.Create;
begin
  inherited Create;
end;

procedure WasmCheckEmpty(Count: Integer);
begin
  if Count = 0 then
    raise EListError.CreateRes(@SUnbalancedOperation);
end;

procedure TQueue<T>.Clear;
begin
  while FCount > 0 do
    DoDequeue(cnRemoved);
  FHead := 0;
  FTail := 0;
  FCount := 0;
end;

procedure TQueue<T>.SetCapacity(Value: NativeInt);
var
  Old, TailCount, Offset: NativeInt;
begin
  Old := Length(FItems);
  Offset := Value - Old;
  if Offset = 0 then
    Exit;
  // Kuyruk dizinin sonundan başa dönüyorsa arada boşluk kalmamalı
  if (FHead < FTail) or ((FHead = FTail) and (FCount > 0)) then
    TailCount := Old - FTail
  else
    TailCount := 0;
  if Offset > 0 then
    SetLength(FItems, Value);
  if TailCount > 0 then
  begin
    System.Move(FItems[FTail], FItems[FTail + Offset], TailCount * SizeOf(T));
    if Offset > 0 then
      FillChar(FItems[FTail], Offset * SizeOf(T), 0)
    else
      FillChar(FItems[Value], -Offset * SizeOf(T), 0);
    Inc(FTail, Offset);
  end
  else if FTail > 0 then
  begin
    System.Move(FItems[FTail], FItems[0], FCount * SizeOf(T));
    FillChar(FItems[FCount], FTail * SizeOf(T), 0);
    Dec(FHead, FTail);
    FTail := 0;
  end;
  if Offset < 0 then
  begin
    SetLength(FItems, Value);
    if Value = 0 then
      FHead := 0
    else
      FHead := FHead mod Value;
  end;
end;

function TQueue<T>.DoDequeue(Notification: TCollectionNotification): T;
begin
  WasmCheckEmpty(FCount);
  Result := FItems[FTail];
  if IsManagedType(T) then
    FItems[FTail] := Default(T);
  FTail := (FTail + 1) mod Length(FItems);
  Dec(FCount);
  Notify(Result, Notification);
end;

procedure TQueue<T>.Enqueue(const Value: T);
begin
  if FCount = Length(FItems) then
    if FCount = 0 then
      SetCapacity(4)
    else
      SetCapacity(FCount * 2);
  FItems[FHead] := Value;
  FHead := (FHead + 1) mod Length(FItems);
  Inc(FCount);
  Notify(Value, cnAdded);
end;

function TQueue<T>.Peek: T;
begin
  WasmCheckEmpty(FCount);
  Result := FItems[FTail];
end;

{ TStack<T> }

constructor TStack<T>.Create;
begin
  inherited Create;
end;

procedure TStack<T>.Push(const Value: T);
begin
  if FCount = Length(FItems) then
    SetLength(FItems, GrowCollection(FCount, FCount + 1));
  FItems[FCount] := Value;
  Inc(FCount);
  Notify(Value, cnAdded);
end;

procedure TStack<T>.Clear;
begin
  while FCount > 0 do
    DoPop(cnRemoved);
  SetLength(FItems, 0);
end;

function TStack<T>.DoPop(Notification: TCollectionNotification): T;
begin
  WasmCheckEmpty(FCount);
  Result := FItems[FCount - 1];
  if IsManagedType(T) then
    FItems[FCount - 1] := Default(T);
  Dec(FCount);
  Notify(Result, Notification);
end;

procedure TStack<T>.DoSetCapacity(Value: NativeInt);
begin
  if Value < FCount then
    ErrorArgumentOutOfRange;
  SetLength(FItems, Value);
end;

function TStack<T>.Peek: T;
begin
  WasmCheckEmpty(FCount);
  Result := FItems[FCount - 1];
end;

procedure TStack<T>.TrimExcess;
begin
  SetLength(FItems, FCount);
end;

{ sözlükler }

procedure WasmOwnsCheck(Ok: Boolean);
begin
  if not Ok then
    raise EInvalidCast.CreateRes(@SInvalidCast);
end;

procedure TOrderedDictionary<K, V>.SortByValues(const AComparer: IComparer<V>);
begin
  FKeys.Sort(TComparer<K>.Construct(
    function(const Left, Right: K): Integer
    begin
      Result := AComparer.Compare(Items[Left], Items[Right]);
    end
  ));
end;

constructor TObjectDictionary<K,V>.Create(Ownerships: TDictionaryOwnerships;
  ACapacity: NativeInt; const AComparer: IEqualityComparer<K>);
begin
  inherited Create(ACapacity, AComparer);
  if doOwnsKeys in Ownerships then
    WasmOwnsCheck(GetTypeKind(K) = tkClass);
  if doOwnsValues in Ownerships then
    WasmOwnsCheck(GetTypeKind(V) = tkClass);
  FOwnerships := Ownerships;
end;

constructor TObjectOrderedDictionary<K,V>.Create(Ownerships: TDictionaryOwnerships;
  ACapacity: NativeInt; const AComparer: IEqualityComparer<K>);
begin
  inherited Create(ACapacity, AComparer);
  if doOwnsKeys in Ownerships then
    WasmOwnsCheck(GetTypeKind(K) = tkClass);
  if doOwnsValues in Ownerships then
    WasmOwnsCheck(GetTypeKind(V) = tkClass);
  FOwnerships := Ownerships;
end;
