unit WC.Opt;

{ Kod üretiminden önce ağacı hızlandırır. Üç iş yapar:

  1. Küçük fonksiyonları çağrıldıkları yere gömer. Çağrı, "önce şu deyimler,
     sonra şu değer" anlamındaki ekSeq düğümüne döner.
  2. Yalnızca alanlarıyla kullanılan yerel kayıtları parçalar: her alan ayrı bir
     wasm değişkeni olur, bellekte yer tutmaz.
  3. Döngüde hem okunup hem yazılan alan ve global değişkeni döngü boyunca wasm
     değişkeninde tutar, çıkışta yerine yazar (Hoist).

  Fonksiyonun asıl ağacına (Body) dokunulmaz, çünkü o başka yere gömülürken de
  okunur; sonuç Opt alanına yazılır. Gömülen gövdenin değişkenleri çağıranın
  yeni yerelleri olur (Extra). Bunlar hiçbir zaman sayaçta pay sahibi değildir:
  string gibi değerleri ödünç tutarlar, çıkışta bırakılmazlar. Sayaçlı yereli
  olan fonksiyon bu yüzden gömülmez. }

interface

uses
  System.SysUtils, System.Generics.Collections, WC.Lexer, WC.Ast, WC.Parser;

type
  TNeedBody = procedure(R: TRoutine; const At: TToken) of object;

  /// Değişkene nasıl erişildiği. Part: kaydın yalın bir alanına
  TUse = (usValue, usWrite, usPlace, usPartRead, usPartWrite);

  /// Gömülmeye aday fonksiyonun özeti
  TCallee = class
    Ok: Boolean;
    Size: Integer;
    Calm: Boolean;                       // yalnızca kendi değişkenlerine yazar, çağrı yapmaz
    Written: TDictionary<TSym, Boolean>; // değiştirilen veya adresi alınan değişkenleri
    Folds: Boolean;                      // sonucu tek yerde, son deyimde veriliyor
  end;

  /// Parçalanan kaydın bir alanı
  TLeaf = record
    Ofs: Integer;
    Typ: TType;
    Sym: TSym;
  end;

  TCellKind = (ckVar, ckField, ckRef, ckHeap, ckWild);

  /// Döngüdeki bir bellek erişimi
  TTouch = record
    Kind: TCellKind;       // Heap: dizi elemanı. Wild: nereyi gösterdiği bilinmiyor
    Sym, Base: TSym;       // değişken veya alan; alanda nesnenin yereli (bilinmiyorsa nil)
    Ofs: Integer;
    Static_: Boolean;      // adresi döngü boyunca aynı
    Write, Read, Loop: Boolean;
    Typ: TType;
    function Same(const X: TTouch): Boolean;
  end;

  TOptimizer = class
  private
    // döngü
    FTouch: TList<TTouch>;
    FNil: TDictionary<TSym, Boolean>;    // nil olabilecek nesneler
    FBound: TDictionary<TSym, TExpr>;    // gömmenin açtığı değişkene verilen değer
    FSet: TDictionary<TSym, Integer>;    // döngüde kaç kez yazıldığı
    FLabs: TList<TLabel>;
    FDeepNil: Boolean;
    FCell: TTouch;
    FTmp, FTest: TSym;
    function Plain(E: TExpr): Boolean;
    function PlainS(S: TStmt): Boolean;
    procedure MayNil(E: TExpr);
    function RootOf(S: TSym): TSym;
    function CellOf(E: TExpr; out C: TTouch): Boolean;
    procedure Touch(E: TExpr; Write, Read: Boolean; Loop: Boolean = False);
    procedure TouchS(S: TStmt);
    procedure Written(V: TSym);
    procedure Aliases(S: TStmt);
    function Hit(E: TExpr; out Test: Boolean): Boolean;
    function TestStmt(const At: TToken): TStmt;
    function PutE(E: TExpr): TExpr;
    procedure PutS(var S: TStmt);
    procedure Hoist(var S: TStmt);
    procedure HoistAll(var S: TStmt);

  private
    FParser: TParser;
    FNeed: TNeedBody;
    FInfo: TDictionary<TRoutine, TCallee>;
    FR: TRoutine;
    FStack: TList<TRoutine>;
    FGrown, FCold: Integer;
    // dolaşma
    FOnVar: TProc<TExpr, TUse>;
    FOnNode: TProc<TExpr>;
    FOnStmt: TProc<TStmt>;
    // kopyalama
    FMap: TDictionary<TSym, TExpr>;
    FFrom: TRoutine;
    FLab: TLabel;
    FLeaves: Boolean;
    FNew: TList<TSym>;
    // kayıt parçalama
    FRecords: Boolean;                   // bütün kayıt atamaları ayrıca ele alınacak
    FSplit: TDictionary<TSym, TArray<TLeaf>>;

    procedure WalkE(E: TExpr; Use: TUse);
    procedure WalkS(S: TStmt);
    procedure WalkArgs(R: TRoutine; const A: TArray<TExpr>);
    function Info(R: TRoutine; const At: TToken): TCallee;
    function Calm(const B: TArray<TStmt>): Boolean;
    function Simple(E: TExpr): Boolean;
    function Mentions(E: TExpr; S: TSym): Boolean;
    function StaticPath(E: TExpr): Boolean;

    function CloneE(E: TExpr): TExpr;
    function CloneS(S: TStmt; Tail: Boolean): TStmt;
    function NewSym(const Name: string; T: TType): TSym;
    function VarOf(S: TSym; const At: TToken): TExpr;
    function MkStmt(K: TStmtKind; const At: TToken; A: TExpr = nil; B: TExpr = nil): TStmt;

    procedure Order(R: TRoutine);
    procedure OrderS(R: TRoutine; S: TStmt);
    function OrderE(R: TRoutine; E: TExpr; Place: Boolean = False): TExpr;
    procedure OrderAssign(R: TRoutine; S: TStmt);
    procedure Scan(E: TExpr; Root: Boolean; var Seen, Need, Bad: Boolean);
    function Pull(R: TRoutine; E: TExpr; Root: Boolean; Seq: TExpr): TExpr;
    function First(R: TRoutine; E: TExpr; Seq: TExpr): TExpr;

    function Visible(R: TRoutine): Boolean;
    function InlineCall(E: TExpr): TExpr;
    function OptE(E: TExpr): TExpr;
    procedure OptS(var S: TStmt);
    procedure OptAssign(var S: TStmt);

    function LeavesOf(T: TType; Ofs: Integer; var L: TArray<TLeaf>): Boolean;
    procedure SplitRecords(Nested: Boolean);
    procedure FreeLocals(Nested: Boolean);
    function HasNestedRef: Boolean;
    function SplitE(E: TExpr): TExpr;
    procedure SplitS(var S: TStmt);
  public
    /// Gömme ve taşıma yapılmaz: hata ayıklarken kod yazıldığı gibi ilerler
    AsWritten: Boolean;
    constructor Create(AParser: TParser; ANeed: TNeedBody);
    procedure Run(R: TRoutine);
  end;

implementation

const
  // Gömülecek gövdenin en çok düğüm sayısı: kullanıcının fonksiyonuna, Delphi
  // kütüphanesininkine. Kütüphanede 20'den büyüğü hız getirmedi, dosyayı büyüttü
  MAX_SIZE: array[Boolean] of Integer = (40, 20);
  // Bir fonksiyona en çok bu kadar düğüm eklenir
  MAX_GROW = 1500;
  MAX_DEPTH = 8;
  MAX_LEAVES = 16;

constructor TOptimizer.Create(AParser: TParser; ANeed: TNeedBody);
begin
  inherited Create;
  FParser := AParser;
  FNeed := ANeed;
  FInfo := TDictionary<TRoutine, TCallee>.Create;
  FStack := TList<TRoutine>.Create;
  FTouch := TList<TTouch>.Create;
  FNil := TDictionary<TSym, Boolean>.Create;
  FBound := TDictionary<TSym, TExpr>.Create;
  FSet := TDictionary<TSym, Integer>.Create;
  FLabs := TList<TLabel>.Create;
end;

{ --- dolaşma --- }

procedure TOptimizer.WalkArgs(R: TRoutine; const A: TArray<TExpr>);
var
  V: TArray<TSym>;
  I: Integer;
begin
  V := R.Visible;
  for I := 0 to High(A) do
    if (I > High(V)) or V[I].IsRef or not V[I].Typ.IsScalar then
      WalkE(A[I], usPlace)
    else
      WalkE(A[I], usValue);
end;

/// Use: ifadenin bulunduğu yerde nasıl kullanıldığı. Kuşkuda usPlace
procedure TOptimizer.WalkE(E: TExpr; Use: TUse);
var
  X: TExpr;
  S: TStmt;
