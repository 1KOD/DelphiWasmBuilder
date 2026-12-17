unit WC.Ast;

{ Türler, adlar ve çözümlenmiş program ağacı.
  Derleyici tek iş yapıp kapanan bir program olduğu için ağaç nesneleri ayrıca
  serbest bırakılmaz. }

interface

uses
  System.SysUtils, System.Generics.Collections, WC.Lexer;

type
  TType = class;
  TSym = class;
  TRoutine = class;
  TStmt = class;
  TUnitFile = class;

  TTypeKind = (tyInt, tyFloat, tyBool, tyChar, tyEnum, tyRecord, tyArray, tyPointer,
    tyStr,        // metin sabiti, henüz Char mı string mi belli değil
    tyString, tyAnsi, // tyAnsi: AnsiString, UTF8String... Base: kod sayfası
    tyDynArray, tyOpenArray, tySet, tyCurrency,
    tyArrLit,     // [a, b, c] yazımı, türü hedefe göre belirlenir
    tyNil, tyVoid,
    tyClass, tyClassRef,    // ClassRef: Elem sınıfı (class of)
    tyIntf,
    tyProc, tyMethod, tyRef,// fonksiyon türleri: sade, of object, reference to
    tyFunc,       // parametresiz yazılmış fonksiyon adı, hedefi henüz belli değil
    tyUntyped);   // türsüz var/out/const parametresi

  TScope = class;
  TGeneric = class;

  /// Sınıfın bir interface'i uygulaması: nesnenin Ofs konumunda tablo adresi durur
  TImpl = record
    Intf: TType;
    Ofs: Integer;
  end;

  TType = class
    Kind: TTypeKind;
    Name: string;
    Size, Align: Integer;
    Signed: Boolean;
    Lo, Hi: Int64;          // tyInt, tyEnum, tyBool, tyChar sınırları
    Base: Integer;          // tySet: ilk bitin elemanı (8'in katı)
    Root: TType;            // alt aralıkta asıl tür, değilse kendisi
    Canon: TType;           // "type Double": hesapta kullanılan tür (TDateTime -> Double)
    DateKind: string;       // JavaScript'e tarih olarak giden: date, day (TDate), time (TTime)
    Vari: Byte;             // kayıt olarak davranan Variant (1), OleVariant (2)
    Strict_: Boolean;       // tyEnum: değerleri 0'dan başlayıp sürmüyor, TypeInfo'su yok
    Pub: TList<TSym>;       // sınıfın kendi published özellikleri
    Shown: TList<TSym>;     // kendi public ve published özellik ve alanları (kullanıcının biriminde)
    RttiOn: Boolean;        // {$M+}: varsayılan görünürlük published
    Elem, Index: TType;     // dizi ve işaretçi
    Fields: TList<TSym>;    // kayıt
    // sınıf, interface, kayıt ve helper
    Parent: TType;
    Outer: TType;           // içinde bildirildiği tür
    Members: TScope;
    InstSize: Integer;      // nesnenin bayt sayısı
    Vmt: TList<TRoutine>;   // virtual metotlar; interface'te bütün metotlar
    Impls: TList<TImpl>;    // sınıfın uyguladığı interface'ler (atalarınki dahil)
    HelperFor: TType;
    IsHelper, IsForward: Boolean;
    Guid: string;
    DefProp: TSym;
    TypeScope: TScope;      // generic açılımında T'nin karşılığı
    Gen: TGeneric;
    GenArgs: TArray<TType>;
    Sym: TSym;
    UnitFile: TUnitFile;
    Proto: TRoutine;        // fonksiyon türünün imzası
    ConstArr: Boolean;      // array of const
    Short: Boolean;         // string[N]: array[0..N] of AnsiChar, 0. eleman uzunluk
    Tok: TToken;            // bildirildiği yer
    DeclFile: string;       // adının yazıldığı yer, /// açıklaması için (WC.Docs)
    DeclLine: Integer;
    Bound: Integer;         // Gen.Bodies'in kaçı bağlandı
    constructor Create(AKind: TTypeKind; const AName: string; ASize: Integer;
      ASigned: Boolean = False; ALo: Int64 = 0; AHi: Int64 = 0);
    /// İfadelerde kullanılan tür: TDateTime için Double
    function C: TType;
    function IsOrdinal: Boolean;
    function IsScalar: Boolean;
    function Is64: Boolean;
    /// Yaşam süresi sayaçla izlenen değer (kendisi veya içindekiler)
    function IsManaged: Boolean;
    function HasIntf: Boolean;
    /// string veya dinamik dizi: değeri bellekteki bloğun adresidir
    function IsHandle: Boolean;
    /// string veya AnsiString türleri: ilk harfi 1. sıradadır
    function IsStr: Boolean;
    function IsProc: Boolean;
    /// Değeri bir adres: sınıf, class of, interface
    function IsObj: Boolean;
    function IsUInt64: Boolean;
    function IsCardinal: Boolean;
    function Title: string;
    function Inherits(T: TType): Boolean;
  end;

  TConst = record
    I: Int64;               // tam sayı, sıralı değer (UInt64 bitleri de burada)
    F: Extended;
    S: string;
    IsText: Boolean;        // işaretçi sabiti S metnini gösterir
    CP: Integer;            // S, AnsiString'in baytlarıysa kod sayfası; değilse 0
    Cur: Boolean;           // 1.5 gibi en çok 4 haneli ondalık sabit: Variant'ta Currency olur
    Typed: Boolean;         // Int64(5) gibi türü açıkça yazılmış tam sayı
  end;

  /// Başlangıç değerinde metnin adresinin yazılacağı yer
  TFixup = record
    Ofs: Integer;
    CP: Integer;
    S: string;
    R: TRoutine;            // fonksiyonun tablo numarası
    T: TType;               // sınıfın adresi
  end;

  TOp = (opAdd, opSub, opMul, opDivF, opDivI, opMod, opAnd, opOr, opXor, opShl, opShr,
    opEQ, opNE, opLT, opLE, opGT, opGE);

  TIntrinsic = (inAbs, inSqr, inSqrt, inTrunc, inRound, inInt, inFrac, inOdd,
    inLength, inHeapBase, inMemSize, inMemGrow, inRunError);

  TExprKind = (ekConst, ekVar, ekField, ekIndex, ekDeref, ekAddr, ekBin, ekNeg, ekNot,
    ekConv, ekCall, ekIntr, ekZero, ekTypeInfo, ekArrayLit, ekIn,
    ekProp,       // yalnızca atamanın solunda, çözümleme sırasında
    ekClassRef,   // Sym.Typ sınıfının adresi
    ekVmtOf,      // A nesnesinin sınıfı
    ekNew,        // sınıf oluşturma: A sınıf, Routine kurucu sarmalayıcısı
    ekRecNew,     // kayıt kurucusu
    ekCallPtr,    // A fonksiyon değeri, Routine imzası
    ekFuncRef,    // Routine'in tablo numarası
    ekMethodRef,  // of object değeri: A nesne, Routine metot
    ekFuncName,   // adı yazılmış, çağrılmamış fonksiyon: Sym, A nesne
    ekRefOf,      // reference to değeri: Routine (anonim veya sade), A nesne
    ekIntfOf,     // A nesnesinin Val.I uzaklığındaki interface'i
    ekVarRec,     // array of const elemanı
    ekSetOp,      // büyük kümelerde Op: +, *, -
    ekSetLit,     // büyük küme: A sabit bölümü, Args eklenecek (alt, üst) çiftleri
    ekTemp,       // A'nın geçici kopyası; adresi alınabilir
    ekSeq);       // önce Body'deki deyimler, sonra A'nın değeri (gömülmüş çağrı, bkz. WC.Opt)

  TExpr = class
  private
    FTyp, FDecl: TType;
    procedure SetTyp(T: TType);
  public
    Kind: TExprKind;
    /// Her zaman hesaptaki tür: TDateTime değişkeninde Double
    property Typ: TType read FTyp write SetTyp;
    /// Yazıldığı gibi: TDateTime
    property Decl: TType read FDecl;
    function Copy: TExpr;
    /// Delphi'nin çağrı saydığı hesap: Sqr, Length ve metin birleştirme de öyledir
    function IsCall: Boolean;
    /// Kısa devre yapan and, or
    function IsLogic: Boolean;
    /// İçinde çağrı var mı
    function Calls: Boolean;
  public
    Tok: TToken;
    A, B: TExpr;
    Args: TArray<TExpr>;    // ekArrayLit, ekIn: (alt, üst veya nil) çiftleri
    Val: TConst;
    Sym: TSym;              // ekVar, ekField
    Routine: TRoutine;      // ekCall
    Virt: Boolean;          // ekCall: hedef nesnenin sınıfından okunur; A nesne
    NoArgs: Boolean;        // ekCall: parantezsiz yazıldı
    IsSelf: Boolean;        // nil olamaz
    Op: TOp;
    Intr: TIntrinsic;
    Mixed: Boolean;         // UInt64 ile işaretli sayının karşılaştırması
    SignMix: Boolean;       // UInt64 sonucu, ama işaretli sayıyla hesaplanmış
    Unique: Boolean;        // string harfine yazılıyor: metin önce ayrıştırılır
    Scaled: ShortInt;       // ondalık değer 10000'in bu kuvvetiyle çarpılı (bkz. MkCur)
    ToSingle: Boolean;      // {$EXCESSPRECISION OFF}: sonuç Single'a yuvarlanır
    Body: TArray<TStmt>;    // ekSeq
    Calm: Boolean;          // ekSeq: Body çağrı yapmaz, dışarıdaki değişkeni değiştirmez
    Own: Boolean;           // ekSeq: string veya dizi sonucu sayaçta payıyla verilir
  end;

  TSymKind = (skType, skConst, skVar, skField, skRoutine, skBuiltin, skUnsupported,
    skProperty, skGeneric);
  TParamMode = (pmValue, pmConst, pmVar, pmOut);

  TSym = class
    Kind: TSymKind;
    Name: string;
    Typ: TType;
    Val: TConst;            // skConst
    Msg: string;            // skUnsupported: neden kullanılamadığı
    Routines: TList<TRoutine>;
    Owner: TRoutine;        // yerel değişkende ait olduğu fonksiyon
    UnitFile: TUnitFile;
    IsParam: Boolean;
    Mode: TParamMode;
    Default: TExpr;
    Hidden: Boolean;        // derleyicinin eklediği parametre
    HighSym: TSym;          // açık dizi parametresinin üst sınırı
    Cls: TType;             // üyesi olduğu tür
    Getter, Setter: TSym;   // skProperty
    PropIndex: TExpr;
    Indexed: Boolean;       // Params'lı özellik: Items[I]
    GetPath, SetPath: TArray<TSym>;  // read FNokta.X
    DefVal: Integer;        // published özellikte default; yoksa Low(Integer)
    Stored: TSym;           // stored FAlan veya Metot
    NotStored: Boolean;     // stored False
    StoredPath: TArray<TSym>;
    Gens: TList<TGeneric>;  // skGeneric
    Captured: Boolean;      // anonim fonksiyon da kullanıyor
    ConstRef: Boolean;      // const [ref]
    AnyConst: Boolean;      // array of const
    ReadOnly: Boolean;
    InMemory: Boolean;      // adresi alınıyor, yerel wasm değişkeni olamaz
    Shared: Boolean;        // içteki bir fonksiyon da kullanıyor
    Clone: Boolean;         // gömmenin açtığı yerel (bkz. WC.Opt)
    NonNil: Boolean;        // nil olmadığı denetlenmiş Self kopyası
    Split: Boolean;         // alanları ayrı değişken oldu, kendisine yer ayrılmaz
    InitData: TBytes;       // başlangıç değeri olan global
    Init_: Boolean;         // kütüphane başlangıç koduna bakıldı
    Fixups: TArray<TFixup>;
    Ofs: Integer;           // kayıt alanı veya yığın konumu
    Local: Integer;         // wasm yerel değişken numarası
    Addr: Integer;          // global adres, atanmadıysa -1
    DeclFile: string;       // alan, özellik ve enum değerinin yeri, /// açıklaması için
    DeclLine: Integer;
    constructor Create(AKind: TSymKind; const AName: string; AType: TType = nil);
    /// Değişkenin kendisi değil adresi mi tutuluyor
    function IsRef: Boolean;
  end;

  TScope = class(TDictionary<string, TSym>)
    Parent: TScope;
    OfType: TType;          // metot gövdesi, with: üyeleri aranacak tür
    Base: TExpr;            // with nesnesi
    SelfSym: TSym;          // metodun Self parametresi
    constructor Create(AParent: TScope);
  end;

  /// Generic tür veya metot: kaynağı saklanır, her tür için yeniden çözümlenir
  /// Generic türün implementation'daki bir metodu
  TGenBody = record
    Key: string;            // f/p + metot adı
    Pos: Integer;           // başlığının yeri
    Toks: TTokens;
    Over: Boolean;          // lib\Birim.wasm.pas'tan
    constructor Create(const AKey: string; APos: Integer; AToks: TTokens; AOver: Boolean);
  end;

  TGeneric = class
    Name: string;
    Names: TArray<string>;
    Tok: TToken;
    Toks: TTokens;
    Pos: Integer;
    UnitFile: TUnitFile;
    Cls: TType;             // generic metot veya iç tür
    TypeScope: TScope;
    Types: TDictionary<string, TType>;
    Routines: TDictionary<string, TRoutine>;
    Bodies: TList<TGenBody>;
    IsFunc, IsClass, IsMethod: Boolean;
    constructor Create;
  end;

  TRoutineKind = (rkProc, rkCtor, rkDtor);

  TLabel = class;

  TRoutine = class
    Labels: TDictionary<string, TLabel>; // yoksa nil
    Name: string;
    Tok: TToken;
    UnitFile: TUnitFile;
    Params: TList<TSym>;
    ResultType: TType;
    ResultSym: TSym;
    Parent: TRoutine;       // iç içe fonksiyonda dıştaki
    Level: Integer;
    HasNested: Boolean;
    Locals: TList<TSym>;
    Scope: TScope;
    Src: TTokens;           // gövdenin bulunduğu sözcük listesi
    BodyPos: Integer;       // -1: gövde görülmedi
    Parsed, Overridden, Exported: Boolean;
    Body: TStmt;
    Opt: TStmt;             // Body'nin hızlandırılmış kopyası (bkz. WC.Opt)
    Extra: TList<TSym>;     // ve ona eklenen yereller
    Ordered: TList<TSym>;   // hesap sırası için açılanlar (TOptimizer.Order); nil: bakılmadı
    ExtModule, ExtName: string;
    KeepObjects: Boolean;   // [JSExport(Wasm.Objects.Keep)]
    JsImport: Boolean;      // [JSImport]: varsa gövdesi yalnızca masaüstü içindir
    // JavaScript'i bekleyen fonksiyon (bkz. WC.Async)
    Async: Boolean;
    Starter: TRoutine;      // çağrılan yanı: bloğu ayırır, gövdeyi başlatır, bloğu döndürür
    StartOf: TRoutine;      // Starter'da: gövdesi
    FrameSize, SaveOfs: Integer; // bloğun boyu, yerellerin saklandığı yer
    Index: Integer;         // wasm fonksiyon numarası
    Origin: TToken;         // kullanıcının kodunda buna yol açan satır
    // metot
    Kind: TRoutineKind;
    Cls: TType;
    SelfSym: TSym;
    ClassMeth, Static, Abstract_, Overload: Boolean;
    Slot: Integer;          // Vmt içindeki yeri, virtual değilse -1
    Root: TRoutine;         // bu yeri açan metot
    TypeScope: TScope;
    GenArgs: TArray<TType>;
    NewOf: TRoutine;        // bu kurucu için nesne oluşturan sarmalayıcı
    ThunkOf: TRoutine;      // reference to için sade fonksiyon sarmalayıcısı
    Wrapper: TRoutine;
    Anon: Boolean;
    HeapFrame: Boolean;     // içinde anonim fonksiyon var: paylaşılan yereller yığın dışında
    HeapOfs: Integer;       // o bloğun adresinin çerçevedeki yeri
    Raises, Walked: Boolean;
    UsesSelf, SelfTested: Boolean; // Self'in alanına bakıyor / Self'i değer olarak kullanıyor
    constructor Create(const AName: string; AUnit: TUnitFile);
    function IsExternal: Boolean;
    /// Kullanıcının yazdığı parametreler
    function Visible: TArray<TSym>;
  end;

  TStmtKind = (stBlock, stAssign, stCall, stIf, stWhile, stRepeat, stFor, stCase,
    stBreak, stContinue, stExit, stInc, stTryFinally, stTrap,
    stModify,     // A := B(A'nın eski değeri, ...)
    stMove, stFill,
    stTryExcept,  // Body: [gövde, else]; Handlers
    stRaise,
    stLabel, stGoto,
    // WC.Opt'un ekledikleri
    stSeq,        // gömülmüş çağrının deyimleri; stBind'ın tuttukları sonunda bırakılır
    stBind,       // A parametresi := B; sayaçta pay almaz
    stScope,      // Body: gömülmüş gövde
    stLeave);     // Lab'ın gösterdiği stScope'tan çık

  TCaseRange = record
    Lo, Hi: Int64;
    Branch: Integer;
  end;

  THandler = record
    Typ: TType;
    Sym: TSym;
    Body: TStmt;
  end;

  /// goto etiketi. Etiketli blok, durum numarasına göre dallanan bir döngüye çevrilir
  TLabel = class
    Name: string;
    Placed: Boolean;
    Loop, State, Index: Integer; // yalnızca blok üretilirken (Loop = 0: dışarıda)
  end;

  TStmt = class
    Lab: TLabel;            // stLabel, stGoto
    EndLine, EndCol: Integer; // begin..end: end'in yeri
    Kind: TStmtKind;
    Tok: TToken;
    A, B, C: TExpr;
    Body: TArray<TStmt>;    // stIf: [then, else]; stCase: dallar, sonuncusu else
    Ranges: TArray<TCaseRange>;
    Handlers: TArray<THandler>;
    Down: Boolean;          // downto, Dec
    Check: Boolean;         // stBind: nil ise hata
    Hold: Boolean;          // stBind: sonraki hesap değeri bırakabilir, deyim boyunca tutulur
  end;

  TUnitState = (usNew, usInterface, usReady, usImplementation, usDone);

  TUnitFile = class
    Name, FileName: string;
    IsLib: Boolean;         // Delphi kurulumundan veya bizim lib klasöründen
    State: TUnitState;
    Tokens: TTokens;
    ImplPos: Integer;
    Intf, Impl: TScope;
    UsesIntf, UsesImpl: TList<TUnitFile>;
    Routines: TList<TRoutine>;
    Helpers: TList<TType>;
    Own: Boolean;           // bizim lib klasöründen
    Init: TRoutine;
    ClassInits: TList<TRoutine>;
    Classes: TList<TType>;  // kullanıcının biriminde bildirilen sınıflar
    Order: Integer;         // başlatma sırası: kullandıkları birimlerden sonra
    constructor Create(const AName, AFile: string; ALib: Boolean);
  end;

