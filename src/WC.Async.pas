unit WC.Async;

{ JavaScript'i bekleyen metotlar: [JSImport('ad', Wasm.Method.Async)]

  C#'taki async gibi, ama ayrı bir yazımı yoktur: bekleyen bir fonksiyonu doğrudan
  çağıran her fonksiyon kendiliğinden bekleyen olur (Find). Böyle bir fonksiyonun
  yerelleri yığında değil, bellekten ayrılmış bir blokta durur; JavaScript'in sonucu
  gelince kaldığı yerden sürer (bkz. WC.CodeGen, AwaitStmt).

  Kaldığı yere ancak deyim başından dönülebilir. Lower bu yüzden bekleyen çağrıları
  ifadelerin içinden çıkarır:  if Sor('a') = 1 then  ->  t := Sor('a'); if t = 1 then }

interface

uses
  System.SysUtils, System.StrUtils, System.Generics.Collections, WC.Lexer, WC.Ast, WC.Parser;

type
  /// Deyimin içindeki bekleme noktalarının numaraları; yoksa 1..0
  TAwaits = record
    Lo, Hi: Integer;
  end;

  TAsync = class
  private type
    TNeedBody = reference to procedure(R: TRoutine);
  private
    FParser: TParser;
    FNeed: TNeedBody;
    FSeen: TDictionary<TRoutine, Boolean>;
    FOrder: TList<TRoutine>;
    /// Çağıran -> çağrılan ve çağrının yeri
    FCalls: TObjectDictionary<TRoutine, TList<TPair<TRoutine, TToken>>>;
    FR: TRoutine;
    FPoints: TDictionary<TStmt, TAwaits>;
    FCount: Integer;
    procedure Visit(R: TRoutine);
    procedure VisitE(E: TExpr);
    procedure VisitS(S: TStmt);
    procedure Check(R: TRoutine; const At: TToken);
    function NewVar(T: TType; const At: TToken): TExpr;
    function Hoist(E: TExpr; var Pre: TArray<TStmt>; Later: Boolean; Place: Boolean = False): TExpr;
    procedure HoistArgs(E: TExpr; var Pre: TArray<TStmt>; Later: Boolean);
    procedure LowerS(var S: TStmt);
    procedure Point(S: TStmt);
  public
    constructor Create(AParser: TParser; const ANeed: TNeedBody);
    /// Roots'tan ulaşılan fonksiyonlardan bekleyenleri işaretler (TRoutine.Async)
    procedure Find(const Roots: TArray<TRoutine>);
    procedure Lower(R: TRoutine);
    /// Üretim sırasıyla numaralar
    procedure Number(S: TStmt);
    function Points(S: TStmt): TAwaits;
    class function IsAwait(S: TStmt): Boolean; static;
  end;

const
  ASYNC_HELP = 'Constructors, destructors, initialization sections, virtual and interface methods and functions ' +
    'called through a variable cannot wait for JavaScript';

implementation

function MkStmt(K: TStmtKind; const At: TToken; A: TExpr = nil; B: TExpr = nil): TStmt;
begin
  Result := TStmt.Create;
  Result.Kind := K;
  Result.Tok := At;
  Result.A := A;
  Result.B := B;
end;

function MkBlock(const At: TToken; const Body: TArray<TStmt>): TStmt;
begin
  Result := MkStmt(stBlock, At);
  Result.Body := Body;
end;

function IsAsync(E: TExpr): Boolean;
begin
  Result := (E <> nil) and (E.Kind = ekCall) and E.Routine.Async;
end;

/// İfadenin içinde bekleyen bir çağrı var mı
function Waits(E: TExpr): Boolean;
var
  X: TExpr;
begin
  if E = nil then
    Exit(False);
  if IsAsync(E) then
    Exit(True);
  for X in E.Args do
    if Waits(X) then
      Exit(True);
  Result := Waits(E.A) or Waits(E.B);
end;

constructor TAsync.Create(AParser: TParser; const ANeed: TNeedBody);
begin
  inherited Create;
  FParser := AParser;
  FNeed := ANeed;
  FSeen := TDictionary<TRoutine, Boolean>.Create;
  FOrder := TList<TRoutine>.Create;
  FCalls := TObjectDictionary<TRoutine, TList<TPair<TRoutine, TToken>>>.Create([doOwnsValues]);
  FPoints := TDictionary<TStmt, TAwaits>.Create;