begin
  if E = nil then
    Exit;
  if Assigned(FOnNode) then
    FOnNode(E);
  case E.Kind of
    ekVar:
      begin
        if Assigned(FOnVar) then
          FOnVar(E, Use);
        WalkE(E.B, usValue);
      end;
    ekField:
      if E.A.Typ.Kind = tyClass then
        WalkE(E.A, usValue)
      else if not E.Typ.IsScalar and not (Use in [usPartRead, usPartWrite]) then
        WalkE(E.A, usPlace)
      else
        case Use of
          usValue: WalkE(E.A, usPartRead);
          usWrite: WalkE(E.A, usPartWrite);
        else
          WalkE(E.A, Use);
        end;
    ekIndex:
      begin
        if not (E.A.Typ.Kind in [tyString, tyAnsi, tyDynArray, tyPointer]) then
          WalkE(E.A, usPlace)
        else if E.Unique then
          WalkE(E.A, usWrite)
        else
          WalkE(E.A, usValue);
        WalkE(E.B, usValue);
      end;
    ekAddr:
      WalkE(E.A, usPlace);
    ekConv:
      if Use = usValue then WalkE(E.A, usValue) else WalkE(E.A, usPlace);
    ekCall, ekNew, ekRecNew, ekCallPtr:
      begin
        if E.A <> nil then
          if not E.A.Typ.IsScalar or (E.Kind = ekCall) and (E.Routine.SelfSym <> nil) and
             (E.Routine.SelfSym.Mode = pmVar) then
            WalkE(E.A, usPlace)
          else
            WalkE(E.A, usValue);
        WalkArgs(E.Routine, E.Args);
      end;
    ekSeq:
      begin
        for S in E.Body do
          WalkS(S);
        WalkE(E.A, Use);
      end;
  else
    for X in E.Args do
      WalkE(X, usValue);
    WalkE(E.A, usValue);
    WalkE(E.B, usValue);
  end;
end;

procedure TOptimizer.WalkS(S: TStmt);
var
  X: TStmt;
  H: THandler;

  /// Kaydın bütünüyle atanan yanı: değişkenin kendisiyse sorun değildir
  procedure Whole(E: TExpr);
  var
    Y: TStmt;
  begin
    if E.Kind = ekSeq then
    begin
      for Y in E.Body do
        WalkS(Y);
      Whole(E.A);
    end
    else if (E.Kind <> ekVar) and (E.Kind <> ekZero) then
      WalkE(E, usPlace);
  end;

begin
  if S = nil then
    Exit;
  if Assigned(FOnStmt) then
    FOnStmt(S);
  if FRecords and (S.Kind = stAssign) and (S.A.Typ.Kind = tyRecord) and (S.A.Typ = S.B.Typ) then
  begin
    Whole(S.A);
    Whole(S.B);
    Exit;
  end;
  case S.Kind of
    stAssign, stExit, stInc, stFor, stModify:
      begin
        WalkE(S.A, usWrite);
        WalkE(S.B, usValue);
        WalkE(S.C, usValue);
      end;
    stBind:
      if S.A.Sym.IsRef then
        WalkE(S.B, usPlace)
      else
        WalkE(S.B, usValue);
  else
    WalkE(S.A, usValue);
    WalkE(S.B, usValue);
    WalkE(S.C, usValue);
  end;
  for X in S.Body do
    WalkS(X);
  for H in S.Handlers do
    WalkS(H.Body);
end;

/// Kökü değişken olan, hesap istemeyen yol: adresi hep aynıdır
function TOptimizer.StaticPath(E: TExpr): Boolean;
begin
  case E.Kind of
    ekVar: Result := E.Typ.Kind <> tyOpenArray;
    ekField: Result := (E.A.Typ.Kind <> tyClass) and StaticPath(E.A);
    ekIndex: Result := (E.A.Typ.Kind = tyArray) and (E.B.Kind = ekConst) and StaticPath(E.A);
  else
    Result := False;
  end;
end;

/// Hesaplanması hiçbir değişkeni değiştirmez
function TOptimizer.Simple(E: TExpr): Boolean;
var
  X: TExpr;
begin
  if E = nil then
    Exit(True);
  if E.Kind in [ekCall, ekCallPtr, ekNew, ekRecNew, ekArrayLit, ekRefOf] then
    Exit(False);
  if (E.Kind = ekIntr) and not (E.Intr in [inAbs .. inLength]) then
    Exit(False);
  if (E.Kind = ekSeq) and not E.Calm then
    Exit(False);
  for X in E.Args do
    if not Simple(X) then
      Exit(False);
  Result := Simple(E.A) and Simple(E.B);
end;

function TOptimizer.Mentions(E: TExpr; S: TSym): Boolean;
var
  X: TExpr;
begin
  if E = nil then
    Exit(False);
  if (E.Kind = ekVar) and (E.Sym = S) or (E.Kind = ekSeq) then
    Exit(True);
  for X in E.Args do
    if Mentions(X, S) then
      Exit(True);
  Result := Mentions(E.A, S) or Mentions(E.B, S);
end;

/// Deyimler yalnızca gömmenin açtığı değişkenlere yazıyor, çağrı da yapmıyor.
/// raise sonrasında hesap sürmediği için onun içine bakılmaz
function TOptimizer.Calm(const B: TArray<TStmt>): Boolean;
var
  S: TStmt;
  X: TExpr;
begin
  Result := False;
  for S in B do
  begin
    if S = nil then
      Continue;
    case S.Kind of
      stRaise, stLeave: Continue;
      stAssign, stInc:
        begin
          X := S.A;
          while (X.Kind = ekField) and (X.A.Typ.Kind <> tyClass) do
            X := X.A;
          if (X.Kind <> ekVar) or not X.Sym.Clone or X.Sym.IsRef or X.Sym.Typ.IsManaged then
            Exit;
        end;
      stBlock, stIf, stCase, stBind, stSeq, stScope: ;
    else
      Exit;
    end;
    if not Simple(S.A) or not Simple(S.B) or not Simple(S.C) or not Calm(S.Body) then
      Exit;
  end;
  Result := True;
end;

{ --- aday fonksiyon --- }

function TOptimizer.Info(R: TRoutine; const At: TToken): TCallee;
var
  P: TSym;
  I: TCallee;
  OldVar: TProc<TExpr, TUse>;
  OldNode: TProc<TExpr>;
  OldStmt: TProc<TStmt>;
  Results, Exits: Integer;

  /// Gövde "Result := değer" veya Exit(değer) ile mi bitiyor. Exits: bu Exit sayısı
  function Ends(S: TStmt; out LastExit: Integer): Boolean;
  var
    J: Integer;
  begin
    LastExit := 0;
    Result := False;
    if S = nil then
      Exit;
    case S.Kind of
      stBlock:
        for J := High(S.Body) downto 0 do
          if S.Body[J] <> nil then
            Exit(Ends(S.Body[J], LastExit));
      stAssign, stExit:
        begin
          Result := (S.A <> nil) and (S.A.Kind = ekVar) and (S.A.Sym = R.ResultSym);
          LastExit := Ord(S.Kind = stExit);
        end;
    end;
  end;

var
  LastExit: Integer;
begin
  if FInfo.TryGetValue(R, Result) then
    Exit;
  I := TCallee.Create;
  Result := I;
  FInfo.Add(R, I);
  if R.IsExternal or R.Async or R.Abstract_ or (R.NewOf <> nil) or (R.ThunkOf <> nil) or R.Anon or FParser.IsRtl(R) or
     (R.Kind = rkDtor) or (R.Kind = rkCtor) and (R.Cls.Kind <> tyRecord) then
    Exit;
  FNeed(R, At);
  Order(R);
  if (R.Body = nil) or R.HasNested or R.HeapFrame or (R.Labels <> nil) then
    Exit;
  for P in R.Params do
  begin
    if P.Captured or (P.Typ.Kind in [tyOpenArray, tyUntyped]) or (P.HighSym <> nil) or
       P.Hidden and (P <> R.SelfSym) then
      Exit;
    if P.Typ.IsManaged and ((P.Mode = pmOut) or (P.Mode = pmValue) and (P <> R.SelfSym) and
       (P.Typ.HasIntf or not P.Typ.IsScalar)) then
      Exit;
  end;
  for P in R.Locals do
    if P.Captured or P.Typ.IsManaged then
      Exit;
  if (R.ResultType <> nil) and R.ResultType.IsManaged and
     (R.ResultType.HasIntf or not R.ResultType.IsScalar) then
    Exit;

  Results := 0;
  Exits := 0;
  I.Written := TDictionary<TSym, Boolean>.Create;
  I.Ok := True;
  I.Calm := True;
  OldVar := FOnVar;
  OldNode := FOnNode;
  OldStmt := FOnStmt;
  FOnVar :=
    procedure(E: TExpr; Use: TUse)
    begin
      if E.Sym = R.ResultSym then
        Inc(Results);
      if Use in [usWrite, usPlace, usPartWrite] then
      begin
        I.Written.AddOrSetValue(E.Sym, True);
        if (E.Sym.Owner <> R) or E.Sym.IsRef and (E.Sym <> R.ResultSym) or E.Sym.Typ.IsManaged then
          I.Calm := False;
      end;
    end;
  FOnNode :=
    procedure(E: TExpr)
    begin
      Inc(I.Size);
      case E.Kind of
        ekCall, ekCallPtr, ekNew, ekRecNew:
          begin
            Inc(I.Size, 2);
            I.Calm := False;
          end;
        ekRefOf, ekSeq: I.Ok := False;
        ekArrayLit: I.Calm := False;
        ekIntr: if not (E.Intr in [inAbs .. inLength]) then I.Calm := False;
      end;
    end;
  FOnStmt :=
    procedure(S: TStmt)
    begin
      Inc(I.Size);
      if not (S.Kind in [stBlock, stAssign, stCall, stIf, stCase, stExit, stInc, stModify, stRaise]) then
        I.Ok := False;
      if S.Kind = stCase then
        Inc(I.Size, Length(S.Ranges));
      if S.Kind = stExit then
        Inc(Exits);
      // Belleğe veya nesneye yazan atama: kökü değişken değilse sessiz sayılmaz
      if (S.Kind in [stAssign, stInc, stModify]) and not StaticPath(S.A) then
        I.Calm := False;
    end;
  WalkS(R.Body);
  FOnVar := OldVar;
  FOnNode := OldNode;
  FOnStmt := OldStmt;

  // Single sonuç yuvarlanarak saklanır, kayıt sonucu kopyadır: değişkeninde kalır
  I.Folds := (R.ResultSym <> nil) and R.ResultType.IsScalar and Ends(R.Body, LastExit) and
    (Results = 1) and (Exits = LastExit) and
    not ((R.ResultType.C.Kind = tyFloat) and (R.ResultType.Size = 4));
  // Sayaçlı sonuç yalnızca doğrudan değere dönüşebiliyorsa
  if (R.ResultType <> nil) and R.ResultType.IsHandle and not I.Folds then
    I.Ok := False;
  for P in R.Params do
    if P.Typ.IsHandle and (P.Mode = pmValue) and (P <> R.SelfSym) and
       (not I.Calm or I.Written.ContainsKey(P)) then
      I.Ok := False; // kendi payını tutması gerekirdi