implementation

function TExpr.IsCall: Boolean;
begin
  Result := (Kind in [ekCall, ekCallPtr, ekNew, ekRecNew, ekSeq]) or
    (Kind = ekIntr) and (Intr in [inAbs .. inLength]) or
    (Kind = ekBin) and ((Typ.Kind = tyString) or (A.Typ.Kind in [tyString, tyAnsi]));
end;

function TExpr.IsLogic: Boolean;
begin
  Result := (Kind = ekBin) and (A.Typ.Kind = tyBool) and (Op in [opAnd, opOr]);
end;

function TExpr.Calls: Boolean;
var
  X: TExpr;
begin
  if Self = nil then
    Exit(False);
  if IsCall then
    Exit(True);
  for X in Args do
    if X.Calls then
      Exit(True);
  Result := (Kind <> ekVar) and (A.Calls or B.Calls);
end;

function TExpr.Copy: TExpr;
begin
  Result := TExpr.Create;
  Result.Kind := Kind;
  Result.FTyp := FTyp;
  Result.FDecl := FDecl;
  Result.Tok := Tok;
  Result.A := A;
  Result.B := B;
  Result.Args := Args;
  Result.Val := Val;
  Result.Sym := Sym;
  Result.Routine := Routine;
  Result.Virt := Virt;
  Result.NoArgs := NoArgs;
  Result.IsSelf := IsSelf;
  Result.Op := Op;
  Result.Intr := Intr;
  Result.Mixed := Mixed;
  Result.SignMix := SignMix;
  Result.Unique := Unique;
  Result.Scaled := Scaled;
  Result.ToSingle := ToSingle;
