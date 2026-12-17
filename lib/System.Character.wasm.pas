{ System.Character içindeki, Windows'a bağlı parçaların WASM karşılıkları }

function TCharHelper.ToLower: Char;
begin
  Result := AnsiLowerCase(Self)[1];
end;

function TCharHelper.ToUpper: Char;
begin
  Result := AnsiUpperCase(Self)[1];
end;

class function TCharHelper.ToLower(const S: string): string;
begin
  Result := AnsiLowerCase(S);
end;

class function TCharHelper.ToUpper(const S: string): string;
begin
  Result := AnsiUpperCase(S);
end;