end;

{ --- kopyalama --- }

function TOptimizer.NewSym(const Name: string; T: TType): TSym;
begin
  Result := TSym.Create(skVar, Name, T);
  Result.Owner := FR;
  Result.UnitFile := FR.UnitFile;
  Result.Clone := True;
  FR.Extra.Add(Result);
end;

function TOptimizer.VarOf(S: TSym; const At: TToken): TExpr;
begin
  Result := TExpr.Create;
  Result.Kind := ekVar;
  Result.Typ := S.Typ;
  Result.Tok := At;
  Result.Sym := S;
end;

function TOptimizer.MkStmt(K: TStmtKind; const At: TToken; A, B: TExpr): TStmt;
begin
  Result := TStmt.Create;
  Result.Kind := K;
  Result.Tok := At;
  Result.A := A;
  Result.B := B;
end;

function TOptimizer.CloneE(E: TExpr): TExpr;
var
  I: Integer;
  M: TExpr;
  S: TSym;
  Map: TDictionary<TSym, TExpr>;
  From: TRoutine;
begin
  if E = nil then
    Exit(nil);
  if (E.Kind = ekVar) and (FMap <> nil) then
  begin
    if not FMap.TryGetValue(E.Sym, M) and (E.Sym.Owner = FFrom) and (FFrom <> FR) then
    begin
      S := NewSym(E.Sym.Name, E.Sym.Typ);
      S.InMemory := E.Sym.InMemory;
      FNew.Add(S);
      M := VarOf(S, E.Tok);
      FMap.Add(E.Sym, M);
    end;
    if M <> nil then
    begin
      // Yerine konan ifade çağıranındır: eşleme onun içine uygulanmaz
      Map := FMap;
      From := FFrom;
      FMap := nil;
      FFrom := nil;
      Result := CloneE(M);
      FMap := Map;
      FFrom := From;
      if Result.Kind = ekVar then
        Result.Typ := E.Decl;
      Exit;
    end;
  end;
  Result := E.Copy;
  Result.A := CloneE(E.A);
  Result.B := CloneE(E.B);
  SetLength(Result.Args, 0);
  SetLength(Result.Args, Length(E.Args));
  for I := 0 to High(E.Args) do
    Result.Args[I] := CloneE(E.Args[I]);
  Result.Body := nil;
  for I := 0 to High(E.Body) do
    Result.Body := Result.Body + [CloneS(E.Body[I], False)];
end;

/// Tail: gövdenin sonundaki deyim. Oradaki Exit için atlamak gerekmez
function TOptimizer.CloneS(S: TStmt; Tail: Boolean): TStmt;
var
  I: Integer;
  X: TStmt;
begin
  if S = nil then
    Exit(nil);
  Result := TStmt.Create;
  Result.Kind := S.Kind;
  Result.Tok := S.Tok;
  Result.Lab := S.Lab;
  Result.A := CloneE(S.A);
  Result.B := CloneE(S.B);
  Result.C := CloneE(S.C);
  Result.Ranges := S.Ranges;
  Result.Down := S.Down;
  Result.Check := S.Check;
  Result.Hold := S.Hold;
  Result.EndLine := S.EndLine;
  Result.EndCol := S.EndCol;
  SetLength(Result.Body, Length(S.Body));
  for I := 0 to High(S.Body) do
    Result.Body[I] := CloneS(S.Body[I], Tail and ((S.Kind in [stIf, stCase]) or
      (S.Kind = stBlock) and (I = High(S.Body))));
  SetLength(Result.Handlers, Length(S.Handlers));
  for I := 0 to High(S.Handlers) do
  begin
    Result.Handlers[I] := S.Handlers[I];
    Result.Handlers[I].Body := CloneS(S.Handlers[I].Body, False);
  end;
  if (S.Kind = stExit) and (FFrom <> nil) and (FFrom <> FR) then
  begin
    // Gömülen gövdede Exit: yalnızca o gövdenin sonuna gider
    X := MkStmt(stBlock, S.Tok);
    if S.A <> nil then
    begin
      Result.Kind := stAssign;
      X.Body := [Result];
    end;
    if not Tail then
    begin
      Result := MkStmt(stLeave, S.Tok);
      Result.Lab := FLab;
      FLeaves := True;
      X.Body := X.Body + [Result];
    end;
    Result := X;
  end;
end;

{ --- gömme --- }

/// İç içe fonksiyonun dıştakileri, gömüleceği yerden de görünüyor mu
function TOptimizer.Visible(R: TRoutine): Boolean;
var
  P: TRoutine;
begin
  if R.Level = 0 then
    Exit(True);
  P := FR;
  while (P <> nil) and (P <> R.Parent) do
  begin
    if P.Anon then
      Exit(False);
    P := P.Parent;
  end;
  Result := P <> nil;
end;

function SameShape(A, B: TType): Boolean;
begin
  A := A.C;
  B := B.C;
  Result := (A = B) or (A.Kind = B.Kind) and (A.Size = B.Size) and (A.Signed = B.Signed) and
    (A.Kind in [tyInt, tyFloat, tyBool, tyChar, tyEnum, tyPointer, tyClass, tyCurrency, tyDynArray, tyString]);
end;

/// Çağrının yerine konacak ifade; gömülemiyorsa nil
function TOptimizer.InlineCall(E: TExpr): TExpr;
var
  R: TRoutine;
  N: TCallee;
  Pre, Post, Zero: TArray<TStmt>;
  Map, SaveMap: TDictionary<TSym, TExpr>;
  Fresh, SaveNew: TList<TSym>;
  SaveFrom: TRoutine;
  SaveLab, Lab: TLabel;
  SaveLeaves, HasLeave, Last: Boolean;
  Vis: TArray<TSym>;
  Rec, S: TSym;
  Body, X, Scope: TStmt;
  Value: TExpr;
  I: Integer;
  Seen: TList<TSym>;

  /// Sonraki parametreler arasında değişken değiştirebilecek bir hesap var mı
  function LaterBusy(From: Integer): Boolean;
  var
    J: Integer;
  begin
    for J := From to High(E.Args) do
      if not Simple(E.Args[J]) then
        Exit(True);
    Result := False;
  end;

  procedure Bind(P: TSym; A: TExpr; ByRef, Check, Busy: Boolean);
  var
    Q: TSym;
    B: TStmt;
  begin
    Q := NewSym(P.Name, P.Typ);
    if ByRef then
    begin
      Q.IsParam := True;
      Q.Mode := pmVar;
    end
    else
      Q.InMemory := P.InMemory;
    Q.NonNil := Check;
    B := MkStmt(stBind, A.Tok, VarOf(Q, A.Tok), A);
    B.Check := Check;
    B.Hold := Busy and P.Typ.IsHandle;
    Pre := Pre + [B];
    Map.AddOrSetValue(P, VarOf(Q, A.Tok));
  end;

  procedure Param(P: TSym; A: TExpr; Next: Integer);
  var
    Busy, Ref: Boolean;
    C: TSym;
  begin
    // Önceki gömmeden gelen hesap, kendi sırasında yapılır
    while (A.Kind = ekSeq) and not A.Own do
    begin
      Pre := Pre + A.Body;
      A := A.A;
    end;
    Busy := LaterBusy(Next);
    if (A.Kind = ekSeq) and A.Own and N.Calm and not Busy then
    begin
      Pre := Pre + A.Body;
      A := A.A;
    end;
    Ref := P.IsRef or (P = R.SelfSym) and (P.Mode = pmVar);
    if (P = R.SelfSym) and not Ref then
    begin
      if (A.Kind = ekVar) and (A.Sym = FR.SelfSym) and not FR.SelfTested and not R.SelfTested and
         not A.Sym.InMemory and not N.Written.ContainsKey(P) then
        Map.AddOrSetValue(P, A)
      else
        Bind(P, A, False, (R.Cls.Kind = tyClass) and not R.ClassMeth and R.UsesSelf and not R.SelfTested, Busy);
      Exit;
    end;
    // Yalın değerin metodu (string.Length gibi): değiştirmiyorsa değeri yeter
    if Ref and (P = R.SelfSym) and P.Typ.IsScalar and not N.Written.ContainsKey(P) and
       ((A.Kind = ekTemp) or N.Calm and not Busy) then
    begin
      if A.Kind = ekTemp then
        A := A.A;
      Bind(P, A, False, False, Busy);
      Exit;
    end;
    if Ref or not P.Typ.IsScalar then
    begin
      if StaticPath(A) and (not P.Typ.IsScalar or SameShape(A.Typ, P.Typ)) then
        Map.AddOrSetValue(P, A)
      else
        Bind(P, A, True, False, False);
      if not Ref and (N.Written.ContainsKey(P) or not N.Calm) then
      begin
        // Değerle geçen kayıt: bütün parametreler hesaplandıktan sonra kopyalanır
        C := NewSym(P.Name, P.Typ);
        Post := Post + [MkStmt(stAssign, A.Tok, VarOf(C, A.Tok), Map[P])];
        Map[P] := VarOf(C, A.Tok);
      end;
      Exit;
    end;
    if not N.Written.ContainsKey(P) and SameShape(A.Typ, P.Typ) and
       ((A.Kind = ekConst) or (A.Kind = ekVar) and SameShape(A.Sym.Typ, P.Typ) and (A.Sym.Owner = FR) and not A.Sym.InMemory and
        not A.Sym.IsRef and not Busy and not P.Typ.IsHandle) then
      Map.AddOrSetValue(P, A)
    else
      Bind(P, A, False, False, Busy);
  end;

  /// Son deyimdeki "Result := değer" silinir, değer döner (bkz. TCallee.Folds)
  function Fold(var B: TStmt): TExpr;
  var
    J: Integer;
  begin
    Result := nil;
    if B = nil then
      Exit;
    if (B.Kind = stAssign) and (B.A.Kind = ekVar) and (B.A.Sym = Map[R.ResultSym].Sym) then
    begin
      Result := B.B;
      B := nil;
    end
    else if B.Kind = stBlock then
    begin
      J := High(B.Body);
      while (J >= 0) and (B.Body[J] = nil) do
        Dec(J);
      if J >= 0 then
        Result := Fold(B.Body[J]);
    end;
  end;

  /// İlk deyimlerde doğrudan değer alanlar sıfırlanmaz
  procedure FirstAssigned(B: TStmt; var Go: Boolean);
  var
    Y: TStmt;
    Z: TSym;
  begin
    if (B = nil) or not Go then
      Exit;
    if B.Kind = stBlock then
    begin
      for Y in B.Body do
        FirstAssigned(Y, Go);
      Exit;
    end;
    Go := (B.Kind = stAssign) and (B.A.Kind = ekVar);
    if not Go then
      Exit;
    for Z in Fresh do
      if Mentions(B.B, Z) and not Seen.Contains(Z) then
        Seen.Add(Z);
    if not Seen.Contains(B.A.Sym) then
      Fresh.Remove(B.A.Sym);
  end;

  function Empty(B: TStmt): Boolean;
  var
    Y: TStmt;
  begin
    if B = nil then
      Exit(True);
    Result := B.Kind = stBlock;
    for Y in B.Body do
      Result := Result and Empty(Y);
  end;