end;

{ --- hangi fonksiyonlar bekler --- }

procedure TAsync.VisitE(E: TExpr);
var
  X: TExpr;
  S: TStmt;
begin
  if E = nil then
    Exit;
  if (E.Routine <> nil) and (E.Kind <> ekCallPtr) and not E.Routine.UnitFile.IsLib then
  begin
    if E.Kind in [ekCall, ekNew, ekRecNew] then
      FCalls[FR].Add(TPair<TRoutine, TToken>.Create(E.Routine, E.Tok));
    Visit(E.Routine);
  end;
  VisitE(E.A);
  VisitE(E.B);
  for X in E.Args do
    VisitE(X);
  for S in E.Body do
    VisitS(S);
end;

procedure TAsync.VisitS(S: TStmt);
var
  X: TStmt;
  H: THandler;
begin
  if S = nil then
    Exit;
  VisitE(S.A);
  VisitE(S.B);
  VisitE(S.C);
  for X in S.Body do
    VisitS(X);
  for H in S.Handlers do
    VisitS(H.Body);
end;

procedure TAsync.Visit(R: TRoutine);
var
  Save: TRoutine;
begin
  if FSeen.ContainsKey(R) then
    Exit;
  FSeen.Add(R, True);
  if R.IsExternal or R.Abstract_ then
    Exit;
  FNeed(R);
  FCalls.Add(R, TList<TPair<TRoutine, TToken>>.Create);
  FOrder.Add(R);
  Save := FR;
  FR := R;
  VisitS(R.Body);
  FR := Save;
end;

/// R bekleyen bir fonksiyonu At'ta çağırıyor; bekleyebilir mi
procedure TAsync.Check(R: TRoutine; const At: TToken);
var
  Why: string;
begin
  Why := '';
  if R.Kind = rkCtor then
    Why := 'a constructor'
  else if R.Kind = rkDtor then
    Why := 'a destructor'
  else if (R.Slot >= 0) or (R.Cls <> nil) and (R.Cls.Kind = tyIntf) then
    Why := 'a virtual method'
  else if (R = R.UnitFile.Init) or R.UnitFile.ClassInits.Contains(R) then
    Why := 'an initialization section';
  if Why <> '' then
    FParser.Fail(At, Format('%s waits for JavaScript (Wasm.Method.Async), but %s cannot wait. %s',
      [IfThen(At.Text <> '', '"' + At.Text + '"', 'this call'), Why, ASYNC_HELP]));
  if (R.Labels <> nil) and (R.Labels.Count > 0) then
    FParser.Fail(R.Tok, Format('"%s" waits for JavaScript (Wasm.Method.Async); goto and label cannot be used in it', [R.Name]));
end;

procedure TAsync.Find(const Roots: TArray<TRoutine>);
var
  R: TRoutine;
  P: TPair<TRoutine, TToken>;
  S: TSym;
  Changed: Boolean;
begin
  for R in Roots do
    Visit(R);
  repeat
    Changed := False;
    for R in FOrder do
      if not R.Async then
        for P in FCalls[R] do
          if P.Key.Async then
          begin
            Check(R, P.Value);
            R.Async := True;
            Changed := True;
            Break;
          end;
  until not Changed;
  // Beklerken çağıranın değişkeni değişebilir: const parametre de kopyalanır
  for R in FOrder do
    if R.Async then
      for S in R.Params do
        if (S.Mode = pmConst) and not S.ConstRef and not (S.Typ.Kind in [tyOpenArray, tyUntyped]) then
          S.Mode := pmValue;
end;

{ --- bekleyen çağrıları deyim düzeyine çıkarma --- }

function TAsync.NewVar(T: TType; const At: TToken): TExpr;
var
  S: TSym;
begin
  S := TSym.Create(skVar, '$wait', T);
  S.Owner := FR;
  S.UnitFile := FR.UnitFile;
  S.InMemory := not T.IsScalar;
  FR.Locals.Add(S);
  Result := TExpr.Create;
  Result.Kind := ekVar;
  Result.Typ := T;
  Result.Tok := At;
  Result.Sym := S;
end;

/// Alt ifadeler, hesaplandıkları sırayla
procedure TAsync.HoistArgs(E: TExpr; var Pre: TArray<TStmt>; Later: Boolean);
var
  I, J: Integer;
  Rest, Place: Boolean;
  Vis: TArray<TSym>;