end;

procedure TExpr.SetTyp(T: TType);
begin
  FDecl := T;
  FTyp := T.C;
end;

function TType.C: TType;
begin
  Result := Self;
  if (Self <> nil) and (Canon <> nil) then
    Result := Canon;
end;

constructor TType.Create(AKind: TTypeKind; const AName: string; ASize: Integer;
  ASigned: Boolean; ALo, AHi: Int64);
begin
  inherited Create;
  Kind := AKind;
  Name := AName;
  Size := ASize;
  Align := ASize;
  if Align = 0 then
    Align := 1;
  Signed := ASigned;
  Lo := ALo;
  Hi := AHi;
  Root := Self;
end;

function TType.IsOrdinal: Boolean;
begin
  Result := Kind in [tyInt, tyBool, tyChar, tyEnum];
end;

function TType.IsScalar: Boolean;
begin
  Result := not ((Kind in [tyRecord, tyArray, tyOpenArray, tyMethod, tyUntyped]) or
    (Kind = tySet) and (Size > 4));
end;

function TType.IsProc: Boolean;
begin
  Result := Kind in [tyProc, tyMethod, tyRef];
end;

function TType.IsObj: Boolean;
begin
  Result := Kind in [tyClass, tyClassRef, tyIntf];
end;

function TType.IsHandle: Boolean;
begin
  Result := Kind in [tyString, tyAnsi, tyDynArray, tyIntf, tyRef];