begin
  Result := nil;
  R := E.Routine;
  if E.Virt or (FCold > 0) or (FGrown > MAX_GROW) or (FStack.Count >= MAX_DEPTH) or (R = FR) or
     FStack.Contains(R) or not Visible(R) then
    Exit;
  if (E.Kind = ekRecNew) and (E.Typ.IsManaged or (E.Typ.Kind <> tyRecord)) then
    Exit;
  if (E.Kind = ekCall) and (R.Kind <> rkProc) then
    Exit;
  N := Info(R, E.Tok);
  if not N.Ok or (N.Size > MAX_SIZE[FR.UnitFile.IsLib]) then
    Exit;
  Vis := R.Visible;
  if Length(Vis) <> Length(E.Args) then
    Exit;
  Inc(FGrown, N.Size);

  Map := TDictionary<TSym, TExpr>.Create;
  Fresh := TList<TSym>.Create;
  Pre := nil;
  Post := nil;
  Rec := nil;
  if E.Kind = ekRecNew then
  begin
    Rec := NewSym(E.Typ.Name, E.Typ);
    X := MkStmt(stAssign, E.Tok, VarOf(Rec, E.Tok), TExpr.Create);
    X.B.Kind := ekZero;
    X.B.Typ := E.Typ;
    X.B.Tok := E.Tok;
    Pre := [X];
    Map.Add(R.SelfSym, VarOf(Rec, E.Tok));
  end
  else if R.SelfSym <> nil then
    Param(R.SelfSym, E.A, 0);
  for I := 0 to High(Vis) do
    Param(Vis[I], E.Args[I], I + 1);

  SaveMap := FMap;
  SaveNew := FNew;
  SaveFrom := FFrom;
  SaveLab := FLab;
  SaveLeaves := FLeaves;
  FMap := Map;
  FNew := Fresh;
  FFrom := R;
  Lab := TLabel.Create;
  FLab := Lab;
  FLeaves := False;
  if R.ResultSym <> nil then
  begin
    S := NewSym('Result', R.ResultType);
    S.InMemory := R.ResultSym.InMemory;
    Fresh.Add(S);
    Map.Add(R.ResultSym, VarOf(S, E.Tok));
  end;
  Body := CloneS(R.Body, True);
  HasLeave := FLeaves;
  FMap := SaveMap;
  FNew := SaveNew;
  FFrom := SaveFrom;
  FLab := SaveLab;
  FLeaves := SaveLeaves;

  Value := nil;
  if R.ResultSym <> nil then
  begin
    if N.Folds then
    begin
      Value := Fold(Body);
      Fresh.Remove(Map[R.ResultSym].Sym);
      if Value = nil then
        FParser.Fail(E.Tok, 'internal error: result of the inlined function not found');
    end;
  end
  else if Rec <> nil then
    Value := VarOf(Rec, E.Tok);
  FStack.Add(R);
  OptS(Body);
  Value := OptE(Value);
  FStack.Delete(FStack.Count - 1);
  if (Value = nil) and (R.ResultSym <> nil) then
  begin
    Value := VarOf(Map[R.ResultSym].Sym, E.Tok);
    Value.Typ := E.Decl;
  end;

  Seen := TList<TSym>.Create;
  Last := True;
  FirstAssigned(Body, Last);
  Seen.Free;
  Zero := nil;
  for S in Fresh do
    if S.Typ.IsScalar then
    begin
      X := MkStmt(stAssign, E.Tok, VarOf(S, E.Tok), TExpr.Create);
      X.B.Kind := ekZero;
      X.B.Typ := S.Typ;
      X.B.Tok := E.Tok;
      Zero := Zero + [X];
    end;

  Pre := Pre + Post + Zero;
  if not Empty(Body) then
  begin
    Scope := MkStmt(stScope, E.Tok);
    if HasLeave then
      Scope.Lab := Lab;
    Scope.Body := [Body];
    Pre := Pre + [Scope];
  end;

  Result := TExpr.Create;
  Result.Kind := ekSeq;
  Result.Typ := E.Decl;
  Result.Tok := E.Tok;
  Result.Body := Pre;
  Result.A := Value;
  Result.Calm := Calm(Pre);
  // Fonksiyonun döndürdüğü string deyim boyunca yaşar; alanın kendisi ise
  // sonraki çağrıda değişebilir. Hemen okunmayacaksa payı alınır (bkz. OptE)
  Result.Own := (Value <> nil) and Value.Typ.IsHandle;
  if (Length(Pre) = 0) and (Value <> nil) and not Result.Own then
    Result := Value;
  Map.Free;
  Fresh.Free;
end;

function TOptimizer.OptE(E: TExpr): TExpr;
var
  I: Integer;
  X: TExpr;
begin
  if E = nil then
    Exit(nil);
  for I := 0 to High(E.Body) do
    OptS(E.Body[I]); // Order'ın öne aldıkları
  E.A := OptE(E.A);
  E.B := OptE(E.B);
  for I := 0 to High(E.Args) do
    E.Args[I] := OptE(E.Args[I]);
  Result := E;
  case E.Kind of
    ekCall, ekRecNew:
      begin
        X := InlineCall(E);
        if X <> nil then
          Result := X;
      end;
    ekField:
      // Kayıt döndüren gömülmüş çağrının alanı: yalnızca o alan okunur
      if (E.A.Kind = ekSeq) and (E.A.Typ.Kind = tyRecord) then
      begin
        Result := E.A;
        E.A := Result.A;
        Result.A := E;
        Result.Typ := E.Decl;
      end;
    ekIndex:
      // Değer hemen okunuyor: pay almaya gerek yok
      if (E.A.Kind = ekSeq) and Simple(E.B) then
      begin
        E.A.Own := False;
        if Length(E.A.Body) = 0 then
          E.A := E.A.A;
      end;
    ekIntr:
      if (E.Intr = inLength) and (E.A.Kind = ekSeq) then
      begin
        E.A.Own := False;
        if Length(E.A.Body) = 0 then
          E.A := E.A.A;
      end;
  end;
end;

procedure TOptimizer.OptS(var S: TStmt);
var
  I: Integer;
  X, Moved: TStmt;
begin
  if S = nil then
    Exit;
  if S.Kind = stRaise then
    Inc(FCold); // az geçilen yol: büyütmeye değmez
  S.A := OptE(S.A);
  if S.Kind = stModify then
  begin
    for I := 0 to High(S.B.Args) do
      S.B.Args[I] := OptE(S.B.Args[I]);
  end
  else
    S.B := OptE(S.B);
  S.C := OptE(S.C);
  if S.Kind = stRaise then
    Dec(FCold);
  for I := 0 to High(S.Body) do
    OptS(S.Body[I]);
  for I := 0 to High(S.Handlers) do
    OptS(S.Handlers[I].Body);
  case S.Kind of
    stCall:
      if (S.A.Kind = ekSeq) and (S.A.A = nil) then
      begin
        S.Kind := stSeq;
        S.Body := S.A.Body;
        S.A := nil;
      end;
    stExit:
      if (S.B <> nil) and ((S.B.Kind = ekSeq) or not S.B.Typ.IsScalar) then
      begin
        Moved := MkStmt(stAssign, S.Tok, S.A, S.B);
        OptAssign(Moved);
        S.A := nil;
        S.B := nil;
        X := MkStmt(stBlock, S.Tok);
        X.Body := [nil, S];
        X.Body[0] := Moved;
        S := X;
      end;
    stAssign:
      OptAssign(S);
  end;