begin
  if E.Kind = ekVar then
    Exit; // B yalnızca açık dizinin üst sınırıdır
  Vis := nil;
  case E.Kind of
    ekField: Place := E.A.Typ.Kind <> tyClass;
    ekIndex: Place := not (E.A.Typ.Kind in [tyString, tyAnsi, tyDynArray, tyPointer]) or E.Unique;
    ekAddr, ekVarRec, ekRefOf, ekMethodRef: Place := True;
    ekCall, ekCallPtr, ekNew, ekRecNew:
      begin
        Place := (E.A <> nil) and not (E.A.Typ.Kind in [tyClass, tyIntf, tyRef]);
        Vis := E.Routine.Visible;
      end;
  else
    Place := False;
  end;
  Rest := Later or Waits(E.B);
  for I := 0 to High(E.Args) do
    Rest := Rest or Waits(E.Args[I]);
  E.A := Hoist(E.A, Pre, Rest, Place);
  Rest := Later;
  for I := 0 to High(E.Args) do
    Rest := Rest or Waits(E.Args[I]);
  E.B := Hoist(E.B, Pre, Rest);
  for I := 0 to High(E.Args) do
  begin
    Rest := Later or IsAsync(E); // yalın parametreler bütün çağrılardan sonra okunur
    for J := I + 1 to High(E.Args) do
      Rest := Rest or Waits(E.Args[J]);
    E.Args[I] := Hoist(E.Args[I], Pre, Rest, (I <= High(Vis)) and Vis[I].IsRef);
  end;
end;

/// Bekleyen çağrıyı Pre'deki bir atamaya taşır, yerine değişkeni koyar. Later: aynı
/// ifadede bundan sonra beklenecek: öbür çağrılar da sıraları bozulmasın diye taşınır.
/// Yalın değişken Delphi'deki gibi en son okunur (bkz. TOptimizer.OrderE).
/// Place: değeri değil yeri gerekiyor
function TAsync.Hoist(E: TExpr; var Pre: TArray<TStmt>; Later, Place: Boolean): TExpr;
var
  V, N: TExpr;
  Sub: TArray<TStmt>;
  S: TStmt;
begin
  Result := E;
  if (E = nil) or not Later and not Waits(E) then
    Exit;
  if (E.Kind = ekBin) and (E.Typ.Kind = tyBool) and (E.Op in [opAnd, opOr]) and Waits(E.B) then
  begin
    // İkinci yan ancak gerekirse hesaplanır
    V := NewVar(E.Typ, E.Tok);
    N := Hoist(E.A, Pre, False);
    Pre := Pre + [MkStmt(stAssign, E.Tok, V, N)];
    Sub := [];
    N := Hoist(E.B, Sub, False);
    Sub := Sub + [MkStmt(stAssign, E.Tok, V.Copy, N)];
    N := V.Copy;
    if E.Op = opOr then
    begin
      N := TExpr.Create;
      N.Kind := ekNot;
      N.Typ := E.Typ;
      N.Tok := E.Tok;
      N.A := V.Copy;
    end;
    S := MkStmt(stIf, E.Tok, N);
    S.Body := [MkBlock(E.Tok, Sub), nil];
    Pre := Pre + [S];
    Exit(V.Copy);
  end;
  // Çağrının parametreleri ve and/or'un yanları kendi içinde sıralanır; birlikte taşınır
  HoistArgs(E, Pre, Later and not E.IsCall and not E.IsLogic);
  if (IsAsync(E) or Later and (E.IsCall or E.IsLogic and E.Calls)) and (E.Typ.Kind <> tyVoid) then
  begin
    V := NewVar(E.Typ, E.Tok);
    Pre := Pre + [MkStmt(stAssign, E.Tok, V, E)];
    Result := V.Copy;
  end;
end;

procedure TAsync.LowerS(var S: TStmt);
var
  Pre, Sub: TArray<TStmt>;
  I: Integer;
  X, Stop: TStmt;
  N: TExpr;