end;

function TType.IsStr: Boolean;
begin
  Result := Kind in [tyString, tyAnsi];
end;

/// İçinde interface var mı: bırakılma anı programın davranışını değiştirir
function TType.HasIntf: Boolean;
var
  F: TSym;
begin
  Result := (Kind in [tyIntf, tyRef]) or (Vari <> 0);
  if Kind = tyArray then
    Exit(Elem.HasIntf);
  if (Kind = tyRecord) and (Fields <> nil) then
    for F in Fields do
      if F.Typ.HasIntf then
        Exit(True);
end;

function TType.IsManaged: Boolean;
var
  F: TSym;
begin
  Result := IsHandle or (Vari <> 0);
  case Kind of
    tyArray: Result := Elem.IsManaged;
    tyRecord:
      for F in Fields do
        if F.Typ.IsManaged then
          Exit(True);
  end;
end;

function TType.Is64: Boolean;
begin
  Result := (Kind in [tyInt, tyCurrency]) and (Size = 8);
end;

function TType.IsUInt64: Boolean;
begin
  Result := Is64 and not Signed;
end;

function TType.IsCardinal: Boolean;
begin
  Result := (Kind = tyInt) and (Size = 4) and not Signed;
end;

function TType.Inherits(T: TType): Boolean;
var
  X: TType;