end;

/// Önce gömülen hesap, sonra yalın atama
procedure TOptimizer.OptAssign(var S: TStmt);
var
  X: TStmt;
begin
  if (S.B.Kind = ekSeq) and (Length(S.B.Body) > 0) and
     (StaticPath(S.A) or S.B.Calm and Simple(S.A)) then
  begin
    X := MkStmt(stSeq, S.Tok);
    X.Body := S.B.Body + [MkStmt(stAssign, S.Tok, S.A, S.B.A)];
    S := X;
  end;
end;

{ --- kayıt parçalama --- }

function TOptimizer.LeavesOf(T: TType; Ofs: Integer; var L: TArray<TLeaf>): Boolean;
var
  F: TSym;
  X: TLeaf;
  Y: TLeaf;
begin
  if (T.Kind <> tyRecord) or (T.Fields = nil) or (T.Vari <> 0) or T.IsManaged then
    Exit(False);
  for F in T.Fields do
    if F.Typ.C.IsScalar then
    begin
      X.Ofs := Ofs + F.Ofs;
      X.Typ := F.Typ;
      X.Sym := nil;
      // case'li kayıtta alanlar aynı yeri paylaşır
      for Y in L do
        if (X.Ofs < Y.Ofs + Y.Typ.Size) and (Y.Ofs < X.Ofs + X.Typ.Size) then
          Exit(False);
      L := L + [X];
      if Length(L) > MAX_LEAVES then
        Exit(False);
    end
    else if not LeavesOf(F.Typ.C, Ofs + F.Ofs, L) then
      Exit(False);
  Result := True;
end;

/// Bütünüyle atanan kayıtlarda iki yan da aynı türdendir
procedure TOptimizer.SplitRecords(Nested: Boolean);
var
  Bad: TDictionary<TSym, Boolean>;
  All: TList<TSym>;
  S: TSym;
  L: TArray<TLeaf>;
  I: Integer;
begin
  FSplit := TDictionary<TSym, TArray<TLeaf>>.Create;
  Bad := TDictionary<TSym, Boolean>.Create;
  All := TList<TSym>.Create;
  FOnVar :=
    procedure(E: TExpr; Use: TUse)
    begin
      if not (Use in [usPartRead, usPartWrite]) then
        Bad.AddOrSetValue(E.Sym, True);
    end;
  FOnNode := nil;
  // Beklenen çağrının sonucu bloktan bütün olarak kopyalanır (TCodeGen.AwaitStmt)
  FOnStmt :=
    procedure(X: TStmt)
    begin
      if (X.Kind = stAssign) and (X.B <> nil) and (X.B.Kind = ekCall) and X.B.Routine.Async and (X.A.Kind = ekVar) then
        Bad.AddOrSetValue(X.A.Sym, True);
    end;
  FRecords := True;
  WalkS(FR.Opt);
  FRecords := False;
  FOnVar := nil;
  FOnStmt := nil;
  for S in FR.Locals do
    All.Add(S);
  for S in FR.Extra do
    All.Add(S);
  for S in All do
    if (S.Typ.Kind = tyRecord) and not S.IsRef and not S.Captured and not (S.Shared and Nested) and
       not Bad.ContainsKey(S) then
    begin
      L := nil;
      if not LeavesOf(S.Typ, 0, L) then
        Continue;
      for I := 0 to High(L) do
        L[I].Sym := NewSym(S.Name, L[I].Typ);
      FSplit.Add(S, L);
      S.Split := True;
    end;
  if FSplit.Count > 0 then
    SplitS(FR.Opt);
  FSplit.Free;
  Bad.Free;
  All.Free;
end;

function TOptimizer.SplitE(E: TExpr): TExpr;
var
  I, Ofs: Integer;
  X: TExpr;
  L: TArray<TLeaf>;
begin
  if E = nil then
    Exit(nil);
  if E.Kind = ekField then
  begin
    X := E;
    Ofs := 0;
    while (X.Kind = ekField) and (X.A.Typ.Kind <> tyClass) do
    begin
      Inc(Ofs, X.Sym.Ofs);
      X := X.A;
    end;
    if (X.Kind = ekVar) and FSplit.TryGetValue(X.Sym, L) then
      for I := 0 to High(L) do
        if L[I].Ofs = Ofs then
        begin
          Result := VarOf(L[I].Sym, E.Tok);
          Result.Typ := E.Decl;
          Exit;
        end;
  end;
  Result := E;
  E.A := SplitE(E.A);
  E.B := SplitE(E.B);
  for I := 0 to High(E.Args) do
    E.Args[I] := SplitE(E.Args[I]);
  for I := 0 to High(E.Body) do
    SplitS(E.Body[I]);
end;

/// Parçalanan kaydın atanması: alanlar tek tek. Öbür yan bellekteyse adresi bir
/// kez hesaplanır
procedure TOptimizer.SplitS(var S: TStmt);
var
  I: Integer;
  LA, LB, L: TArray<TLeaf>;
  Src: TExpr;
  Pre, Bind: TArray<TStmt>;
  X: TStmt;

  function Split(E: TExpr): TArray<TLeaf>;
  begin
    if (E.Kind <> ekVar) or not FSplit.TryGetValue(E.Sym, Result) then
      Result := nil;
  end;

  function ByRef(E: TExpr): TExpr;
  var
    Q: TSym;
  begin
    if (E.Kind = ekZero) or StaticPath(E) then
      Exit(E);
    Q := NewSym('', E.Typ);
    Q.IsParam := True;
    Q.Mode := pmVar;
    Result := VarOf(Q, E.Tok);
    Bind := Bind + [MkStmt(stBind, E.Tok, Result, E)];
  end;

  function Part(const Own: TArray<TLeaf>; J: Integer; E: TExpr): TExpr;
  var
    F: TSym;
  begin
    if Own <> nil then
      Exit(VarOf(Own[J].Sym, S.Tok));
    Result := TExpr.Create;
    Result.Tok := S.Tok;
    Result.Typ := L[J].Typ;
    if E.Kind = ekZero then
    begin
      Result.Kind := ekZero;
      Exit;
    end;
    F := TSym.Create(skField, '', L[J].Typ);
    F.Ofs := L[J].Ofs;
    Result.Kind := ekField;
    Result.Sym := F;
    Result.A := E;
  end;

begin
  if S = nil then
    Exit;
  if (S.Kind = stAssign) and (S.A.Typ.Kind = tyRecord) then
  begin
    Src := S.B;
    Pre := nil;
    while Src.Kind = ekSeq do
    begin
      Pre := Pre + Src.Body;
      Src := Src.A;
    end;
    LA := Split(S.A);
    LB := Split(Src);
    L := LA;
    if L = nil then
      L := LB;
    if L <> nil then
    begin
      for I := 0 to High(Pre) do
        SplitS(Pre[I]);
      Bind := nil;
      if LA = nil then
        S.A := ByRef(SplitE(S.A));
      if LB = nil then
        Src := ByRef(SplitE(Src));
      X := MkStmt(stSeq, S.Tok);
      // Hedef adresi gömülen hesaptan önce bulunur (Pre boş değilse hedef değişken değildir)
      if LA = nil then X.Body := Bind + Pre else X.Body := Pre + Bind;
      for I := 0 to High(L) do
        X.Body := X.Body + [MkStmt(stAssign, S.Tok, Part(LA, I, S.A), Part(LB, I, Src))];
      S := X;
      Exit;
    end;
  end;
  S.A := SplitE(S.A);
  S.B := SplitE(S.B);
  S.C := SplitE(S.C);
  for I := 0 to High(S.Body) do
    SplitS(S.Body[I]);
  for I := 0 to High(S.Handlers) do
    SplitS(S.Handlers[I].Body);
end;

{ --- bellekte durması gerekmeyen yereller --- }

/// Gövdede hâlâ çağrılan iç içe veya anonim fonksiyon kaldı mı
function TOptimizer.HasNestedRef: Boolean;
var
  Found: Boolean;
begin
  Found := False;
  FOnNode :=
    procedure(E: TExpr)
    begin
      if (E.Routine <> nil) and ((E.Routine.Level > 0) or E.Routine.Anon) then
        Found := True;
    end;
  WalkS(FR.Opt);
  FOnNode := nil;
  Result := Found;
end;

/// Çözümleyici, var parametreye verilen veya iç fonksiyonun kullandığı değişkeni
/// belleğe koyar. O çağrılar gömüldüyse değişken yine wasm değişkeni olabilir
procedure TOptimizer.FreeLocals(Nested: Boolean);
var
  Used: TDictionary<TSym, Boolean>;
  All: TList<TSym>;
  S: TSym;
begin
  Used := TDictionary<TSym, Boolean>.Create;
  All := TList<TSym>.Create;
  FOnVar :=
    procedure(E: TExpr; Use: TUse)
    begin
      if not (Use in [usValue, usWrite]) then
        Used.AddOrSetValue(E.Sym, True);
    end;
  WalkS(FR.Opt);
  FOnVar := nil;
  All.AddRange(FR.Params);
  All.AddRange(FR.Locals);
  All.AddRange(FR.Extra);
  if FR.ResultSym <> nil then
    All.Add(FR.ResultSym);
  for S in All do
    if S.InMemory and not S.Captured and not (S.Shared and Nested) and
       (S.IsRef or S.Typ.IsScalar and not Used.ContainsKey(S)) then
      S.InMemory := False;
  Used.Free;
  All.Free;
end;

{ --- döngüdeki bellek değişkenleri --- }