begin
  if S = nil then
    Exit;
  for I := 0 to High(S.Body) do
    LowerS(S.Body[I]);
  for I := 0 to High(S.Handlers) do
    LowerS(S.Handlers[I].Body);
  if not Waits(S.A) and not Waits(S.B) and not Waits(S.C) then
    Exit;
  Pre := [];
  case S.Kind of
    stCall:
      if IsAsync(S.A) then
        HoistArgs(S.A, Pre, False)
      else
        S.A := Hoist(S.A, Pre, False);
    stAssign:
      if IsAsync(S.B) and (S.A.Kind = ekVar) and FR.Locals.Contains(S.A.Sym) and not S.A.Sym.Captured and
         (S.A.Typ = S.B.Typ) and S.A.Typ.IsScalar then
        HoistArgs(S.B, Pre, False)
      else
      begin
        // Önce değer, sonra yeri (Delphi'deki gibi)
        S.B := Hoist(S.B, Pre, Waits(S.A));
        S.A := Hoist(S.A, Pre, False, True);
      end;
    stExit:
      begin
        X := MkStmt(stAssign, S.Tok, S.A, S.B);
        S.A := nil;
        S.B := nil;
        LowerS(X);
        Pre := [X];
      end;
    stWhile:
      begin
        // while True do begin t := ...; if not t then Break; ... end
        Sub := [];
        N := TExpr.Create;
        N.Kind := ekNot;
        N.Typ := S.A.Typ;
        N.Tok := S.A.Tok;
        N.A := Hoist(S.A, Sub, False);
        Stop := MkStmt(stIf, S.Tok, N);
        Stop.Body := [MkStmt(stBreak, S.Tok), nil];
        S.Body[0] := MkBlock(S.Tok, Sub + [Stop, S.Body[0]]);
        N := TExpr.Create;
        N.Kind := ekConst;
        N.Typ := S.A.Typ;
        N.Tok := S.Tok;
        N.Val.I := 1;
        S.A := N;
      end;
    stRepeat:
      begin
        // Body[1]: koşuldan önce yapılacaklar; Continue da buraya gelir
        Sub := [];
        S.A := Hoist(S.A, Sub, False);
        S.Body := S.Body + [MkBlock(S.Tok, Sub)];
      end;
    stModify:
      // İlk parametre değişkenin kendisidir, yerinde değişir
      begin
        for I := 1 to High(S.B.Args) do
          S.B.Args[I] := Hoist(S.B.Args[I], Pre, (I < High(S.B.Args)) or Waits(S.A));
        S.A := Hoist(S.A, Pre, False, True);
      end;
  else
    S.A := Hoist(S.A, Pre, Waits(S.B) or Waits(S.C), S.Kind in [stInc, stFor, stMove, stFill]);
    S.B := Hoist(S.B, Pre, Waits(S.C), S.Kind = stMove);
    S.C := Hoist(S.C, Pre, False);
  end;
  if Pre <> nil then
    S := MkBlock(S.Tok, Pre + [S]);
end;

procedure TAsync.Lower(R: TRoutine);
begin
  FR := R;
  LowerS(R.Body);
end;

{ --- bekleme noktaları --- }

class function TAsync.IsAwait(S: TStmt): Boolean;
begin
  Result := (S.Kind = stCall) and IsAsync(S.A) or (S.Kind = stAssign) and IsAsync(S.B);
end;

procedure TAsync.Point(S: TStmt);
var
  P: TAwaits;
  X: TStmt;
  H: THandler;
begin
  if S = nil then
    Exit;
  P.Lo := FCount + 1;
  if IsAwait(S) then
    Inc(FCount)
  else
  begin
    if S.Kind = stTryExcept then
    begin
      Point(S.Body[0]);
      for H in S.Handlers do
        Point(H.Body);
      Point(S.Body[1]);
    end
    else
      for X in S.Body do
        Point(X);
    if (FCount >= P.Lo) and not (S.Kind in [stBlock, stIf, stWhile, stRepeat, stFor, stCase, stTryFinally, stTryExcept]) then
      FParser.Fail(S.Tok, 'internal error: cannot wait for JavaScript here');
  end;
  P.Hi := FCount;
  FPoints.Add(S, P);
end;

procedure TAsync.Number(S: TStmt);
begin
  FPoints.Clear;
  FCount := 0;
  Point(S);
end;

function TAsync.Points(S: TStmt): TAwaits;
begin
  if (S = nil) or not FPoints.TryGetValue(S, Result) then
  begin
    Result.Lo := 1;
    Result.Hi := 0;
  end;
end;

end.