begin
  X := Self;
  while (X <> nil) and (X <> T) do
    X := X.Parent;
  Result := X <> nil;
end;

constructor TGenBody.Create(const AKey: string; APos: Integer; AToks: TTokens; AOver: Boolean);
begin
  Key := AKey;
  Pos := APos;
  Toks := AToks;
  Over := AOver;
end;

constructor TGeneric.Create;
begin
  inherited Create;
  Types := TDictionary<string, TType>.Create;
  Routines := TDictionary<string, TRoutine>.Create;
  Bodies := TList<TGenBody>.Create;
end;

function TType.Title: string;
begin
  Result := Name;
  if Result = '' then
    case Kind of
      tyArray: Result := 'array';
      tyRecord: Result := 'record';
      tyPointer: Result := 'pointer';
      tyEnum: Result := 'ordinal type';
      tySet: Result := 'set';
      tyDynArray: Result := 'TArray<' + Elem.Title + '>';
      tyOpenArray: Result := 'array of ' + Elem.Title;
      tyClassRef: Result := 'class of ' + Elem.Title;
      tyProc, tyMethod, tyRef: Result := 'function type';
    else
      Result := 'subrange';
    end;
end;

constructor TSym.Create(AKind: TSymKind; const AName: string; AType: TType);
begin
  inherited Create;
  Kind := AKind;
  Name := AName;
  Typ := AType;
  Addr := -1;
  Local := -1;