{ "for I := ... do FToplam := FToplam + X": alan her adımda bellekten okunup
  yazılırsa her adım bir öncekinin yazmasını bekler. Döngüden önce bir wasm
  değişkenine alınır, çıkışta yerine yazılır. Koşulları:
  - döngüde hiç çağrı yoktur, exception çıkamaz ve döngüden Exit ile çıkılmaz
    (belleğin ara halini kimse göremez),
  - aynı yere başka bir yoldan erişilmediği kesindir: işaretçi ve var parametresi
    her yeri gösterebilir; iki ayrı nesne değişkeni aynı nesne olabilir.
  Nesne nil ise ilk erişim yine hata verir: okuma denetimsiz yapılır, denetim
  döngünün içinde kalır. Sayı sığmayınca (Trunc) programın durması exception
  sayılmaz. }

const
  NUMERIC = [tyInt, tyFloat, tyBool, tyChar, tyEnum, tyPointer, tyClass, tyClassRef, tyNil, tyCurrency];

function TTouch.Same(const X: TTouch): Boolean;
begin
  Result := Static_ and X.Static_ and (Kind = X.Kind) and (Sym = X.Sym) and (Base = X.Base) and
    (Ofs = X.Ofs) and (Typ.C.Kind = X.Typ.C.Kind) and (Typ.Size = X.Typ.Size) and
    (Typ.C.Signed = X.Typ.C.Signed);
end;

/// Nesne değişkeni nil olamaz (TCodeGen.IsSelf ile aynı)
function NotNil(E: TExpr): Boolean;
begin
  Result := (E.Kind = ekVar) and (E.Sym.NonNil or (E.Sym.Owner <> nil) and (E.Sym.Owner.SelfSym = E.Sym) and
    not E.Sym.Owner.SelfTested);
end;

procedure TOptimizer.MayNil(E: TExpr);
begin
  if NotNil(E) then
    Exit;
  if (E.Kind = ekVar) and (E.Sym.Owner = FR) and not E.Sym.InMemory and not E.Sym.IsRef then
    FNil.AddOrSetValue(RootOf(E.Sym), True)
  else
    FDeepNil := True;
end;

/// Yalın hesap: çağrı yapmaz, bellek ayırmaz, nil nesne dışında hata vermez
function TOptimizer.Plain(E: TExpr): Boolean;
var
  X: TExpr;
  S: TStmt;
begin
  if E = nil then
    Exit(True);
  Result := False;
  case E.Kind of
    ekConst, ekZero:
      if not E.Typ.IsScalar then
        Exit;
    ekVar:
      if E.B <> nil then
        Exit;
    ekField:
      if E.A.Typ.Kind = tyClass then
        MayNil(E.A);
    ekIndex:
      if E.Unique or not (E.A.Typ.Kind in [tyString, tyAnsi, tyDynArray, tyPointer, tyArray, tyOpenArray]) then
        Exit;
    ekDeref: ;
    ekBin:
      begin
        if not (E.Typ.Kind in NUMERIC) or not (E.A.Typ.Kind in NUMERIC) or not (E.B.Typ.Kind in NUMERIC) then
          Exit;
        if (E.Op in [opDivI, opMod]) and ((E.B.Kind <> ekConst) or (E.B.Val.I = 0)) then
          Exit;
      end;
    ekNeg, ekNot, ekConv:
      if not (E.Typ.Kind in NUMERIC) or not (E.A.Typ.Kind in NUMERIC) then
        Exit;
    ekIntr:
      if not (E.Intr in [inAbs .. inLength]) or (E.Intr <> inLength) and not (E.A.Typ.Kind in NUMERIC) then
        Exit;
    ekSeq:
      begin
        if E.Own or (E.A = nil) then
          Exit;
        for S in E.Body do
          if not PlainS(S) then
            Exit;
      end;
  else
    Exit;
  end;
  for X in E.Args do
    if not Plain(X) then
      Exit;
  Result := Plain(E.A) and Plain(E.B);
end;

/// Döngüdeki deyim: Plain hesaplar; döngünün dışına atlamaz
function TOptimizer.PlainS(S: TStmt): Boolean;
var
  X: TStmt;
begin
  if S = nil then
    Exit(True);
  Result := False;
  case S.Kind of
    stBlock, stIf, stWhile, stRepeat, stCase, stBreak, stContinue, stSeq: ;
    stAssign, stInc, stFor:
      if not (S.A.Typ.Kind in NUMERIC) or (S.B <> nil) and not (S.B.Typ.Kind in NUMERIC) then
        Exit;
    stBind:
      begin
        if S.Hold then
          Exit;
        if S.Check then
          MayNil(S.B);
      end;
    stScope:
      if S.Lab <> nil then
        FLabs.Add(S.Lab);
    stLeave:
      if not FLabs.Contains(S.Lab) then
        Exit;
  else
    Exit;
  end;
  if S.Handlers <> nil then
    Exit;
  if (S.Kind <> stBind) and not Plain(S.A) or not Plain(S.B) or not Plain(S.C) then
    Exit;
  for X in S.Body do
    if not PlainS(X) then
      Exit;
  Result := True;
end;

procedure TOptimizer.Written(V: TSym);
var
  N: Integer;
begin
  if not FSet.TryGetValue(V, N) then
    N := 0;
  FSet.AddOrSetValue(V, N + 1);
end;

/// Döngüde hangi değişkenlere yazılıyor, gömmenin değişkenleri neyi tutuyor
procedure TOptimizer.Aliases(S: TStmt);
begin
  FSet.Clear;
  FBound.Clear;
  FNil.Clear;
  FLabs.Clear;
  FDeepNil := False;
  FOnNode := nil;
  FOnVar :=
    procedure(E: TExpr; Use: TUse)
    begin
      if Use in [usWrite, usPlace, usPartWrite] then
        Written(E.Sym);
    end;
  FOnStmt :=
    procedure(X: TStmt)
    begin
      if X.Kind = stBind then
      begin
        Written(X.A.Sym);
        FBound.AddOrSetValue(X.A.Sym, X.B);
      end;
    end;
  WalkS(S);
  FOnVar := nil;
  FOnStmt := nil;
end;

/// Döngüde bir kez "Q := T" ile bağlanan değişkenin yerine T
function TOptimizer.RootOf(S: TSym): TSym;
var
  B: TExpr;
  N: Integer;
begin
  Result := S;
  while FBound.TryGetValue(Result, B) and FSet.TryGetValue(Result, N) and (N = 1) and not Result.IsRef and
    (B.Kind = ekVar) and (B.Sym.Owner = FR) and not B.Sym.InMemory and not B.Sym.IsRef do
    Result := B.Sym;
end;

/// E'nin bellekteki yeri. Wasm değişkeniyse False
function TOptimizer.CellOf(E: TExpr; out C: TTouch): Boolean;
var
  X, B: TExpr;
  N: Integer;
  T: TType;
begin
  Result := True;
  C := Default(TTouch);
  C.Static_ := True;
  C.Kind := ckWild;
  C.Typ := E.Decl;
  T := C.Typ;
  X := E;
  while (X.Kind = ekField) and (X.A.Typ.Kind <> tyClass) or
    (X.Kind = ekIndex) and (X.A.Typ.Kind in [tyArray, tyOpenArray]) do
  begin
    if X.Kind = ekIndex then
      C.Static_ := False
    else
      Inc(C.Ofs, X.Sym.Ofs);
    X := X.A;
  end;
  case X.Kind of
    ekVar:
      begin
        C.Sym := X.Sym;
        if X.Sym.IsRef then
        begin
          C.Kind := ckRef;
          // Gömmede adresle bağlanan parametre: asıl yerin türü bilinir
          if FBound.TryGetValue(X.Sym, B) then
          begin
            if FSet.TryGetValue(X.Sym, N) and (N = 1) and (B.Kind in [ekVar, ekField, ekIndex]) and
               not CellOf(B, C) then
              C.Kind := ckWild;
            C.Typ := T;
            C.Static_ := False;
          end;
        end
        else if (X.Sym.Owner = FR) and not X.Sym.InMemory and X.Sym.Typ.IsScalar then
          Exit(False)
        else
          C.Kind := ckVar;
      end;
    ekField:
      begin
        C.Kind := ckField;
        C.Sym := X.Sym;
        if (X.A.Kind = ekVar) and (X.A.Sym.Owner = FR) and not X.A.Sym.InMemory and not X.A.Sym.IsRef then
          C.Base := RootOf(X.A.Sym);
        // Nesne değişkeni döngüde değişiyorsa hangi nesne olduğu bilinmez
        if (C.Base <> nil) and FSet.ContainsKey(C.Base) then
          C.Base := nil;
        if C.Base = nil then
          C.Static_ := False;
      end;
    ekIndex:
      begin
        C.Static_ := False;
        if X.A.Typ.Kind in [tyString, tyAnsi, tyDynArray] then
          C.Kind := ckHeap;
      end;
  else
    C.Static_ := False;
  end;
end;

procedure TOptimizer.Touch(E: TExpr; Write, Read, Loop: Boolean);
var
  X: TExpr;
  S: TStmt;
  C: TTouch;
begin
  if E = nil then
    Exit;
  if not (E.Kind in [ekVar, ekField, ekIndex, ekDeref]) then
  begin
    for S in E.Body do
      TouchS(S);
    for X in E.Args do
      Touch(X, False, True);
    Touch(E.A, False, True);
    Touch(E.B, False, True);
    Exit;
  end;
  if CellOf(E, C) then
  begin
    C.Write := Write;
    C.Read := Read;
    C.Loop := Loop;
    FTouch.Add(C);
  end;
  // Adresin hesabında okunanlar
  X := E;
  while (X.Kind = ekField) and (X.A.Typ.Kind <> tyClass) or
    (X.Kind = ekIndex) and (X.A.Typ.Kind in [tyArray, tyOpenArray]) do
  begin
    if X.Kind = ekIndex then
      Touch(X.B, False, True);
    X := X.A;
  end;
  if X.Kind = ekVar then
    Exit;
  if not (X.Kind in [ekField, ekIndex, ekDeref]) then
    Touch(X, False, True)
  else
  begin
    Touch(X.A, False, True);
    Touch(X.B, False, True);
  end;
end;

procedure TOptimizer.TouchS(S: TStmt);
var
  X: TStmt;
begin
  if S = nil then
    Exit;
  case S.Kind of
    stAssign: Touch(S.A, True, False);
    stInc: Touch(S.A, True, True);
    stFor: Touch(S.A, True, True, True);
    stBind:
      if S.A.Sym.IsRef then
      begin
        // Adresi alınan yer belleğin kendisinde kalmalı
        Touch(S.B, True, True, True);
        Exit;
      end;
  else
    Touch(S.A, False, True);
  end;
  Touch(S.B, False, True);
  Touch(S.C, False, True);
  for X in S.Body do
    TouchS(X);
end;

/// E değişkene alınan yer mi. Test: erişim nil denetimi de yapıyordu
function TOptimizer.Hit(E: TExpr; out Test: Boolean): Boolean;
var
  C: TTouch;
  X: TExpr;
begin
  Test := False;
  Result := (E <> nil) and (E.Kind in [ekVar, ekField]) and CellOf(E, C) and C.Same(FCell);
  if Result and (C.Kind = ckField) then
  begin
    X := E;
    while X.A.Typ.Kind <> tyClass do
      X := X.A;
    Test := not NotNil(X.A);
  end;
end;

function TOptimizer.TestStmt(const At: TToken): TStmt;
begin
  if FTest = nil then
  begin
    FTest := NewSym(FCell.Base.Name, FCell.Base.Typ);
    FTest.NonNil := True;
  end;
  Result := MkStmt(stBind, At, VarOf(FTest, At), VarOf(FCell.Base, At));
  Result.Check := True;
end;

function TOptimizer.PutE(E: TExpr): TExpr;
var
  I: Integer;
  Test: Boolean;
begin
  if E = nil then
    Exit(nil);
  if Hit(E, Test) then
  begin
    Result := VarOf(FTmp, E.Tok);
    Result.Typ := E.Decl;
    if Test then
    begin
      E := TExpr.Create;
      E.Kind := ekSeq;
      E.Typ := Result.Decl;
      E.Tok := Result.Tok;
      E.Body := [TestStmt(E.Tok)];
      E.Calm := True;
      E.A := Result;
      Result := E;
    end;
    Exit;
  end;
  Result := E;
  E.A := PutE(E.A);
  E.B := PutE(E.B);
  for I := 0 to High(E.Args) do
    E.Args[I] := PutE(E.Args[I]);
  for I := 0 to High(E.Body) do
    PutS(E.Body[I]);
end;

procedure TOptimizer.PutS(var S: TStmt);
var
  I: Integer;
  Test: Boolean;
  X: TStmt;
  T: TToken;
  D: TType;
begin
  if S = nil then
    Exit;
  Test := False;
  if S.Kind <> stBind then
    if (S.Kind in [stAssign, stInc]) and Hit(S.A, Test) then
    begin
      T := S.A.Tok;
      D := S.A.Decl;
      S.A := VarOf(FTmp, T);
      S.A.Typ := D;
    end
    else
      S.A := PutE(S.A);
  S.B := PutE(S.B);
  S.C := PutE(S.C);
  for I := 0 to High(S.Body) do
    PutS(S.Body[I]);
  if Test then
  begin
    X := MkStmt(stSeq, S.Tok);
    X.Body := [TestStmt(S.Tok), S];
    S := X;
  end;
end;

procedure TOptimizer.Hoist(var S: TStmt);
var
  I, J: Integer;
  C, D: TTouch;
  Cells: TList<TTouch>;
  Only: TSym;
  Ok, Known: Boolean;
  Pre, Post: TArray<TStmt>;
  X: TStmt;
  P: TExpr;

  /// Yerin kendisi; nesne nil olsa da hata vermeden
  function Place: TExpr;
  var
    F: TSym;
    B: TStmt;
    Root: TExpr;
  begin
    if FCell.Kind <> ckField then
    begin
      Result := VarOf(FCell.Sym, S.Tok);
      if (FCell.Ofs = 0) and FCell.Sym.Typ.IsScalar then
        Exit;
    end
    else
    begin
      Result := VarOf(FCell.Base, S.Tok);
      if not NotNil(Result) then
      begin
        F := NewSym(FCell.Base.Name, FCell.Base.Typ);
        F.NonNil := True;
        B := MkStmt(stBind, S.Tok, VarOf(F, S.Tok), Result);
        Pre := Pre + [B];
        Result := VarOf(F, S.Tok);
      end;
    end;
    F := TSym.Create(skField, FCell.Sym.Name, FCell.Typ);
    F.Ofs := FCell.Ofs;
    if FCell.Kind = ckField then
      Inc(F.Ofs, FCell.Sym.Ofs);
    Root := Result;
    Result := TExpr.Create;
    Result.Kind := ekField;
    Result.Tok := S.Tok;
    Result.Typ := FCell.Typ;
    Result.Sym := F;
    Result.A := Root;
  end;

begin
  Aliases(S);
  if not PlainS(S) or FDeepNil or (FNil.Count > 1) then
    Exit;
  Only := nil;
  for Only in FNil.Keys do
    if FSet.ContainsKey(Only) then
      Exit;
  FTouch.Clear;
  TouchS(S);
  if FTouch.Count > 500 then
    Exit;
  Cells := TList<TTouch>.Create;
  for I := 0 to FTouch.Count - 1 do
  begin
    C := FTouch[I];
    if not C.Write or not C.Static_ or not (C.Typ.C.Kind in NUMERIC) or not (C.Kind in [ckVar, ckField, ckRef]) then
      Continue;
    // Nil denetimi olan döngüde yalnızca o nesnenin alanları: ötekine yazılmışken hata çıkabilir
    if (FNil.Count > 0) and ((C.Kind <> ckField) or not FNil.ContainsKey(C.Base)) then
      Continue;
    if (C.Kind = ckRef) and FSet.ContainsKey(C.Sym) and FBound.ContainsKey(C.Sym) then
      Continue;
    Known := False;
    for D in Cells do
      Known := Known or D.Same(C);
    if Known then
      Continue;
    Ok := False; // en az bir kez okunmalı
    for J := 0 to FTouch.Count - 1 do
    begin
      D := FTouch[J];
      if D.Same(C) then
      begin
        if D.Loop then
        begin
          Ok := False;
          Break;
        end;
        Ok := Ok or D.Read;
        Continue;
      end;
      if (D.Kind = ckWild) or ((D.Kind = ckRef) or (C.Kind = ckRef)) and ((D.Kind <> C.Kind) or (D.Sym <> C.Sym)) or
         (D.Kind = C.Kind) and (D.Sym = C.Sym) and
         not (D.Static_ and (D.Base = C.Base) and
           ((D.Ofs + D.Typ.Size <= C.Ofs) or (C.Ofs + C.Typ.Size <= D.Ofs))) then
      begin
        Ok := False;
        Break;
      end;
    end;
    if Ok then
      Cells.Add(C);
  end;
  if Cells.Count > 0 then
  begin
    Pre := nil;
    Post := nil;
    X := MkStmt(stSeq, S.Tok);
    for I := 0 to Cells.Count - 1 do
    begin
      FCell := Cells[I];
      FTest := nil;
      FTmp := NewSym(FCell.Sym.Name, FCell.Typ);
      P := Place;
      Pre := Pre + [MkStmt(stAssign, S.Tok, VarOf(FTmp, S.Tok), P)];
      Post := Post + [MkStmt(stAssign, S.Tok, CloneE(P), VarOf(FTmp, S.Tok))];
      PutS(S);
    end;
    X.Body := Pre + [S] + Post;
    S := X;
  end;
  Cells.Free;
end;

procedure TOptimizer.HoistAll(var S: TStmt);
var
  I: Integer;
  L: TStmt;
begin
  if S = nil then
    Exit;
  L := S;
  if S.Kind in [stFor, stWhile, stRepeat] then
    Hoist(S);
  for I := 0 to High(L.Body) do
    HoistAll(L.Body[I]);
  for I := 0 to High(L.Handlers) do
    HoistAll(L.Handlers[I].Body);
end;

{ --- hesap sırası --- }

/// Çağrılan bir fonksiyonun değiştirebileceği bir yeri okuyor mu (yalnızca E'nin kendisi)
function ReadsShared(E: TExpr): Boolean;
begin
  case E.Kind of
    ekVar: Result := (E.Sym.Owner = nil) or E.Sym.InMemory or E.Sym.Captured or E.Sym.IsRef;
    ekDeref: Result := True;
    ekField: Result := E.A.Typ.Kind = tyClass;
    ekIndex: Result := E.A.Typ.Kind <> tyArray;
  else
    Result := False;
  end;
end;

/// Kullanıcının fonksiyonunu çağırabilir mi
function Alters(E: TExpr; P: TParser): Boolean;
var
  X: TExpr;