end;

function TSym.IsRef: Boolean;
begin
  Result := IsParam and
    ((Mode in [pmVar, pmOut]) or (Typ.Kind in [tyOpenArray, tyUntyped]) or
     ((Mode = pmConst) and not Typ.IsScalar));
end;

constructor TScope.Create(AParent: TScope);
begin
  inherited Create;
  Parent := AParent;
end;

constructor TRoutine.Create(const AName: string; AUnit: TUnitFile);
begin
  inherited Create;
  Name := AName;
  UnitFile := AUnit;
  Params := TList<TSym>.Create;
  Locals := TList<TSym>.Create;
  BodyPos := -1;
  Index := -1;
  Slot := -1;
  Raises := True;
end;

function TRoutine.IsExternal: Boolean;
begin
  Result := ExtModule <> '';
end;

function TRoutine.Visible: TArray<TSym>;
var
  P: TSym;
begin
  Result := [];
  for P in Params do
    if not P.Hidden then
      Result := Result + [P];
end;

constructor TUnitFile.Create(const AName, AFile: string; ALib: Boolean);
begin
  inherited Create;
  Name := AName;
  FileName := AFile;
  IsLib := ALib;
  Intf := TScope.Create(nil);
  Impl := TScope.Create(nil);
  UsesIntf := TList<TUnitFile>.Create;
  UsesImpl := TList<TUnitFile>.Create;
  Routines := TList<TRoutine>.Create;
  Helpers := TList<TType>.Create;
  ClassInits := TList<TRoutine>.Create;
  Classes := TList<TType>.Create;
end;

end.