begin
  if E = nil then
    Exit(False);
  case E.Kind of
    ekCallPtr, ekNew, ekRecNew, ekSeq: Exit(True);
    ekCall: if not P.IsRtl(E.Routine) or E.Virt then Exit(True);
    ekVar: Exit(False);
  end;
  for X in E.Args do
    if Alters(X, P) then
      Exit(True);
  Result := Alters(E.A, P) or Alters(E.B, P);
end;

/// E'nin değeri Seq'in başında hesaplanır; yerine konacak değişkeni döndürür
function TOptimizer.First(R: TRoutine; E: TExpr; Seq: TExpr): TExpr;
var
  V: TSym;
  B: TStmt;
  T, Shown: TType;
  X: TExpr;
begin
  T := E.Decl;
  Shown := E.Typ;
  if (E.Typ.Kind = tyFloat) and (E.Typ.Size = 4) then
  begin
    // Hesap Double duyarlığında sürmeli; isteyen yer Single beklediğini türünden bilir
    T := FParser.DoubleType;
    X := TExpr.Create;
    X.Kind := ekConv;
    X.Typ := T;
    X.Tok := E.Tok;
    X.A := E;
    E := X;
  end;
  V := TSym.Create(skVar, '$first', T);
  V.Owner := R;
  V.UnitFile := R.UnitFile;
  V.Clone := True;
  R.Ordered.Add(V);
  B := MkStmt(stBind, E.Tok, VarOf(V, E.Tok), E);
  B.Hold := E.Typ.IsHandle;
  Seq.Body := Seq.Body + [B];
  Result := VarOf(V, E.Tok);
  Result.Typ := Shown;
  Result.Scaled := E.Scaled;
  Result.SignMix := E.SignMix;
end;

/// Çağrı gibi bütün olarak öne alınabilen hesap
function Whole(E: TExpr): Boolean;
begin
  Result := E.IsCall or E.IsLogic and E.Calls;
end;

/// Ağaçta, değiştirebilecek bir çağrıdan önce okunan bir yer var mı (Need)
procedure TOptimizer.Scan(E: TExpr; Root: Boolean; var Seen, Need, Bad: Boolean);
var
  X: TExpr;
begin
  if E = nil then
    Exit;
  if not Root and Whole(E) then
  begin
    Need := Need or Seen and Alters(E, FParser);
    Bad := Bad or not E.Typ.IsScalar;
    Exit;
  end;
  if E.Kind in [ekArrayLit, ekRefOf, ekMethodRef, ekVarRec, ekTemp] then
  begin
    Bad := Bad or E.Calls;
    Exit;
  end;
  if E.Kind <> ekVar then
  begin
    Scan(E.A, False, Seen, Need, Bad);
    Scan(E.B, False, Seen, Need, Bad);
    for X in E.Args do
      Scan(X, False, Seen, Need, Bad);
  end;
  Seen := Seen or ReadsShared(E);
end;

/// Ağaçtaki çağrıları Seq'in başına taşır
function TOptimizer.Pull(R: TRoutine; E: TExpr; Root: Boolean; Seq: TExpr): TExpr;
var
  I: Integer;
begin
  Result := E;
  if (E = nil) or (E.Kind in [ekVar, ekConst]) then
    Exit;
  if not Root and Whole(E) then
    Exit(First(R, E, Seq));
  E.A := Pull(R, E.A, False, Seq);
  E.B := Pull(R, E.B, False, Seq);
  for I := 0 to High(E.Args) do
    E.Args[I] := Pull(R, E.Args[I], False, Seq);
end;

/// Delphi ifadedeki çağrıları soldan sağa önce yapar, yalın değişkenleri en son okur:
/// F, G'yi değiştiriyorsa G + F yeni G'yi kullanır. Çağrının parametreleri ve kısa
/// devreli and/or'un yanları ayrı birer ifadedir.
/// Place: değeri değil yeri gerekiyor; o zaman bütünü bir değere çevrilemez
function TOptimizer.OrderE(R: TRoutine; E: TExpr; Place: Boolean): TExpr;

  /// İçteki ayrı ifadeler
  procedure Inner(X: TExpr; Root: Boolean);

    function Child(Y: TExpr; Spot: Boolean): TExpr;
    begin
      Result := Y;
      if (Y = nil) or (Y.Kind in [ekVar, ekConst]) then
        Exit;
      if not Root or Y.IsCall or Y.IsLogic then
        Result := OrderE(R, Y, Spot)
      else
        Inner(Y, True);
    end;

  var
    I: Integer;
    Spot: Boolean;
    Vis: TArray<TSym>;
  begin
    Vis := nil;
    case X.Kind of
      ekField: Spot := X.A.Typ.Kind <> tyClass;
      ekIndex: Spot := not (X.A.Typ.Kind in [tyString, tyAnsi, tyDynArray, tyPointer]) or X.Unique;
      ekAddr, ekVarRec, ekRefOf, ekMethodRef: Spot := True;
      ekCall, ekCallPtr, ekNew, ekRecNew:
        begin
          Spot := (X.A <> nil) and not (X.A.Typ.Kind in [tyClass, tyIntf, tyRef]);
          Vis := X.Routine.Visible;
        end;
    else
      Spot := False;
    end;
    X.A := Child(X.A, Spot);
    X.B := Child(X.B, False);
    for I := 0 to High(X.Args) do
      X.Args[I] := Child(X.Args[I], (X.Kind <> ekIntr) and (Vis <> nil) and
        ((I > High(Vis)) or Vis[I].IsRef or not Vis[I].Typ.IsScalar) or (X.Kind = ekIntr) and not X.IsCall);
  end;

var
  Seq: TExpr;
  Seen, Need, Bad, Apart: Boolean;
begin
  Result := E;
  if (E = nil) or (E.Kind in [ekVar, ekConst]) then
    Exit;
  Apart := E.IsLogic or (E.Kind = ekArrayLit) or (E.Kind = ekBin) and (E.Typ.Kind = tyString) or
    Place and (E.Kind in [ekField, ekIndex, ekDeref]);
  Inner(E, not Apart);
  if Apart or (E.Routine <> nil) and E.Routine.Async then
    Exit;
  Seen := False;
  Need := False;
  Bad := False;
  Scan(E, True, Seen, Need, Bad);
  if not Need or Bad then
    Exit;
  Seq := TExpr.Create;
  Pull(R, E, True, Seq);
  Seq.Kind := ekSeq;
  Seq.Typ := E.Decl;
  Seq.Tok := E.Tok;
  Seq.A := E;
  Seq.Scaled := E.Scaled;
  Seq.SignMix := E.SignMix;
  Result := Seq;
end;

/// Atamada hedefin yerindeki çağrılar da değerdekilerden sonra, okumalardan önce yapılır
procedure TOptimizer.OrderAssign(R: TRoutine; S: TStmt);
var
  Seen, Need, Bad: Boolean;
  Seq, V: TExpr;
begin
  if not (S.A.Typ.IsScalar or S.A.Typ.IsManaged) or not S.A.Calls or S.B.IsLogic or
     (S.B.Kind = ekBin) and (S.B.Typ.Kind = tyString) or (S.B.Routine <> nil) then
    Exit;
  Seen := False;
  Need := False;
  Bad := False;
  V := S.B;
  if V.Kind = ekSeq then
    V := V.A; // çağrılarını OrderE öne almış
  Scan(V, False, Seen, Need, Bad);
  Scan(S.A, False, Seen, Need, Bad);
  if not Need or Bad then
    Exit;
  Seq := TExpr.Create;
  if S.B.Kind = ekSeq then
    Seq.Body := S.B.Body;
  S.B := V;
  S.B := Pull(R, S.B, False, Seq);
  S.A := Pull(R, S.A, False, Seq);
  // Çağrıların sonuçları hedefte de kullanılır: deyim düzeyinde dururlar
  S.Body := Seq.Body + [MkStmt(stAssign, S.Tok, S.A, S.B)];
  S.Kind := stSeq;
  S.A := nil;
  S.B := nil;
end;

procedure TOptimizer.OrderS(R: TRoutine; S: TStmt);
var
  X: TStmt;
  H: THandler;
  I: Integer;
begin
  if S = nil then
    Exit;
  S.A := OrderE(R, S.A, S.Kind in [stAssign, stExit, stInc, stFor, stModify, stBind]);
  if S.Kind = stModify then
    for I := 0 to High(S.B.Args) do
      S.B.Args[I] := OrderE(R, S.B.Args[I])
  else
    S.B := OrderE(R, S.B);
  S.C := OrderE(R, S.C);
  for X in S.Body do
    OrderS(R, X);
  if S.Kind = stAssign then
    OrderAssign(R, S);
  for H in S.Handlers do
    OrderS(R, H.Body);
end;

procedure TOptimizer.Order(R: TRoutine);
begin
  if R.Ordered <> nil then
    Exit;
  R.Ordered := TList<TSym>.Create;
  if not FParser.IsRtl(R) then
    OrderS(R, R.Body);
end;

procedure TOptimizer.Run(R: TRoutine);
var
  Nested: Boolean;
begin
  R.Opt := R.Body;
  R.Extra := TList<TSym>.Create;
  // Çalışma zamanının kendisi olduğu gibi kalır: orada denetimler de farklıdır
  if (R.Body = nil) or FParser.IsRtl(R) then
    Exit;
  Order(R);
  R.Extra.AddRange(R.Ordered);
  FR := R;
  FStack.Clear;
  FGrown := 0;
  FCold := 0;
  FMap := nil;
  FFrom := nil;
  R.Opt := CloneS(R.Body, False);
  if AsWritten then
    Exit;
  OptS(R.Opt);
  Nested := HasNestedRef;
  SplitRecords(Nested);
  FreeLocals(Nested);
  HoistAll(R.Opt);
end;

end.
