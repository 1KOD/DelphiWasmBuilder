unit WC.Parser;

{ Birimleri yükler, bildirimleri ve gövdeleri çözümler, tür denetimini yapar.

  Kullanıcının birimlerinde her hata bildirilir. Delphi'nin kendi kütüphane
  kaynaklarında ise çözümlenemeyen bildirim "kullanılamaz" diye işaretlenir ve
  yalnızca gerçekten kullanılırsa hata olur. Kütüphane gövdeleri de ancak
  kullanılınca çözümlenir. }

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections, WC.Lexer, WC.Ast;

type
  TBits = set of Byte;

  TExportItem = record
    Name: string;
    Routine: TRoutine;
    function Title: string;
  end;

  TCompilerOptions = record
    LibImports: TArray<string>;  // 'Birim.Fonksiyon'
    Defines: TArray<string>;
    SearchPath: TArray<string>;  // kullanıcının klasörleri
    LibDir: string;              // derleyicinin kendi birimleri
    DelphiSource: TArray<string>;
  end;

  /// Çalıştırılacak kütüphane başlangıç kodu, sırasıyla
  TLibInit = record
    Unit_: TUnitFile;
    Pos: Integer;
    Routine: TRoutine;
  end;

  /// JavaScript'e kopya olarak giden sınıf, interface veya özellikli kayıt (bkz. WebClass)
  TWebClass = record
    Rec: TType;                     // özellikleri taşıyan kayıt
    Props: TArray<TSym>;            // Rec'in alanlarıyla aynı sırada
    IsList: Boolean;                // TList<T>, TStrings: JavaScript'te dizi
    IsStream: Boolean;              // TStream: JavaScript'te Uint8Array, Rec yok
    Getter, Setter, Maker: TRoutine;
    Why: string;                    // Maker yoksa nedeni
  end;

  /// Fonksiyonun önündeki [JSExport] veya [JSImport]; yoksa Kind jsNone
  TJsAttr = record
    Kind: (jsNone, jsExport, jsImport);
    Name: string;
    Keep: Boolean; // Wasm.Objects.Keep
    Async: Boolean; // Wasm.Method.Async
    Tok: TToken;
  end;

  TState = record
    Unit_: TUnitFile;
    Toks: TTokens;
    Pos: Integer;
    Scope: TScope;
    Cur: TRoutine;
    Pre: TType;
    Pending: TList<TPair<TType, TToken>>;
    Loops, Except_: Integer;
    NoCall: Boolean;
  end;

  TParser = class
  private
    FOpt: TCompilerOptions;
    FMainFile: string;
    FUnits: TObjectDictionary<string, TUnitFile>;
    FLog: TProc<string>;
    FErrorCount: Integer;
    FPrivate: Boolean;           // private veya protected bölümündeyiz
    FWebSeen: TList<TType>;      // CanWeb
    FPublished: Boolean;         // sınıfın published bölümündeyiz
    FSystem: TUnitFile;
    FBuiltins: TScope;
    FUserUnits: TList<TUnitFile>;
    FExports: TList<TExportItem>;
    FJs: TJsAttr;                // okundu, fonksiyonu henüz gelmedi
    FHasAsync: Boolean;          // Wasm.Method.Async kullanılmış
    // o anki durum
    FUnit: TUnitFile;
    FToks: TTokens;
    FPos: Integer;
    FScope: TScope;
    FCur: TRoutine;
    FPending: TList<TPair<TType, TToken>>;
    FPre: TType;            // Instantiate'in önceden oluşturduğu tür
    FLoops, FExcept: Integer;
    FNoCall: Boolean;       // "@" sonrası: fonksiyon adı çağrı değildir
    FGenEnd: Integer;       // GenericAhead'in bulduğu son
    FFound: TScope;         // Lookup'ın üyeyi bulduğu kapsam
    FRefTypes: TDictionary<TType, TType>;
    FDead: Integer;         // hiç çalışmayacak dalın içinde (sabit koşul)
    FOverride: Boolean;     // lib\Birim.wasm.pas okunuyor
    FLibInits: TList<TLibInit>;
    FShorts: TDictionary<Integer, TType>;
    tAnsi, tRaw, tShort, tVariant, tOle, tWide, tTBytes: TType;
    FOrder: Integer;
    FDelphiSystem: Boolean; // Delphi'nin System.pas'ına bakıldı

    tInteger, tSoft, tCardinal, tInt64, tUInt64, tByte, tWord, tShortInt, tSmallInt,
    tComp, tSingle, tDouble, tExtended, tBool, tChar, tAnsiChar, tStrLit, tNilType, tPtr,
    tString, tArrLit, tCurrency, tFuncName: TType;
    FDynTypes, FOpenTypes: TDictionary<TType, TType>;
    FSetTypes: TDictionary<TType, TType>;
    FFixups: TArray<TFixup>;

    function Tok: TToken; inline;
    function PeekKey(N: Integer = 1): string;
    function IsSym(const K: string): Boolean;
    function IsKw(const K: string): Boolean;
    function IsWord(const K: string): Boolean;
    procedure Next; inline;
    function AcceptSym(const K: string): Boolean;
    function AcceptKw(const K: string): Boolean;
    procedure ExpectSym(const K: string);
    procedure ExpectKw(const K: string);
    function ExpectIdent: TToken;
    function SysType(const Name: string): TType;
    procedure Err(const T: TToken; const Msg: string); overload;
    procedure Err(const T: TToken; const Fmt: string; const Args: array of const); overload;
    procedure NotYet(const T: TToken; const What: string; Stage: Integer);
    procedure Report(E: ECompile);

    procedure InitBuiltins;
    function NewInt(const Name: string; Size: Integer; Signed: Boolean): TType;

    function Lookup(const Key: string): TSym;
    function InUnit(U: TUnitFile; const Key: string): TSym;
    function FindVisibleUnit(const Key: string): TUnitFile;
    function ParseSymRef: TSym;
    procedure Declare(S: TSym; const T: TToken);
    procedure DeclareUnsupported(const T: TToken; const Msg: string);
    function TargetScope: TScope;

    function LocateUnit(const Name, InPath: string; From: TUnitFile; out Lib: Boolean;
      out FileName: string): Boolean;
    function LoadUnit(const NameTok: TToken; const Name, InPath: string; From: TUnitFile): TUnitFile;
    procedure ParseUses(List: TList<TUnitFile>);
    procedure ParseImplementation(U: TUnitFile);
    procedure AddLibInit(U: TUnitFile; Pos: Integer; R: TRoutine);
    procedure LibClassInit(S: TSym);
    procedure AddInitStmt(U: TUnitFile; First, Last: Integer; const At: TToken);
    procedure FileWarning(R: TRoutine; const At: TToken);
    procedure LibInit(S: TSym; const At: TToken);
    procedure LoadOverrides(U: TUnitFile);
    function LoadDelphiSystem(const Key: string): Boolean;

    procedure SkipDecl;
    procedure SkipMember;
    function IsVisibility: Boolean;
    procedure SkipBody;
    function EmptyBegin: Boolean;
    function TrySkipBody: Boolean;
    function OrphanBody: Boolean;
    procedure SkipHints;
    function Guard(const Names: TArray<TToken>; const Proc: TProc): Boolean;
    procedure ParseSections(Impl: Boolean);
    procedure ParseConstSection;
    procedure ParseTypeSection;
    procedure ParseVarSection;
    procedure ParseExports;
    procedure AddExport(R: TRoutine; const Name: string; const T: TToken);
    procedure Show(T: TType; S: TSym);
    function ListElem(T: TType): TType;
    function IsStream(T: TType): Boolean;
    function CanCreate(T: TType; out Why: string): Boolean;
    procedure ParseAttributes;
    function TakeJs: TJsAttr;
    procedure NoJs;
    procedure ApplyJs(const Js: TJsAttr; R: TRoutine);
    function IsJsAttr(const Toks: TTokens; I: Integer; OnlyExport: Boolean): Boolean;
    function LoadExportUnits(U: TUnitFile): Boolean;
    procedure ParseInit(T: TType; var Buf: TBytes; Ofs: Integer);
    procedure WriteConst(T: TType; E: TExpr; var Buf: TBytes; Ofs: Integer);

    function ParseType(const Name: string): TType;
    function ParseRecord(const Name: string; Packed_: Boolean): TType;
    function ParseArray(const Name: string): TType;
    function DynOf(Elem: TType): TType;
    function OpenOf(Elem: TType): TType;
    function ParseTArray: TType;
    function SetConst(const Bits: TBits; T: TType; const At: TToken): TExpr;
    function SameSet(A, B: TType): Boolean;
    function ParseSet(const Name: string): TType;
    function MakeSubrange(Base: TType; Lo, Hi: Int64; const Name: string): TType;
    procedure ResolvePending;

    function ParseHeading(IsFunc: Boolean): TRoutine;
    procedure ParseRoutine(Impl: Boolean);
    procedure ParseDirectives(R: TRoutine; out IsForward: Boolean);
    function SameParams(A, B: TRoutine): Boolean;
    procedure ParseNested;
    procedure BodyAt(R: TRoutine);

    function NewExpr(K: TExprKind; T: TType; const At: TToken): TExpr;
    function IntConst(V: Int64; const At: TToken; Big: Boolean = False): TExpr;
    function OrdConst(V: Int64; T: TType; const At: TToken): TExpr;
    function StrConst(const V: string; const At: TToken): TExpr;
    function FloatConst(const V: Extended; const At: TToken): TExpr;
    function BoolConst(V: Boolean; const At: TToken): TExpr;
    function VarExpr(S: TSym; const At: TToken): TExpr;
    function Conv(E: TExpr; T: TType): TExpr;
    function Coerce(E: TExpr; T: TType): TExpr;
    function IsCharBuf(E: TExpr; T: TType): Boolean;
    function Cast(E: TExpr; T: TType; const At: TToken): TExpr;
    function CastTo(E: TExpr; T: TType; const At: TToken): TExpr;
    function Distinct(T: TType; const Name: string): TType;
    function ToAnsi(C: Char): Byte;
    function CoerceLit(E: TExpr; T: TType): TExpr;
    function Unscale(E: TExpr): TExpr;
    function ToCurrency(E: TExpr): TExpr;
    function CurRaw(E: TExpr): TExpr;
    function CurOf(Raw: TExpr): TExpr;
    function MkCur(Op: TOp; A, B: TExpr; const At: TToken): TExpr;
    function Score(E: TExpr; P: TSym): Integer;
    function FitOpenArray(A: TExpr; P: TSym): TExpr;
    function RtlCall(const Name: string; const Args: TArray<TExpr>; T: TType; const At: TToken): TExpr;
    function TypeInfoExpr(T: TType; const At: TToken): TExpr;
    function Intrin(I: TIntrinsic; T: TType; A: TExpr; const At: TToken): TExpr;
    function LengthExpr(E: TExpr; const At: TToken): TExpr;
    function IsText(E: TExpr): Boolean;
    function StrStmt(E, W, D, S: TExpr; const At: TToken): TStmt;
    function TextOf(E: TExpr): string;
    function TextLeaf(E: TExpr): TExpr;
    function MkText(Op: TOp; A, B: TExpr; const At: TToken): TExpr;
    function MkSet(Op: TOp; A, B: TExpr; const At: TToken): TExpr;
    function MkIn(A, B: TExpr; const At: TToken): TExpr;
    function MkBin(Op: TOp; A, B: TExpr; const At: TToken): TExpr;
    function MkNeg(E: TExpr; const At: TToken): TExpr;
    function MkNot(E: TExpr; const At: TToken): TExpr;
    function CommonInt(A, B: TExpr): TType;
    function FoldInt(Op: TOp; A, B: TExpr; T: TType; const At: TToken): TExpr;
    function IsLValue(E: TExpr): Boolean;
    procedure CheckWritable(E: TExpr);
    procedure TakeAddress(E: TExpr);

    function ParseExpr: TExpr;
    function ParseRelation: TExpr;
    function PointerTo(T: TType): TType;
    function ParseSimple: TExpr;
    function ParseTerm: TExpr;
    function ParseFactor: TExpr;
    function ParsePrimary: TExpr;
    function TypeValue(T: TType; const N: TToken): TExpr;
    function ParseSuffix(E: TExpr): TExpr;
    function ParseArgs: TArray<TExpr>;
    function ParseCall(S: TSym; const At: TToken): TExpr;
    function GetIIntf: TType;
    function CompareValues(A, B: TExpr; Equal: Boolean; const At: TToken): TExpr;
    function ParseBuiltin(S: TSym; const At: TToken): TExpr;
    function NaturalSet(E: TExpr): TExpr;
    function SetOf(E: TType; const Name: string; const T: TToken): TType;
    function ConstExpr: TExpr;
    function ParseCond: TExpr;
    function VarCall(const Name: string; const Args: TArray<TExpr>; T: TType; const At: TToken): TExpr;
    function VarConv(E: TExpr; T: TType): TExpr;
    function NumOf(E: TExpr; T: TType): TExpr;
    function InRange(E: TExpr; Lo, Hi: Int64; const At: TToken): TExpr;
    function IndexIn(E, A: TExpr; const At: TToken): TExpr;
    function OrdinalOf(E: TExpr): Int64;

    function Branch(Live: Boolean): TStmt;
    function ParseStmt: TStmt;
    function LabelHere: TStmt;
    function ParseBlock(const Ends: array of string): TStmt;
    function ParseFor: TStmt;
    function ParseCase: TStmt;
    function ParseInlineVar: TStmt;
    function ParseWith: TStmt;
    function ParseForIn(const At: TToken; V: TExpr; ElemVar: TToken; ElemType: TType): TStmt;
    function ParseBuiltinStmt(const Name: string; const At: TToken): TStmt;
    function ParseStr(const At: TToken): TStmt;
    function ParseVal(const At: TToken): TStmt;
    function HiddenVar(const Name: string; T: TType): TSym;
    function NewStmt(K: TStmtKind; const At: TToken): TStmt;
    function ResultTarget: TSym;

    // sınıf, interface, kayıt üyeleri
    function FindMember(T: TType; const Key: string): TSym;
    function HelperOf(T: TType): TType;
    function MemberSym(T: TType; const Key: string): TSym;
    function ClassScope(T: TType; SelfSym: TSym): TScope;
    function PreDeclare(const Name: string; K: TTypeKind; Size: Integer): TType;
    function ParseClass(const Name: string): TType;
    function ParseIntf(const Name: string): TType;
    function ParseProcType(const Name: string): TType;
    procedure ParseMembers(T: TType; Packed_: Boolean);
    procedure ParseFields(T: TType; Packed_: Boolean; var Ofs: Integer);
    procedure ParseMethodDecl(T: TType);
    procedure ParseProperty(T: TType);
    procedure AddSelf(R: TRoutine; T: TType);
    procedure AddMethod(T: TType; R: TRoutine);
    function RefTo(T: TType): TType;
    function ParseMethodBody(Start: Integer; IsFunc: Boolean): Boolean;
    function BindMethod(T: TType; const Key: string; R: TRoutine): TRoutine;
    procedure ParseParams(R: TRoutine; IsFunc: Boolean);
    function SameProto(A, B: TRoutine): Boolean;

    // generic
    function GenericAhead(N: Integer; out Count: Integer): Boolean;
    function ParseTypeArgs: TArray<TType>;
    procedure DeclareGeneric(const NameTok: TToken; IsFunc, IsClass, IsMethod: Boolean; Cls: TType);
    procedure SkipConstraints;
    function GenScope(G: TGeneric; const Args: TArray<TType>; Parent: TScope): TScope;
    function SaveState: TState;
    procedure RestoreState(const S: TState);
    function Instantiate(G: TGeneric; Args: TArray<TType>; const At: TToken): TType;
    function InstRoutine(G: TGeneric; const Args: TArray<TType>; const At: TToken): TRoutine;
    procedure BindBodies(T: TType);
    function Infer(G: TGeneric; const Args: TArray<TExpr>; out Types: TArray<TType>): Boolean;

    // üye ifadeleri
    function Member(Base: TExpr; CT: TType; S: TSym; const N: TToken; Inh: Boolean): TExpr;
    function ArgsAhead: Integer;
    function DotMember(Base: TExpr; CT: TType; const N: TToken; Inh: Boolean): TExpr;
    function TypeExpr(T: TType; const At: TToken): TExpr;
    function Candidates(S: TSym): TArray<TRoutine>;
    function Choose(const List: TArray<TRoutine>; const Args: TArray<TExpr>; S: TSym;
      const At: TToken): TRoutine;
    function FitArgs(R: TRoutine; Args: TArray<TExpr>; const Name: string; const At: TToken): TArray<TExpr>;
    function MkCall(R: TRoutine; Base: TExpr; CT: TType; const Args: TArray<TExpr>; const At: TToken;
      Inh: Boolean): TExpr;
    function MethodCall(S: TSym; Base: TExpr; CT: TType; const At: TToken; Inh: Boolean): TExpr;
    function BaseOf(Sc: TScope; const At: TToken): TExpr;
    function PropRead(E: TExpr): TExpr;
    function PropStore(E, V: TExpr; const At: TToken): TStmt;
    function ClassRefExpr(T: TType; const At: TToken): TExpr;
    function CallPtr(E: TExpr; const At: TToken): TExpr;
    function AutoCall(E: TExpr): TExpr;
    function FuncValue(E: TExpr; T: TType): TExpr;
    function ParseAnon: TExpr;
    function ParseInherited: TExpr;
    function MkIsAs(E: TExpr; const At: TToken): TExpr;
    function ObjConv(E: TExpr; T: TType): TExpr;
    function GuidExpr(T: TType; const At: TToken): TExpr;
    function Operator_(const Name: string; const Args: TArray<TExpr>; Res: TType; const At: TToken): TExpr;
    function ParseTry: TStmt;
    function ParseRaise: TStmt;
    function ForSet(const At: TToken; Src, V: TExpr; ElemVar: TToken; ElemType: TType): TStmt;
    function ForEnum(const At: TToken; Src, V: TExpr; ElemVar: TToken; ElemType: TType): TStmt;
    function Addressable(E: TExpr): TExpr;
  public
    function SetBits(E: TExpr): TBits;
    constructor Create(const Opt: TCompilerOptions; const Log: TProc<string>);
    procedure ParseMain(const FileName: string);
    /// Gerekirse gövdeyi şimdi çözümler
    procedure NeedBody(R: TRoutine; const At: TToken);
    procedure Fail(const T: TToken; const Msg: string);
    /// lib\System.pas içindeki çalışma zamanı fonksiyonu
    function RtlRoutine(const Name: string): TRoutine;
    function RtlVar(const Name: string): TSym;
    function IsRtl(R: TRoutine): Boolean;
    function HasRtti(T: TType): Boolean;
    function KindOf(T: TType): Integer;
    /// System.Variants.wasm.pas içindeki fonksiyon
    function VarRoutine(const Name: string): TRoutine;
    property CompType: TType read tComp;
    property AnsiType: TType read tAnsi;
    function ClassInfoRoutine: TRoutine;
    property IIntf: TType read GetIIntf;
    function AnsiOf(const Name: string; CP: Integer): TType;
    function ShortOf(N: Integer): TType;
    function AnsiCall(const Name: string; const Args: TArray<TExpr>; T: TType; const At: TToken): TExpr;
    function AnsiConst(const S: string; T: TType; const At: TToken): TExpr;
    function ToAnsiStr(E: TExpr; T: TType): TExpr;
    function ToShort(E: TExpr; T: TType): TExpr;
    function MkAnsiText(Op: TOp; A, B: TExpr; T: TType; const At: TToken): TExpr;
    function IsAnsi(E: TExpr): Boolean;
    function ImplOf(C, I: TType): Integer;
    function IntfMethod(C, I: TType; R: TRoutine): TRoutine;
    /// SysUtils.wasm.pas içindeki fonksiyon; SysUtils kullanılmıyorsa nil
    function SysUtilsRoutine(const Name: string): TRoutine;
    /// Sınıfı veya interface'i JavaScript nesnesine kopyalayan fonksiyonlar
    function WebClass(T: TType): TWebClass;
    function CanWeb(T: TType): Boolean;
    /// Özelliği veya gizli alanı olan kullanıcı kaydı: sınıf gibi özellik özellik kopyalanır
    function PropRecord(T: TType): Boolean;
    /// System.SysUtils'in genel değişkeni .wasm'a girdi mi
    function SysUtilsVarUsed(const Name: string): Boolean;
    /// Kütüphanenin kullanılan external fonksiyonları (bkz. ENeedImport)
    function LibImports: TArray<TRoutine>;
    function GetLibInits: TList<TLibInit>;
    procedure RegisterInits;
    /// Birimin içinden bakılınca bu adın gösterdiği; hata ayıklama bilgisi için
    function UnitSym(U: TUnitFile; const Key: string): TSym;
    property LibInits: TList<TLibInit> read GetLibInits;
    property UserUnits: TList<TUnitFile> read FUserUnits;
    property ExportList: TList<TExportItem> read FExports;
    property HasAsync: Boolean read FHasAsync;
    property Options: TCompilerOptions read FOpt;
    property MainFile: string read FMainFile;
    property DoubleType: TType read tDouble;
    property ErrorCount: Integer read FErrorCount;
    property Builtin32: TType read tInteger;
  end;

function QualName(T: TType): string;
function RttiName(T: TType): string;
/// Derlemeyi yapan bilgisayarın dili, "tr-TR" gibi
function LocaleName: string;

implementation

uses
  Winapi.Windows, System.IOUtils, System.StrUtils, System.Math;

const
  TIP = ' If this is only needed on the VCL side, wrap it in {$IFNDEF WASM} ... {$ENDIF}.';

function TExportItem.Title: string;
var
  P: TSym;
begin
  Result := '';
  for P in Routine.Visible do
    Result := Result + IfThen(Result <> '', '; ') + P.Name + ': ' + P.Typ.Title;
  Result := Name + '(' + Result + ')';
  if Routine.ResultType <> nil then
    Result := Result + ': ' + Routine.ResultType.Title;
end;

constructor TParser.Create(const Opt: TCompilerOptions; const Log: TProc<string>);
var
  T: TToken;
begin
  inherited Create;
  FOpt := Opt;
  FLog := Log;
  FUnits := TObjectDictionary<string, TUnitFile>.Create;
  FWebSeen := TList<TType>.Create;
  FUserUnits := TList<TUnitFile>.Create;
  FExports := TList<TExportItem>.Create;
  FPending := TList<TPair<TType, TToken>>.Create;
  FDynTypes := TDictionary<TType, TType>.Create;
  FSetTypes := TDictionary<TType, TType>.Create;
  FOpenTypes := TDictionary<TType, TType>.Create;
  FRefTypes := TDictionary<TType, TType>.Create;
  InitBuiltins;
  T := Default(TToken);
  FSystem := LoadUnit(T, 'System', '', nil);
end;

/// Verilmesi zorunlu parametre sayısı
function MinArgs(R: TRoutine): Integer;
var
  P: TSym;
begin
  Result := 0;
  for P in R.Params do
    if not P.Hidden and (P.Default = nil) then
      Inc(Result);
end;

{ --- temel yardımcılar --- }

function TParser.Tok: TToken;
begin
  Result := FToks.List[FPos];
end;

procedure TParser.Next;
begin
  if FPos < FToks.Count - 1 then
    Inc(FPos);
end;

function TParser.PeekKey(N: Integer): string;
begin
  if FPos + N < FToks.Count then
    Result := FToks.List[FPos + N].Key
  else
    Result := '';
end;

function TParser.IsSym(const K: string): Boolean;
begin
  Result := (FToks.List[FPos].Kind = tkSym) and (FToks.List[FPos].Key = K);
end;

function TParser.IsKw(const K: string): Boolean;
begin
  Result := (FToks.List[FPos].Kind = tkKeyword) and (FToks.List[FPos].Key = K);
end;

function TParser.IsWord(const K: string): Boolean;
begin
  Result := (FToks.List[FPos].Kind in [tkIdent, tkKeyword]) and (FToks.List[FPos].Key = K);
end;

function TParser.AcceptSym(const K: string): Boolean;
begin
  Result := IsSym(K);
  if Result then
    Next;
end;

function TParser.AcceptKw(const K: string): Boolean;
begin
  Result := IsKw(K);
  if Result then
    Next;
end;

procedure TParser.Err(const T: TToken; const Msg: string);
begin
  raise ECompile.CreateAt(T.FileName, T.Line, T.Col, Msg);
end;

procedure TParser.Err(const T: TToken; const Fmt: string; const Args: array of const);
begin
  Err(T, Format(Fmt, Args));
end;

procedure TParser.Fail(const T: TToken; const Msg: string);
begin
  Err(T, Msg);
end;

procedure TParser.NotYet(const T: TToken; const What: string; Stage: Integer);
begin
  Err(T, '%0:s is not supported yet.%2:s', [What, Stage, TIP]);
end;

procedure TParser.Report(E: ECompile);
begin
  Inc(FErrorCount);
  // Boş ileti: asıl hata daha önce bildirildi
  if E.Message <> '' then
    FLog(Format('%s(%d,%d): error DW001: %s', [E.FileName, E.Line, E.Col, E.Message]));
end;

procedure TParser.ExpectSym(const K: string);
begin
  if not AcceptSym(K) then
    Err(Tok, '"%s" expected but "%s" found', [K, Tok.Text]);
end;

procedure TParser.ExpectKw(const K: string);
begin
  if not AcceptKw(K) then
    Err(Tok, '"%s" expected but "%s" found', [K, Tok.Text]);
end;

function TParser.ExpectIdent: TToken;
begin
  Result := Tok;
  if Result.Kind <> tkIdent then
    Err(Result, 'identifier expected but "%s" found', [Result.Text]);
  Next;
end;

/// lib\System.pas içindeki tür
function TParser.SysType(const Name: string): TType;
var
  S: TSym;
begin
  if not FSystem.Intf.TryGetValue(Name, S) or (S.Typ = nil) then
  begin
    if S <> nil then
      raise Exception.CreateFmt('lib\System.pas: cannot resolve %s: %s', [Name, S.Msg]);
    raise Exception.CreateFmt('%s is missing in lib\System.pas', [Name]);
  end;
  Result := S.Typ;
end;

function TParser.RtlRoutine(const Name: string): TRoutine;
var
  S: TSym;
begin
  if not FSystem.Intf.TryGetValue(LowerCase(Name), S) or (S.Kind <> skRoutine) then
    raise Exception.CreateFmt('%s is missing in lib\System.pas', [Name]);
  Result := S.Routines[0];
end;

/// lib\System.pas'ın uygulama bölümündeki değişken
function TParser.RtlVar(const Name: string): TSym;
begin
  if not FSystem.Impl.TryGetValue(LowerCase(Name), Result) or (Result.Kind <> skVar) then
    raise Exception.CreateFmt('%s is missing in lib\System.pas', [Name]);
end;

function TParser.GetLibInits: TList<TLibInit>;
begin
  if FLibInits = nil then
    FLibInits := TList<TLibInit>.Create;
  Result := FLibInits;
end;

function TParser.LibImports: TArray<TRoutine>;
var
  N: string;
  U: TUnitFile;
  R: TRoutine;
begin
  Result := [];
  for N in FOpt.LibImports do
    for U in FUnits.Values do
      if N.StartsWith(U.Name + '.') then
      begin
        ParseImplementation(U);
        for R in U.Routines do
          if R.IsExternal and SameText(U.Name + '.' + R.Name, N) then
            Result := Result + [R];
      end;
end;

function TParser.SysUtilsVarUsed(const Name: string): Boolean;
var
  U: TUnitFile;
  S: TSym;
begin
  for U in FUnits.Values do
    if SameText(U.Name, 'System.SysUtils') then
      Exit((U.Intf.TryGetValue(LowerCase(Name), S) or U.Impl.TryGetValue(LowerCase(Name), S)) and (S.Addr >= 0));
  Result := False;
end;

function TParser.SysUtilsRoutine(const Name: string): TRoutine;
var
  U: TUnitFile;
  S: TSym;
begin
  for U in FUnits.Values do
    if SameText(U.Name, 'System.SysUtils') then
    begin
      ParseImplementation(U);
      if U.Impl.TryGetValue(LowerCase(Name), S) then
        Exit(S.Routines[0]);
    end;
  Result := nil;
end;

function TParser.VarRoutine(const Name: string): TRoutine;
var
  U: TUnitFile;
  S: TSym;
begin
  for U in FUnits.Values do
    if SameText(U.Name, 'System.Variants') then
    begin
      ParseImplementation(U);
      if U.Impl.TryGetValue(LowerCase(Name), S) then
        Exit(S.Routines[0]);
    end;
  Result := nil;
end;

/// Variant işlemleri Delphi'nin System.Variants'ında yapılır; bu birim uses'ta
/// yazılı olmasa da yüklenir
function TParser.VarCall(const Name: string; const Args: TArray<TExpr>; T: TType; const At: TToken): TExpr;
var
  R: TRoutine;
begin
  R := VarRoutine(Name);
  if R = nil then
  begin
    LoadUnit(At, 'System.Variants', '', FSystem);
    R := VarRoutine(Name);
  end;
  if R = nil then
    Err(At, '%s is missing in lib\System.Variants.wasm.pas', [Name]);
  Result := MkCall(R, nil, nil, FitArgs(R, Args, Name, At), At, False);
  if T <> nil then
    Result.Typ := T;
end;

/// Variant'a veya Variant'tan dönüşüm; olmuyorsa nil. Türler dcc64'te ölçüldü:
/// 5 -> Byte, 1.5 -> Currency, 'x' -> UnicodeString
function TParser.VarConv(E: TExpr; T: TType): TExpr;
var
  S: TType;
  K: Integer;
  At: TToken;
begin
  S := E.Typ;
  At := E.Tok;
  Result := nil;
  if T.Vari <> 0 then
  begin
    if S.Vari <> 0 then
    begin
      if T = tOle then
        Exit(VarCall('_VarOle', [E], tOle, At));
      Result := E.Copy;
      Result.Typ := T;
      Exit;
    end;
    if E.Scaled <> 0 then
      E := Unscale(E);
    case S.Kind of
      tyInt, tyEnum:
        if S = tComp then
          Result := VarCall('_VarOfReal', [E], tVariant, At)
        else
        begin
          if (E.Kind = ekConst) and not E.Val.Typed and (S.Kind = tyInt) then
            if S.IsUInt64 and (E.Val.I < 0) then K := 21
            else if E.Val.I < Low(Integer) then K := 20
            else if E.Val.I < Low(SmallInt) then K := 3
            else if E.Val.I < Low(ShortInt) then K := 2
            else if E.Val.I < 0 then K := 16
            else if E.Val.I <= $FF then K := 17
            else if E.Val.I <= $FFFF then K := 18
            else if E.Val.I <= $FFFFFFFF then K := 19
            else K := 20
          else if S = tSoft then K := 3
          else if S.Size = 8 then K := IfThen(S.Signed, 20, 21)
          else if S.Size = 4 then K := IfThen(S.Signed, 3, 19)
          else if S.Size = 2 then K := IfThen(S.Signed, 2, 18)
          else K := IfThen(S.Signed, 16, 17);
          Result := VarCall('_VarOfOrd', [Conv(E, tInt64), IntConst(K, At)], tVariant, At);
        end;
      tyBool: Result := VarCall('_VarOfBool', [Conv(E, tBool)], tVariant, At);
      tyFloat:
        if (E.Kind = ekConst) and E.Val.Cur then
          Result := VarCall('_VarOfCurr', [Coerce(E, tCurrency)], tVariant, At)
        else if E.Decl.Name = 'TDateTime' then
          Result := VarCall('_VarOfDate', [E], tVariant, At)
        else
          Result := VarCall('_VarOfReal', [E], tVariant, At);
      tyCurrency: Result := VarCall('_VarOfCurr', [E], tVariant, At);
      tyStr, tyString:
        if E.Decl = tWide then
          Result := VarCall('_VarOfWide', [E], tVariant, At)
        else
          Result := VarCall('_VarOfStr', [E], tVariant, At);
      tyChar:
        if S.Size = 2 then
          Result := VarCall('_VarOfStr', [E], tVariant, At)
        else
          Result := VarCall('_VarOfAnsi', [E], tVariant, At);
      tyAnsi: Result := VarCall('_VarOfAnsi', [E], tVariant, At);
      tyArray:
        if S.Short then
          Result := VarCall('_VarOfAnsi', [E], tVariant, At);
      tyIntf: Result := VarCall('_VarOfIntf', [E], tVariant, At);
      tyDynArray:
        begin
          Result := TypeInfoExpr(E.Decl, At);
          Result.Val.I := 1;
          Result := VarCall('_VarOfDyn', [Conv(E, tPtr), Result], tVariant, At);
        end;
    end;
    if (Result <> nil) and (T = tOle) then
      Result := VarCall('_VarOle', [Result], tOle, At);
    Exit;
  end;
  case T.Kind of
    tyInt:
      if T = tComp then
        Result := Coerce(VarCall('_VarReal', [E], nil, At), T)
      else if T.IsUInt64 then
        Result := VarCall('_VarU64', [E], T, At)
      else if T.Is64 or (T.Size = 4) and not T.Signed then
        Result := Conv(VarCall('_VarI64', [E], nil, At), T)
      else
        Result := Conv(VarCall('_VarInt', [E], nil, At), T);
    tyEnum: Result := Conv(VarCall('_VarInt', [E], nil, At), T);
    tyBool: Result := Conv(VarCall('_VarBool', [E], nil, At), T);
    tyFloat: Result := Conv(VarCall('_VarReal', [E], nil, At), T);
    tyCurrency: Result := VarCall('_VarCurr', [E], nil, At);
    tyString: Result := VarCall('_VarStr', [E], nil, At);
    tyAnsi: Result := VarCall('_VarAnsi', [E, IntConst(IfThen(T.Base = $FFFF, 0, T.Base), At)], T, At);
    tyArray:
      if T.Short then
        Result := Coerce(VarCall('_VarAnsi', [E, IntConst(0, At)], tAnsi, At), T);
    tyIntf:
      if T = GetIIntf then
        Result := VarCall('_VarIntf', [E], nil, At)
      else if T.Name = 'IDispatch' then
        Result := VarCall('_VarDisp', [E], nil, At);
    tyDynArray:
      begin
        Result := TypeInfoExpr(T, At);
        Result.Val.I := 1;
        Result := VarCall('_VarDyn', [E, Result], T, At);
      end;
  end;
end;

/// Sayı bekleyen yerde Variant T türüne çevrilir
function TParser.NumOf(E: TExpr; T: TType): TExpr;
begin
  Result := E;
  if E.Typ.Vari <> 0 then
    Result := Coerce(E, T);
end;

/// {$R+}: E, Lo..Hi dışındaysa ERangeError. Sığacağı türünden belliyse denetlenmez
function TParser.InRange(E: TExpr; Lo, Hi: Int64; const At: TToken): TExpr;
begin
  if not (tfRange in At.Flags) or (E.Kind = ekConst) then
    Exit(E);
  if E.Typ = tSoft then
    E := Conv(E, tInteger);
  if E.Typ.IsUInt64 then
    Lo := Max(Lo, 0)
  else if (E.Typ.Lo >= Lo) and (E.Typ.Hi <= Hi) then
    Exit(E);
  Result := RtlCall('_RangeChk', [Conv(E, tInt64), OrdConst(Lo, tInt64, At), OrdConst(Hi, tInt64, At)], tInt64, At);
end;

/// {$R+}: metin ve dinamik dizi indisi. Dizi iki kez okunduğu için yalnızca
/// değişkenlerde denetlenir, fonksiyon sonucunda denetlenmez
function TParser.IndexIn(E, A: TExpr; const At: TToken): TExpr;
var
  X, N: TExpr;
begin
  Result := E;
  if not (tfRange in At.Flags) or (A.Typ.Kind = tyPointer) then
    Exit;
  X := A;
  while X.Kind = ekField do
    X := X.A;
  if X.Kind <> ekVar then
    Exit;
  N := LengthExpr(A, At);
  if not A.Typ.IsStr then
    N := MkBin(opSub, N, IntConst(1, At), At);
  Result := RtlCall('_RangeChk', [Conv(E, tInt64), OrdConst(Ord(A.Typ.IsStr), tInt64, At),
    Conv(N, tInt64)], tInt64, At);
end;

function TParser.ParseCond: TExpr;
begin
  Result := NumOf(ParseExpr, tBool);
end;

function TParser.IsRtl(R: TRoutine): Boolean;
begin
  Result := R.UnitFile = FSystem;
end;

{ --- yerleşik türler ve adlar --- }

function TParser.AnsiOf(const Name: string; CP: Integer): TType;
begin
  Result := TType.Create(tyAnsi, Name, 4);
  Result.Elem := tAnsiChar;
  Result.Base := CP;
end;

/// string[N]
function TParser.ShortOf(N: Integer): TType;
begin
  if FShorts = nil then
    FShorts := TDictionary<Integer, TType>.Create;
  if FShorts.TryGetValue(N, Result) then
    Exit;
  Result := TType.Create(tyArray, 'string[' + N.ToString + ']', N + 1);
  Result.Align := 1;
  Result.Elem := tAnsiChar;
  Result.Index := TType.Create(tyInt, '', 4, True, 0, N);
  Result.Index.Root := tInteger;
  Result.Short := True;
  FShorts.Add(N, Result);
end;

function TParser.NewInt(const Name: string; Size: Integer; Signed: Boolean): TType;
var
  Lo, Hi: Int64;
begin
  if Signed then
  begin
    Hi := Int64(UInt64($7FFFFFFFFFFFFFFF) shr (64 - Size * 8));
    Lo := -Hi - 1;
  end
  else
  begin
    Lo := 0;
    Hi := Int64(UInt64($FFFFFFFFFFFFFFFF) shr (64 - Size * 8));
  end;
  Result := TType.Create(tyInt, Name, Size, Signed, Lo, Hi);
  FBuiltins.Add(LowerCase(Name), TSym.Create(skType, Name, Result));
end;

procedure TParser.InitBuiltins;

  procedure Alias(const Names: string; T: TType);
  var
    N: string;
  begin
    for N in Names.Split([' ']) do
      FBuiltins.Add(LowerCase(N), TSym.Create(skType, N, T));
  end;

  procedure Missing(const Names, What: string; Stage: Integer);
  var
    N: string;
    S: TSym;
  begin
    for N in Names.Split([' ']) do
    begin
      S := TSym.Create(skUnsupported, N);
      S.Msg := Format('%0:s is not supported yet.%2:s',
        [IfThen(What = '', '"' + N + '"', What), Stage, TIP]);
      FBuiltins.Add(LowerCase(N), S);
    end;
  end;

  procedure ConstSym(const Name: string; T: TType; V: Int64);
  var
    S: TSym;
  begin
    S := TSym.Create(skConst, Name, T);
    S.Val.I := V;
    FBuiltins.Add(LowerCase(Name), S);
  end;

var
  N: string;
  T: TType;
begin
  FBuiltins := TScope.Create(nil);
  tInteger := NewInt('Integer', 4, True);
  tCardinal := NewInt('Cardinal', 4, False);
  // Byte/Word işlemlerinin sonucu: Delphi bunu işaretsiz hesaplar, ama işaretli
  // bir sayıyla karşılaşınca (Cardinal'dan farklı olarak) 32 bit Integer sayar.
  tSoft := TType.Create(tyInt, 'Integer', 4, False, 0, 4294967295);
  tInt64 := NewInt('Int64', 8, True);
  tUInt64 := NewInt('UInt64', 8, False);
  tComp := NewInt('Comp', 8, True); // 64 bit tam sayı; ondalık atanınca yuvarlanır
  tByte := NewInt('Byte', 1, False);
  tShortInt := NewInt('ShortInt', 1, True);
  tWord := NewInt('Word', 2, False);
  tSmallInt := NewInt('SmallInt', 2, True);
  Alias('LongInt Int32 FixedInt NativeInt IntPtr', tInteger);
  Alias('LongWord DWord UInt32 FixedUInt NativeUInt UIntPtr', tCardinal);
  Alias('Int8', tShortInt);
  Alias('UInt8', tByte);
  Alias('Int16', tSmallInt);
  Alias('UInt16', tWord);

  tSingle := TType.Create(tyFloat, 'Single', 4);
  tDouble := TType.Create(tyFloat, 'Double', 8);
  tExtended := TType.Create(tyFloat, 'Extended', 8);
  Alias('Single', tSingle);
  Alias('Double', tDouble);
  for N in string('Real TDateTime TDate TTime').Split([' ']) do
    Alias(N, Distinct(tDouble, N));
  FBuiltins['tdatetime'].Typ.DateKind := 'date';
  Alias('Extended', tExtended);

  tBool := TType.Create(tyBool, 'Boolean', 1, False, 0, 1);
  Alias('Boolean', tBool);
  Alias('ByteBool', TType.Create(tyBool, 'ByteBool', 1, True, 0, 1));
  Alias('WordBool', TType.Create(tyBool, 'WordBool', 2, True, 0, 1));
  Alias('LongBool', TType.Create(tyBool, 'LongBool', 4, True, 0, 1));
  for N in string('bytebool wordbool longbool').Split([' ']) do
    FBuiltins[N].Typ.Root := tBool;
  tChar := TType.Create(tyChar, 'Char', 2, False, 0, $FFFF);
  Alias('Char WideChar', tChar);
  tAnsiChar := TType.Create(tyChar, 'AnsiChar', 1, False, 0, $FF);
  Alias('AnsiChar', tAnsiChar);
  tStrLit := TType.Create(tyStr, 'string literal', 4);
  tNilType := TType.Create(tyNil, 'nil', 4);
  tPtr := TType.Create(tyPointer, 'Pointer', 4);
  Alias('Pointer', tPtr);
  tString := TType.Create(tyString, 'string', 4);
  Alias('UnicodeString', tString);
  tWide := Distinct(tString, 'WideString');
  Alias('WideString', tWide);
  tAnsi := AnsiOf('AnsiString', DefaultSystemCodePage);
  Alias('AnsiString', tAnsi);
  tRaw := AnsiOf('RawByteString', $FFFF);
  Alias('RawByteString', tRaw);
  Alias('UTF8String', AnsiOf('UTF8String', CP_UTF8));
  tShort := ShortOf(255);
  tShort.Name := 'ShortString';
  Alias('ShortString', tShort);
  tCurrency := TType.Create(tyCurrency, 'Currency', 8, True);
  Alias('Currency', tCurrency);
  tVariant := TType.Create(tyRecord, 'Variant', 16);
  tVariant.Vari := 1;
  tOle := TType.Create(tyRecord, 'OleVariant', 16);
  tOle.Vari := 2;
  for T in [tVariant, tOle] do
  begin
    T.Align := 8;
    T.Fields := TList<TSym>.Create;
    Alias(T.Name, T);
  end;
  tArrLit := TType.Create(tyArrLit, '[...]', 4);
  tFuncName := TType.Create(tyFunc, 'function', 4);

  ConstSym('True', tBool, 1);
  ConstSym('False', tBool, 0);
  ConstSym('MaxInt', tInteger, MaxInt);
  ConstSym('MaxLongint', tInteger, MaxInt);
  FBuiltins['maxint'].Val.Typed := True; // Variant'a Integer olarak girer
  FBuiltins['maxlongint'].Val.Typed := True;

  for N in string('abs sqr sqrt trunc round int frac odd ord chr succ pred low high ' +
    'length sizeof default assigned inc dec exit break continue ' +
    'gettypekind ismanagedtype hasweakref __compare __equal __elemsize __iscurrency typeinfo ' +
    'new dispose initialize finalize ' +
    'setlength copy insert delete concat move fillchar include exclude str val tarray assert ' +
    'varclear varcopy varcast vararrayredim __heapbase __memsize __memgrow __runerror').Split([' ']) do
    FBuiltins.Add(N, TSym.Create(skBuiltin, N));

  Missing('WriteLn Write ReadLn', '', 4);
  Missing('Halt RunError', '', 4);
end;

{ --- ad arama --- }

function TParser.InUnit(U: TUnitFile; const Key: string): TSym;
begin
  if not U.Intf.TryGetValue(Key, Result) then
    Result := nil;
end;

function TParser.UnitSym(U: TUnitFile; const Key: string): TSym;
var
  I: Integer;
begin
  if U.Impl.TryGetValue(Key, Result) or U.Intf.TryGetValue(Key, Result) then
    Exit;
  for I := U.UsesImpl.Count - 1 downto 0 do
  begin
    Result := InUnit(U.UsesImpl[I], Key);
    if Result <> nil then
      Exit;
  end;
  for I := U.UsesIntf.Count - 1 downto 0 do
  begin
    Result := InUnit(U.UsesIntf[I], Key);
    if Result <> nil then
      Exit;
  end;
  Result := nil;
  if FSystem <> nil then
    Result := InUnit(FSystem, Key);
  if Result = nil then
    FBuiltins.TryGetValue(Key, Result);
end;

function TParser.Lookup(const Key: string): TSym;
var
  S: TScope;
  I: Integer;
begin
  FFound := nil;
  S := FScope;
  while S <> nil do
  begin
    if S.TryGetValue(Key, Result) then
    begin
      if S.OfType <> nil then
        FFound := S;
      Exit;
    end;
    if S.OfType <> nil then
    begin
      Result := FindMember(S.OfType, Key);
      if (Result = nil) and ((S.SelfSym <> nil) or (S.Base <> nil)) then
        Result := MemberSym(S.OfType, Key);
      if Result <> nil then
      begin
        FFound := S;
        Exit;
      end;
    end;
    S := S.Parent;
  end;
  if FUnit.Impl.TryGetValue(Key, Result) or FUnit.Intf.TryGetValue(Key, Result) then
    Exit;
  for I := FUnit.UsesImpl.Count - 1 downto 0 do
  begin
    Result := InUnit(FUnit.UsesImpl[I], Key);
    if Result <> nil then
      Exit;
  end;
  for I := FUnit.UsesIntf.Count - 1 downto 0 do
  begin
    Result := InUnit(FUnit.UsesIntf[I], Key);
    if Result <> nil then
      Exit;
  end;
  if FSystem <> nil then
  begin
    Result := InUnit(FSystem, Key);
    if Result <> nil then
      Exit;
  end;
  if FBuiltins.TryGetValue(Key, Result) then
    Exit;
  Result := nil;
  if LoadDelphiSystem(Key) then
    Result := InUnit(FSystem, Key);
end;

function TParser.FindVisibleUnit(const Key: string): TUnitFile;
var
  U: TUnitFile;
begin
  if SameText(FUnit.Name, Key) then
    Exit(FUnit);
  if Key = 'system' then
    Exit(FSystem);
  for U in FUnit.UsesImpl do
    if SameText(U.Name, Key) or SameText(U.Name, 'System.' + Key) then
      Exit(U);
  for U in FUnit.UsesIntf do
    if SameText(U.Name, Key) or SameText(U.Name, 'System.' + Key) then
      Exit(U);
  Result := nil;
end;

/// Ad veya Birim.Ad okur. Bulunamayan ad hatadır.
function TParser.ParseSymRef: TSym;
var
  T: TToken;
  Path: string;
  U, Best: TUnitFile;
  N, BestN: Integer;

  /// Ad<Tür, ...>: generic'in bu türlerle açılmış hali
  function Generic(U: TUnitFile): TSym;
  var
    G: TSym;
    Count: Integer;
  begin
    if not IsSym('<') or not GenericAhead(0, Count) then
      Exit(nil);
    if U = nil then
      G := Lookup(T.Key + '`' + Count.ToString)
    else
      G := InUnit(U, T.Key + '`' + Count.ToString);
    if (G = nil) or (G.Kind <> skGeneric) or G.Gens[0].IsMethod then
      Exit(G);
    FFound := nil;
    Result := TSym.Create(skType, T.Text, Instantiate(G.Gens[0], ParseTypeArgs, T));
  end;

begin
  T := ExpectIdent;
  Result := Generic(nil);
  if Result <> nil then
    Exit;
  Result := Lookup(T.Key);
  if (Result = nil) and IsSym('.') then
  begin
    // En uzun eşleşen birim adı: System.Math.RoundTo
    Path := T.Key;
    Best := FindVisibleUnit(Path);
    BestN := 0;
    N := 0;
    while (PeekKey(N) = '.') and (FToks.List[FPos + N + 1].Kind = tkIdent) do
    begin
      Path := Path + '.' + PeekKey(N + 1);
      Inc(N, 2);
      U := FindVisibleUnit(Path);
      if U <> nil then
      begin
        Best := U;
        BestN := N;
      end;
    end;
    if Best <> nil then
    begin
      Inc(FPos, BestN);
      ExpectSym('.');
      T := ExpectIdent;
      FFound := nil;
      Result := Generic(Best);
      if Result <> nil then
        Exit;
      if Best = FUnit then
        Best.Impl.TryGetValue(T.Key, Result);
      if Result = nil then
        Result := InUnit(Best, T.Key);
      if (Result = nil) and (Best = FSystem) then
        FBuiltins.TryGetValue(T.Key, Result);
    end;
  end;
  if Result = nil then
    Err(T, 'undeclared identifier: "%s"', [T.Text]);
  if Result.Kind = skUnsupported then
    if Result.Msg = '' then
      Err(T, '')
    else if (Result.UnitFile <> nil) and Result.UnitFile.IsLib and not FUnit.IsLib then
      Err(T, '"%s" (%s) is not available in WASM: %s', [T.Text, Result.UnitFile.Name, Result.Msg])
    else
      Err(T, Result.Msg);
end;

function TParser.TargetScope: TScope;
begin
  if FScope <> nil then
    Result := FScope
  else if FUnit.State = usInterface then
    Result := FUnit.Intf
  else
    Result := FUnit.Impl;
end;

procedure TParser.Declare(S: TSym; const T: TToken);
var
  Scope: TScope;
  Old: TSym;
begin
  Scope := TargetScope;
  S.UnitFile := FUnit;
  if FOverride and (FScope = nil) and (S.Kind = skVar) and
     FUnit.Intf.TryGetValue(LowerCase(S.Name), Old) and (Old.Kind = skVar) then
  begin
    // Delphi'nin başlangıç kodunda doldurduğu değişkenin değeri
    Old.InitData := S.InitData;
    Old.Fixups := S.Fixups;
    Exit;
  end;
  if Scope.TryGetValue(LowerCase(S.Name), Old) and (Old.Kind <> skUnsupported) and not Old.Hidden and
     not ((Old.Kind = skType) and (S.Kind = skType) and (Old.Typ = S.Typ)) then
    if not FUnit.IsLib then
      Err(T, 'identifier redeclared: "%s"', [S.Name]);
  Scope.AddOrSetValue(LowerCase(S.Name), S);
end;

/// Yalnızca AnsiString aldığı için kullanılamayan tanım: string bekleyen eşi
/// varken Delphi de onu seçmez.
function AnsiOnly(const Msg: string): Boolean;
begin
  Result := Msg.StartsWith('"AnsiString"') or Msg.StartsWith('"RawByteString"') or
    Msg.StartsWith('"UTF8String"') or Msg.StartsWith('"ShortString"');
end;

procedure TParser.DeclareUnsupported(const T: TToken; const Msg: string);
var
  S, Old: TSym;
begin
  if TargetScope.TryGetValue(T.Key, Old) and (Old.Kind = skRoutine) then
  begin
    // Diğer aşırı yüklemeler kullanılabilir, ama tam eşleşme aranır
    if not AnsiOnly(Msg) then
      Old.Msg := Msg;
    Exit;
  end;
  S := TSym.Create(skUnsupported, T.Text);
  S.UnitFile := FUnit;
  if FUnit.IsLib then
    S.Msg := Msg;
  TargetScope.AddOrSetValue(T.Key, S);
end;

{ --- birimler --- }

function TParser.LocateUnit(const Name, InPath: string; From: TUnitFile; out Lib: Boolean;
  out FileName: string): Boolean;
var
  Dir, N: string;
begin
  Lib := False;
  if (InPath <> '') and (From <> nil) then
  begin
    FileName := TPath.GetFullPath(TPath.Combine(TPath.GetDirectoryName(From.FileName), InPath));
    Exit(TFile.Exists(FileName));
  end;
  if (From <> nil) and not From.IsLib then
  begin
    FileName := TPath.Combine(TPath.GetDirectoryName(From.FileName), Name + '.pas');
    if TFile.Exists(FileName) then
      Exit(True);
  end;
  for Dir in FOpt.SearchPath do
  begin
    FileName := TPath.Combine(Dir, Name + '.pas');
    if TFile.Exists(FileName) then
      Exit(True);
  end;
  Lib := True;
  for N in TArray<string>.Create(Name, 'System.' + Name) do
  begin
    FileName := TPath.Combine(FOpt.LibDir, N + '.pas');
    if TFile.Exists(FileName) then
      Exit(True);
    // Masaüstünde de kullanılan birimler (WasmBuilder.JavaScript)
    FileName := TPath.Combine(FOpt.LibDir, 'delphi\' + N + '.pas');
    if TFile.Exists(FileName) then
      Exit(True);
    for Dir in FOpt.DelphiSource do
    begin
      FileName := TPath.Combine(Dir, N + '.pas');
      if TFile.Exists(FileName) then
        Exit(True);
    end;
  end;
  Result := False;
end;

function TParser.LoadUnit(const NameTok: TToken; const Name, InPath: string;
  From: TUnitFile): TUnitFile;
var
  FileName, Key, Full: string;
  Lib: Boolean;
  Lexer: TLexer;
  SaveUnit: TUnitFile;
  SaveToks: TTokens;
  SavePos: Integer;
  SaveScope: TScope;
  SaveCur: TRoutine;
  T: TToken;
begin
  if not LocateUnit(Name, InPath, From, Lib, FileName) then
  begin
    if (From = nil) or From.IsLib then
      Exit(nil);
    if MatchText(Name.Split(['.'])[0], ['Vcl', 'Winapi', 'FMX', 'FireDAC', 'Data', 'Datasnap',
         'Soap', 'Web', 'REST', 'IBX', 'Xml', 'Bde']) or
       MatchText(Name, ['Windows', 'Messages', 'Forms', 'Controls', 'Graphics', 'Dialogs',
         'StdCtrls', 'ExtCtrls', 'ComCtrls', 'Buttons', 'Grids', 'DBGrids', 'Menus', 'DB',
         'ShellAPI', 'Registry', 'Printers']) then
      Err(NameTok, 'uses: "%s" cannot be used in the browser.%s', [Name, TIP])
    else
      Err(NameTok, 'uses: source (.pas) of unit "%s" not found.%s', [Name, TIP]);
  end;
  Key := LowerCase(FileName);
  if FUnits.TryGetValue(Key, Result) then
    Exit;

  Full := TPath.GetFileNameWithoutExtension(FileName);
  Result := TUnitFile.Create(Full, FileName, Lib);
  Result.Own := Lib and SameText(TPath.GetDirectoryName(FileName), FOpt.LibDir.TrimRight(['\']));
  FUnits.Add(Key, Result);
  if not Lib then
    FUserUnits.Add(Result);
  SaveUnit := FUnit; SaveToks := FToks; SavePos := FPos; SaveScope := FScope; SaveCur := FCur;
  try
    Lexer := TLexer.Create(FOpt.Defines, not Lib, FLog);
    Lexer.HighUni := Result.Own;
    try
      Result.Tokens := Lexer.Run(FileName);
    finally
      Lexer.Free;
    end;
    FUnit := Result;
    FToks := Result.Tokens;
    FPos := 0;
    FScope := nil;
    FCur := nil;
    Result.State := usInterface;
    if not IsKw('unit') then
      Err(Tok, 'a unit starting with "unit" expected');
    Next;
    T := Tok;
    while not IsSym(';') and (Tok.Kind <> tkEOF) do
      Next;
    ExpectSym(';');
    ExpectKw('interface');
    if IsKw('uses') then
      ParseUses(Result.UsesIntf);
    ParseSections(False);
    Result.ImplPos := FPos;
    Result.State := usReady;
    Inc(FOrder);
    Result.Order := FOrder;
    if not IsKw('implementation') then
      Err(Tok, '"implementation" expected but "%s" found', [Tok.Text]);
  finally
    FUnit := SaveUnit; FToks := SaveToks; FPos := SavePos; FScope := SaveScope; FCur := SaveCur;
  end;
end;

procedure TParser.ParseUses(List: TList<TUnitFile>);
var
  T: TToken;
  Name, Path: string;
  U: TUnitFile;
begin
  Next;
  if FUnit.IsLib then
    AcceptSym(','); // öncesindeki ad işletim sistemi dalındaydı
  repeat
    T := ExpectIdent;
    Name := T.Text;
    while IsSym('.') do
    begin
      Next;
      Name := Name + '.' + ExpectIdent.Text;
    end;
    Path := '';
    if AcceptKw('in') then
    begin
      Path := Tok.Text;
      Next;
    end;
    if SameText(Name, 'System') or SameText(Name, 'SysInit') then
      Continue;
    try
      U := LoadUnit(T, Name, Path, FUnit);
      if U <> nil then
        List.Add(U);
    except
      on E: ECompile do
        if not FUnit.IsLib then
          Report(E);
    end;
  until not AcceptSym(',');
  ExpectSym(';');
end;

/// SysUtils.FormatSettings'in başlangıç değeri: tarayıcıda Windows ayarı
/// okunamaz, derlemenin yapıldığı bilgisayarınki dosyaya yazılır.
/// Windows'un kod sayfası: $80..$FF'nin harfleri, sonra tabloda olmayıp benzerine çevrilen
/// harfler (harf, bayt) çiftleri olarak
function CodePageTable(CP: Cardinal): string;
var
  I: Integer;
  C: Char;
  B: AnsiChar;
  Plain: string;
begin
  SetLength(Plain, 128);
  for I := $80 to $FF do
  begin
    B := AnsiChar(I);
    UnicodeFromLocaleChars(CP, 0, @B, 1, @Plain[I - $7F], 1);
  end;
  Result := Plain;
  for I := $80 to $FFFF do
  begin
    C := Char(I);
    if (I >= $FF01) and (I <= $FF5E) or (Plain.IndexOf(C) >= 0) then
      Continue;
    if (LocaleCharsFromUnicode(CP, 0, @C, 1, @B, 1, nil, nil) = 1) and (B <> '?') then
      Result := Result + C + Char(Ord(B));
  end;
end;

const
  // lib\System.SysUtils.wasm.pas içindeki WasmSortSlot ile aynı bölümler
  SORT_RANGES: array[0..6, 0..1] of Word = (($01, $24F), ($300, $36F), ($1E00, $1EFF), ($2000, $206F),
    ($20A0, $20BF), ($2100, $214F), ($FB00, $FB06));

/// Windows'un dil sıralaması: her harf için iki sayı (bkz. WasmSortNext)
function SortTable(out Extra: string): string;
var
  R, C, N, I, P: Integer;
  Ch: Char;
  Key: array[0..63] of Byte;
  L: array[1..2] of TBytes;

  function Part(Index: Integer): Char;
  var
    D, W: Integer;
  begin
    D := 2;
    W := 2;
    if Index < Length(L[1]) then D := L[1][Index];
    if Index < Length(L[2]) then W := L[2][Index];
    Result := Char(D or W shl 8);
  end;

begin
  Result := '';
  Extra := '';
  for R := 0 to High(SORT_RANGES) do
    for C := SORT_RANGES[R, 0] to SORT_RANGES[R, 1] do
    begin
      Ch := Char(C);
      FillChar(Key, SizeOf(Key), 0);
      // $400: kullanıcının dili, LCMAP_SORTKEY
      LCMapString($400, $400, @Ch, 1, @Key, SizeOf(Key));
      N := 0;
      while Key[N * 2] > 1 do
        Inc(N);
      P := N * 2 + 1;
      for I := 1 to 2 do
      begin
        L[I] := nil;
        while Key[P] <> 1 do
        begin
          L[I] := L[I] + [Key[P]];
          Inc(P);
        end;
        Inc(P);
      end;
      while Key[P] = 1 do
        Inc(P);
      if N = 1 then
        Result := Result + Char(Key[0] shl 8 or Key[1]) + Part(0)
      else if N > 1 then
      begin
        Result := Result + #2 + Char(Length(Extra));
        Extra := Extra + Char(N);
        for I := 0 to N - 1 do
          Extra := Extra + Char(Key[I * 2] shl 8 or Key[I * 2 + 1]) + Part(I);
      end
      else if Key[P] <> 0 then
        Result := Result + #1 + Char(Key[P + 2] shl 8 or Key[P + 3])
      else if L[1] <> nil then
        Result := Result + #0 + Char(L[1][0])
      else
        Result := Result + #0#0;
    end;
end;

function LocaleName: string;
begin
  // $400: kullanıcının dili, $59 ve $5A: dilin ve ülkenin iki harfli adı
  Result := GetLocaleStr($400, $59, 'en') + '-' + GetLocaleStr($400, $5A, 'US');
end;

function LocaleSource: string;
var
  Extra: string;

  function Q(const S: string): string;
  var
    C: Char;
  begin
    Result := '';
    for C in S do
      Result := Result + '#' + IntToStr(Ord(C));
    if Result = '' then
      Result := '''''';
  end;

  function List(const A: array of string): string;
  var
    I: Integer;
  begin
    Result := '';
    for I := 0 to High(A) do
      Result := Result + IfThen(I > 0, ', ') + Q(A[I]);
    Result := '(' + Result + ')';
  end;

begin
  // $400: kullanıcının dili, $59: iki harfli adı
  Result := 'var WasmLanguage: string = ' + QuotedStr(GetLocaleStr($400, $59, 'en')) + ';' + sLineBreak +
    'const WasmACP = ' + IntToStr(DefaultSystemCodePage) + ';' + sLineBreak +
    'WasmAnsiPage = ' + Q(CodePageTable(DefaultSystemCodePage)) + ';' + sLineBreak +
    'WasmAsciiPage = ' + Q(CodePageTable(20127)) + ';' + sLineBreak +
    'WasmSort = ' + Q(SortTable(Extra)) + ';' + sLineBreak +
    'WasmSortExtra = ' + Q(Extra) + ';' + sLineBreak +
    'WasmLatinPage = ' + Q(CodePageTable(28591)) + ';' + sLineBreak +
    'var FormatSettings: TFormatSettings = (' +
    'CurrencyString: ' + Q(FormatSettings.CurrencyString) +
    '; CurrencyFormat: ' + IntToStr(FormatSettings.CurrencyFormat) +
    '; CurrencyDecimals: ' + IntToStr(FormatSettings.CurrencyDecimals) +
    '; DateSeparator: ' + Q(FormatSettings.DateSeparator) +
    '; TimeSeparator: ' + Q(FormatSettings.TimeSeparator) +
    '; ListSeparator: ' + Q(FormatSettings.ListSeparator) +
    '; ShortDateFormat: ' + Q(FormatSettings.ShortDateFormat) +
    '; LongDateFormat: ' + Q(FormatSettings.LongDateFormat) +
    '; TimeAMString: ' + Q(FormatSettings.TimeAMString) +
    '; TimePMString: ' + Q(FormatSettings.TimePMString) +
    '; ShortTimeFormat: ' + Q(FormatSettings.ShortTimeFormat) +
    '; LongTimeFormat: ' + Q(FormatSettings.LongTimeFormat) +
    '; ShortMonthNames: ' + List(FormatSettings.ShortMonthNames) +
    '; LongMonthNames: ' + List(FormatSettings.LongMonthNames) +
    '; ShortDayNames: ' + List(FormatSettings.ShortDayNames) +
    '; LongDayNames: ' + List(FormatSettings.LongDayNames) +
    '; ThousandSeparator: ' + Q(FormatSettings.ThousandSeparator) +
    '; DecimalSeparator: ' + Q(FormatSettings.DecimalSeparator) +
    '; TwoDigitYearCenturyWindow: ' + IntToStr(FormatSettings.TwoDigitYearCenturyWindow) +
    '; NegCurrFormat: ' + IntToStr(FormatSettings.NegCurrFormat) +
    '; NormalizedLocaleName: ' + Q(FormatSettings.NormalizedLocaleName) + ');';
end;

/// Derleyicinin lib klasöründeki Birim.wasm.pas, Delphi kaynağındaki işletim
/// sistemine bağlı fonksiyonların WASM karşılıklarını verir.
procedure TParser.LoadOverrides(U: TUnitFile);
var
  FileName: string;
  Lexer: TLexer;
  I: Integer;
begin
  FileName := TPath.Combine(FOpt.LibDir, U.Name + '.wasm.pas');
  if not U.IsLib or not TFile.Exists(FileName) then
    Exit;
  Lexer := TLexer.Create(FOpt.Defines, True, FLog);
  Lexer.HighUni := True;
  try
    FToks := Lexer.Run(FileName);
  finally
    Lexer.Free;
  end;
  FPos := 0;
  FOverride := True;
  try
    ParseSections(True);
    if Tok.Kind <> tkEOF then
      Err(Tok, 'unexpected "%s"', [Tok.Text]);
    if SameText(U.Name, 'System.SysUtils') then
    begin
      Lexer := TLexer.Create(FOpt.Defines, True, FLog);
      Lexer.HighUni := True;
      try
        FToks := Lexer.RunText('FormatSettings', LocaleSource);
      finally
        Lexer.Free;
      end;
      FPos := 0;
      ParseSections(True);
    end;
  finally
    FOverride := False;
  end;
  for I := 0 to U.Routines.Count - 1 do
    if U.Routines[I].BodyPos >= 0 then
      U.Routines[I].Overridden := True;
end;

const
  // Delphi'nin System.pas'ından olduğu gibi derlenenler
  DELPHI_TYPES: array[0..4] of string = ('TSingleRec', 'TDoubleRec', 'PSingleRec', 'PDoubleRec', 'coeffType');
  DELPHI_CONSTS: array[0..0] of string = ('ExpM1Iof64');
  DELPHI_ROUTINES: array[0..14] of string = ('Exp', 'ExpMinus1', 'pRemDouble', 'pCosDouble', 'pSinDouble',
    'Cos', 'Sin', 'Tangent', 'SineCosine', 'pLnXP1Double', 'Ln', 'LnXPlus1', 'internalArcTan', 'emu_PAtan',
    'ArcTan');

/// Sin, Exp, TDoubleRec... istenince Delphi kurulumundaki System.pas'tan alınır.
/// O dosyanın tamamı işletim sistemine bağlıdır; yalnızca yukarıda adı geçen
/// bildirimler, 64 bit Double için yazılmış Pascal halleriyle okunur.
function TParser.LoadDelphiSystem(const Key: string): Boolean;
var
  Lexer: TLexer;
  L, T: TTokens;
  Path, D: string;
  Q, Body, Last: Integer;
  SaveUnit: TUnitFile;
  SaveToks: TTokens;
  SavePos: Integer;
  SaveScope: TScope;
  SaveCur: TRoutine;
  SaveOver, InType: Boolean;
  N: TPair<string, TSym>;

  function IsTop(P: Integer; const Words: array of string): Boolean;
  begin
    Result := (L[P].Col = 1) and (L[P].Kind = tkKeyword) and MatchStr(L[P].Key, Words);
  end;

  function Word_(Kind: TTokKind; const Text: string; const At: TToken): TToken;
  begin
    Result := At;
    Result.Kind := Kind;
    Result.Text := Text;
    Result.Key := Text;
  end;

begin
  Result := False;
  if FDelphiSystem or (FSystem = nil) or not (MatchText(Key, DELPHI_TYPES) or MatchText(Key, DELPHI_CONSTS) or
     MatchText(Key, DELPHI_ROUTINES)) then
    Exit;
  FDelphiSystem := True;
  Path := '';
  for D in FOpt.DelphiSource do
    if TFile.Exists(TPath.Combine(D, 'System.pas')) then
      Path := TPath.Combine(D, 'System.pas');
  if Path = '' then
    Exit;
  Lexer := TLexer.Create(FOpt.Defines + ['ARITH_PUREPASCAL_EXT64'], False, FLog);
  try
    L := Lexer.Run(Path);
  finally
    Lexer.Free;
  end;
  T := TTokens.Create;
  InType := False;
  Q := 0;
  while Q < L.Count - 2 do
  begin
    Last := -1;
    if (L[Q].Kind = tkIdent) and (L[Q].Col <= 3) and (L[Q + 1].Key = '=') and MatchText(L[Q].Key, DELPHI_TYPES) then
    begin
      // İşaretçi ile gösterdiği record aynı type bölümünde kalmalı
      if not InType then
        T.Add(Word_(tkKeyword, 'type', L[Q]));
      InType := True;
      Last := Q;
      // record'un sonu, adıyla aynı hizadaki "end"
      if (L[Q + 2].Key = 'packed') or (L[Q + 2].Key = 'record') then
        while (Last < L.Count - 1) and not ((L[Last].Key = 'end') and (L[Last].Col = L[Q].Col)) do
          Inc(Last);
      while (Last < L.Count - 1) and (L[Last].Key <> ';') do
        Inc(Last);
    end
    else if (L[Q].Kind = tkIdent) and (L[Q].Col <= 3) and (L[Q + 1].Key = ':') and
       MatchText(L[Q].Key, DELPHI_CONSTS) then
    begin
      // Aynı const bölümünün kalanı da alınır
      T.Add(Word_(tkKeyword, 'const', L[Q]));
      InType := False;
      Last := Q;
      while (Last < L.Count - 2) and not ((L[Last + 1].Kind = tkKeyword) and (L[Last + 1].Col = 1)) do
        Inc(Last);
    end
    else if IsTop(Q, ['function', 'procedure']) and (MatchText(L[Q + 1].Key, DELPHI_ROUTINES) or
            MatchText(L[Q + 1].Key, DELPHI_TYPES)) or
            IsTop(Q, ['class']) and MatchText(L[Q + 2].Key, DELPHI_TYPES) then
    begin
      Body := Q + 1;
      while (Body < L.Count - 2) and not IsTop(Body, ['begin', 'asm', 'function', 'procedure', 'class', 'implementation']) do
        Inc(Body);
      // Gövdesi yoksa yalnızca başlıktır
      if IsTop(Body, ['begin']) then
      begin
        while (Body < L.Count - 2) and not IsTop(Body, ['end']) do
          Inc(Body);
        Last := Body + 1;
        InType := False;
      end;
    end;
    if Last < 0 then
      Inc(Q)
    else
      while Q <= Last do
      begin
        // Exp'in Pascal hali 64 bit Windows'ta kullanılmıyor ve eksi X'te yanlış:
        // Ind eksi olabildiği halde UInt64 tanımlı. Ind * C1of64 -> Int64(Ind) * C1of64
        if (L[Q].Key = 'ind') and (L[Q + 1].Key = '*') then
        begin
          T.Add(Word_(tkIdent, 'int64', L[Q]));
          T.Add(Word_(tkSym, '(', L[Q]));
          T.Add(L[Q]);
          T.Add(Word_(tkSym, ')', L[Q]));
        end
        else
          T.Add(L[Q]);
        Inc(Q);
      end;
  end;
  T.Add(L[L.Count - 1]);
  SaveUnit := FUnit; SaveToks := FToks; SavePos := FPos; SaveScope := FScope; SaveCur := FCur;
  SaveOver := FOverride;
  try
    FUnit := FSystem;
    FScope := nil;
    FCur := nil;
    FOverride := False;
    ParseImplementation(FSystem);
    FToks := T;
    FPos := 0;
    ParseSections(True);
    if Tok.Kind <> tkEOF then
      Err(Tok, 'unexpected "%s"', [Tok.Text]);
    for N in FSystem.Impl do
      if not FSystem.Intf.ContainsKey(N.Key) and (MatchText(N.Key, DELPHI_TYPES) or
         MatchText(N.Key, DELPHI_ROUTINES)) then
        FSystem.Intf.Add(N.Key, N.Value);
  finally
    FUnit := SaveUnit; FToks := SaveToks; FPos := SavePos; FScope := SaveScope; FCur := SaveCur;
    FOverride := SaveOver;
  end;
  Result := True;
end;

/// Başlığı başka işletim sistemleri için yazılmış, sahipsiz kalan gövdeyi geçer
function TParser.OrphanBody: Boolean;
var
  Start: Integer;
begin
  Start := FPos;
  Result := TrySkipBody and not IsSym('.') and (Tok.Kind <> tkEOF);
  if not Result then
    FPos := Start;
end;

procedure TParser.ParseImplementation(U: TUnitFile);
var
  SaveUnit: TUnitFile;
  SaveToks: TTokens;
  SavePos: Integer;
  SaveScope: TScope;
  SaveCur: TRoutine;
begin
  if U.State <> usReady then
    Exit;
  U.State := usImplementation;
  SaveUnit := FUnit; SaveToks := FToks; SavePos := FPos; SaveScope := FScope; SaveCur := FCur;
  try
    FUnit := U;
    FScope := nil;
    FCur := nil;
    LoadOverrides(U);
    FToks := U.Tokens;
    FPos := U.ImplPos;
    Next;
    if IsKw('uses') then
      ParseUses(U.UsesImpl);
    ParseSections(True);
    // Kütüphane: başlığı yalnızca Windows/Linux için yazılmış sahipsiz gövdeler
    while U.IsLib and IsKw('begin') do
    begin
      if EmptyBegin then
        Next
      else if not OrphanBody then
        Break;
      ParseSections(True);
    end;
    // Derleyiciyi geliştirirken: kütüphane dosyası nerede yarım kaldı
    if U.IsLib and (GetEnvironmentVariable('DELPHIWASM_TESHIS') <> '') and not
       MatchStr(Tok.Key, ['initialization', 'finalization', 'end']) then
      WriteLn('incomplete: ', U.Name, '(', Tok.Line, ') ', Tok.Text);
    // Başlangıç kodu: kütüphane birimlerinde çalıştırılmaz (bkz. VarExpr)
    if IsKw('initialization') or IsKw('begin') then
    begin
      U.Init := TRoutine.Create(U.Name + '.initialization', U);
      U.Init.Tok := Tok;
      U.Init.Src := FToks;
      U.Init.BodyPos := FPos;
    end;
    U.State := usDone;
  finally
    FUnit := SaveUnit; FToks := SaveToks; FPos := SavePos; FScope := SaveScope; FCur := SaveCur;
  end;
end;

{ --- bildirim atlama --- }

procedure TParser.SkipHints;
begin
  while True do
  begin
    if MatchStr(Tok.Key, ['platform', 'experimental']) or IsKw('library') then
      Next
    else if IsWord('deprecated') then
    begin
      Next;
      if Tok.Kind = tkStr then
        Next;
    end
    else
      Break;
  end;
end;

/// Çözümlenemeyen bildirimin sonundaki ";" işaretine kadar geçer.
procedure TParser.SkipDecl;
var
  Depth, Paren: Integer;
  Prev, K, N: string;
  Opens: Boolean;
  Q: Integer;
begin
  Depth := 0;
  Paren := 0;
  Prev := '';
  while Tok.Kind <> tkEOF do
  begin
    K := Tok.Key;
    if Tok.Kind = tkKeyword then
    begin
      N := PeekKey;
      Opens := False;
      if K = 'record' then
        Opens := not MatchStr(N, ['>', ',', ';', ')']) or (N = ';') and (Prev = '=')
      else if (K = 'class') or (K = 'interface') or (K = 'object') or (K = 'dispinterface') then
        if (Prev = '=') or (Prev = 'packed') then
        begin
          Opens := (N <> ';') and (N <> 'of');
          if N = '(' then
          begin
            // class(TAta); gövdesiz bildirimdir
            Q := FPos + 1;
            while (Q < FToks.Count - 1) and (FToks.List[Q].Key <> ')') do
              Inc(Q);
            Opens := FToks.List[Q + 1].Key <> ';';
          end;
        end;
      if Opens then
        Inc(Depth)
      else if (K = 'end') and (Depth > 0) then
        Dec(Depth)
      else if (Depth = 0) and (Paren <= 0) and MatchStr(K, ['implementation', 'begin']) then
        Exit
      // "MAX_PATH =" işletim sistemi dalları atlanınca değersiz kalır; sonraki bölüm yutulmasın
      else if (Depth = 0) and (Paren <= 0) and (Prev <> '') and (Tok.Col = 1) and not MatchStr(Prev, ['=', ':']) and
              MatchStr(K, ['var', 'const', 'type', 'threadvar', 'resourcestring', 'function', 'procedure']) then
        Exit
      else if (Depth = 0) and (Paren <= 0) and (Prev = '=') and (Tok.Col = 1) and
              MatchStr(K, ['var', 'const', 'type', 'threadvar', 'resourcestring']) then
        Exit;
    end
    else if Tok.Kind = tkSym then
    begin
      if (K = '(') or (K = '[') then
        Inc(Paren)
      else if (K = ')') or (K = ']') then
        Dec(Paren)
      else if (K = ';') and (Depth = 0) and (Paren <= 0) then
      begin
        Next;
        Exit;
      end;
    end;
    Prev := K;
    Next;
  end;
end;

function TParser.IsVisibility: Boolean;
begin
  Result := (Tok.Kind = tkIdent) and
    MatchStr(Tok.Key, ['public', 'private', 'protected', 'published', 'strict']) and
    not MatchStr(PeekKey, [',', ':', '=']);
end;

/// Kayıt içindeki metot veya özellik bildirimini yönergeleriyle birlikte geçer.
procedure TParser.SkipMember;
var
  Paren: Integer;
begin
  repeat
    Paren := 0;
    while (Tok.Kind <> tkEOF) and not (IsSym(';') and (Paren = 0)) do
    begin
      if IsSym('(') or IsSym('[') then
        Inc(Paren)
      else if IsSym(')') or IsSym(']') then
        Dec(Paren);
      Next;
    end;
    Next;
  until not ((Tok.Kind = tkIdent) and MatchStr(Tok.Key, ['overload', 'static', 'inline', 'platform',
    'deprecated', 'cdecl', 'stdcall', 'default', 'experimental', 'noreturn']) and
    not MatchStr(PeekKey, [',', ':', '='])) and not IsKw('inline');
end;

/// Fonksiyon gövdesini (yerel bildirimler dahil) çözümlemeden geçer.
procedure TParser.SkipBody;
var
  Start: TToken;
  Depth: Integer;
  K, Prev: string;

  procedure SkipLocalRecord;
  var
    D: Integer;
  begin
    D := 0;
    repeat
      if IsKw('record') then
        Inc(D)
      else if IsKw('end') then
        Dec(D);
      Next;
    until (D = 0) or (Tok.Kind = tkEOF);
  end;

begin
  Start := Tok;
  // Bildirim bölümü
  Prev := ';';
  while Tok.Kind <> tkEOF do
  begin
    K := Tok.Key;
    if IsKw('begin') or IsKw('asm') then
      Break;
    // Kütüphanede satır başındaki fonksiyon iç içe değildir: öncekinin
    // yalnızca işletim sistemine özel gövdesi vardır
    if IsKw('initialization') or IsKw('finalization') or FUnit.IsLib and (Tok.Col = 1) and
       (IsKw('procedure') or IsKw('function') or IsKw('class') or IsKw('constructor') or
        IsKw('destructor')) then
      Err(Start, 'this function has no body');
    if IsKw('record') and MatchStr(Prev, ['=', 'packed', ':', 'of']) then
    begin
      SkipLocalRecord;
      Prev := 'end';
      Continue;
    end;
    if (IsKw('procedure') or IsKw('function')) and
       not MatchStr(Prev, ['=', ':', 'to', 'of', ',', '(']) then
    begin
      // iç içe fonksiyon: başlık, sonra kendi gövdesi
      SkipDecl;
      if IsWord('forward') then
        SkipDecl
      else
      begin
        while MatchStr(Tok.Key, ['inline', 'overload', 'stdcall', 'cdecl', 'register', 'pascal', 'local']) do
          SkipDecl;
        SkipBody;
      end;
      Prev := ';';
      Continue;
    end;
    Prev := K;
    Next;
  end;
  // Deyim bölümü
  Depth := 0;
  while Tok.Kind <> tkEOF do
  begin
    if Tok.Kind = tkKeyword then
    begin
      K := Tok.Key;
      if (FPos > 0) and (FToks.List[FPos - 1].Key = '@') then
        // asm etiketi: @@end
      else if MatchStr(K, ['begin', 'case', 'try', 'asm']) then
        Inc(Depth)
      else if K = 'end' then
      begin
        Dec(Depth);
        if Depth = 0 then
        begin
          Next;
          ExpectSym(';');
          Exit;
        end;
      end;
    end;
    Next;
  end;
  Err(Start, 'the "end;" of the function starting on this line was not found');
end;

/// "begin"den sonrası yalnızca Windows/Linux için yazılmış: hemen yeni bir fonksiyon başlıyor
function TParser.EmptyBegin: Boolean;
begin
  Result := MatchStr(PeekKey, ['class', 'function', 'procedure', 'constructor', 'destructor']);
end;

/// Kütüphanede yalnızca Windows/Linux gövdesi olan fonksiyonun başlığı boşta
/// kalır; o durumda False döner ve başlığın hemen sonrasında durur.
function TParser.TrySkipBody: Boolean;
var
  Start: Integer;
begin
  if FUnit.IsLib and IsKw('begin') and EmptyBegin then
    Exit(False);
  Start := FPos;
  Result := True;
  try
    SkipBody;
  except
    on ECompile do
    begin
      if not FUnit.IsLib then
        raise;
      FPos := Start;
      Result := False;
    end;
  end;
end;

/// Proc'u çalıştırır; hata olursa bildirimi atlar ve adları işaretler.
function TParser.Guard(const Names: TArray<TToken>; const Proc: TProc): Boolean;
var
  Start: Integer;
  T: TToken;
begin
  Start := FPos;
  Result := True;
  try
    Proc();
  except
    on E: ECompile do
    begin
      Result := False;
      if FOverride then
        raise;
      if not FUnit.IsLib then
        Report(E);
      for T in Names do
        DeclareUnsupported(T, E.Message);
      FPos := Start;
      SkipDecl;
    end;
  end;
end;

{ --- bildirim bölümleri --- }

procedure TParser.ParseSections(Impl: Boolean);
var
  T: TToken;
begin
  while True do
  begin
    T := Tok;
    if not (IsSym('[') or IsKw('procedure') or IsKw('function') or IsKw('class')) then
      NoJs;
    if IsKw('const') or IsKw('resourcestring') then
      ParseConstSection
    else if IsKw('type') then
      ParseTypeSection
    else if IsKw('var') or IsKw('threadvar') then
      ParseVarSection
    else if IsKw('procedure') or IsKw('function') or IsKw('class') or
            IsKw('constructor') or IsKw('destructor') then
      ParseRoutine(Impl)
    else if IsKw('exports') then
      ParseExports
    else if IsSym('[') then
      ParseAttributes
    else if IsKw('label') then
    begin
      // Birim düzeyindeki etiket hiçbir yerde kullanılamaz
      while not IsSym(';') and (Tok.Kind <> tkEOF) do
        Next;
      Next;
    end
    else
      Break;
  end;
end;

procedure TParser.ParseConstSection;
var
  NameTok: TToken;
begin
  Next;
  while (Tok.Kind = tkIdent) and not IsVisibility do
  begin
    NameTok := Tok;
    Guard([NameTok],
      procedure
      var
        S: TSym;
        T: TType;
        E: TExpr;
        Buf: TBytes;
      begin
        Next;
        if AcceptSym(':') then
        begin
          T := ParseType('');
          ExpectSym('=');
          S := TSym.Create(skVar, NameTok.Text, T);
          S.ReadOnly := True;
          SetLength(Buf, T.Size);
          FFixups := nil;
          ParseInit(T, Buf, 0);
          S.InitData := Buf;
          S.Fixups := FFixups;
        end
        else
        begin
          ExpectSym('=');
          E := ConstExpr;
          S := TSym.Create(skConst, NameTok.Text, E.Typ);
          S.Val := E.Val;
        end;
        SkipHints;
        ExpectSym(';');
        Declare(S, NameTok);
      end);
  end;
end;

procedure TParser.ParseTypeSection;
var
  NameTok: TToken;
begin
  Next;
  while (Tok.Kind = tkIdent) and not IsVisibility or IsSym('[') do
  begin
    if IsSym('[') then
    begin
      ParseAttributes;
      Continue;
    end;
    NoJs;
    NameTok := Tok;
    Guard([NameTok],
      procedure
      var
        T, Outer: TType;
        Strong, OwnArr: Boolean;
      begin
        Next;
        Outer := nil;
        if FScope <> nil then
          Outer := FScope.OfType;
        if IsSym('<') then
        begin
          DeclareGeneric(NameTok, False, False, False, Outer);
          Exit;
        end;
        ExpectSym('=');
        Strong := AcceptKw('type');
        OwnArr := IsKw('array') and (PeekKey = 'of');
        T := ParseType(NameTok.Text);
        // TDizi = array of Byte, TArray<Byte> ile aynı düzendedir ama ayrı bir türdür
        if (T.Kind = tyDynArray) and (T.Name = '') and (T.Canon = nil) and OwnArr then
        begin
          T := Distinct(T, NameTok.Text);
          T.Elem := T.Canon.Elem;
          T.Index := tInteger;
          T.Outer := Outer;
        end;
        if Strong and (T.Kind in [tyInt, tyFloat, tyCurrency, tyString]) and (T.Name <> NameTok.Text) then
          T := Distinct(T, NameTok.Text);
        if (T.Members <> nil) and (T.Outer = nil) and (T <> Outer) and SameText(T.Name, NameTok.Text) and
           (T.UnitFile = FUnit) then
          T.Outer := Outer;
        if (T.UnitFile = nil) and (T.Name = NameTok.Text) and (T.Members = nil) then
        begin
          T.UnitFile := FUnit;
          T.Outer := Outer;
        end;
        SkipHints;
        ExpectSym(';');
        if (T.DeclLine = 0) and SameText(T.Name, NameTok.Text) then
        begin
          T.DeclFile := NameTok.FileName;
          T.DeclLine := NameTok.Line;
        end;
        Declare(TSym.Create(skType, NameTok.Text, T), NameTok);
      end);
  end;
  ResolvePending;
end;

procedure TParser.ResolvePending;
var
  I: Integer;
  S: TSym;
begin
  for I := FPending.Count - 1 downto 0 do
  begin
    S := Lookup(FPending[I].Value.Key);
    if (S <> nil) and (S.Kind = skType) then
      FPending[I].Key.Elem := S.Typ
    else if not FUnit.IsLib then
      if S = nil then
        Err(FPending[I].Value, 'undeclared type: "%s"', [FPending[I].Value.Text]);
  end;
  FPending.Clear;
end;

procedure TParser.ParseVarSection;
var
  Names: TArray<TToken>;
  Q: Integer;
begin
  Next;
  while True do
  begin
    // [Unsafe], [Volatile] gibi nitelikler; ardından bir ad gelmiyorsa bölüm bitmiştir
    while IsSym('[') do
      ParseAttributes;
    if (Tok.Kind <> tkIdent) or IsVisibility then
      Break;
    NoJs;
    Names := [];
    Q := FPos;
    while (FToks.List[Q].Kind = tkIdent) do
    begin
      Names := Names + [FToks.List[Q]];
      Inc(Q);
      if FToks.List[Q].Key <> ',' then
        Break;
      Inc(Q);
    end;
    Guard(Names,
      procedure
      var
        N: TToken;
        T: TType;
        S: TSym;
        Buf: TBytes;
      begin
        FPos := Q;
        ExpectSym(':');
        T := ParseType('');
        SkipHints;
        Buf := nil;
        if IsWord('absolute') then
          NotYet(Tok, 'absolute', 4);
        if AcceptSym('=') then
        begin
          if FCur <> nil then
            Err(Tok, 'a local variable cannot be initialized in its declaration');
          SetLength(Buf, T.Size);
          FFixups := nil;
          ParseInit(T, Buf, 0);
          SkipHints;
        end;
        ExpectSym(';');
        for N in Names do
        begin
          S := TSym.Create(skVar, N.Text, T);
          S.InitData := Buf;
          if Buf <> nil then
            S.Fixups := FFixups;
          S.Owner := FCur;
          if FCur <> nil then
            FCur.Locals.Add(S)
          else if FScope <> nil then
            S.Cls := FScope.OfType;
          Declare(S, N);
        end;
      end);
  end;
end;

/// Toks[I] bir [JSExport] (OnlyExport değilse [JSImport] da) niteliğinin adı mı
function TParser.IsJsAttr(const Toks: TTokens; I: Integer; OnlyExport: Boolean): Boolean;
begin
  Result := (I > 0) and (I < Toks.Count - 1) and (Toks.List[I].Kind = tkIdent) and
    (MatchStr(Toks.List[I].Key, ['jsexport', 'jsexportattribute']) or
     not OnlyExport and MatchStr(Toks.List[I].Key, ['jsimport', 'jsimportattribute'])) and
    MatchStr(Toks.List[I - 1].Key, ['[', ',', '.']) and MatchStr(Toks.List[I + 1].Key, [']', ',', '(']);
end;

/// [Ad, Ad(değerler)]: JSExport ve JSImport alınır, ötekilerin WASM'da anlamı yoktur
procedure TParser.ParseAttributes;
var
  Paren: Integer;
  At: TToken;
  Module: string;

  /// Wasm.Objects.Keep, Wasm.Method.Async
  function Flag: Boolean;
  var
    First: TToken;
    Key: string;
  begin
    First := Tok;
    Result := IsWord('wasm') and (PeekKey = '.') or IsWord('wasmbuilder') and (PeekKey = '.');
    if not Result then
      Exit;
    Key := '';
    while Tok.Kind in [tkIdent, tkKeyword] do
    begin
      Key := Key + '.' + Tok.Key;
      Next;
      if not AcceptSym('.') then
        Break;
    end;
    Key := Key.Replace('.wasmbuilder.javascript', '');
    if (Key = '.wasm.objects.keep') and (FJs.Kind = jsExport) then
      FJs.Keep := True
    else if (Key = '.wasm.method.async') and (FJs.Kind = jsImport) then
    begin
      FJs.Async := True;
      FHasAsync := True;
    end
    else if not ((Key = '.wasm.objects.free') and (FJs.Kind = jsExport) or
       (Key = '.wasm.method.sync') and (FJs.Kind = jsImport)) then
      Err(First, '"%s" cannot be used here', [Key.Substring(1)]);
  end;

  function TextArg(out S: string): Boolean;
  var
    E: TExpr;
  begin
    Result := not IsSym(')');
    if not Result then
      Exit;
    E := ConstExpr;
    if not (E.Typ.Kind in [tyStr, tyString]) then
      Err(E.Tok, 'the JavaScript name must be a string');
    S := E.Val.S;
    if S.Trim = '' then
      Err(E.Tok, 'the JavaScript name cannot be empty');
  end;

begin
  Next;
  while not IsSym(']') and (Tok.Kind <> tkEOF) do
    if IsSym(',') or IsSym('.') then
      Next
    else if not FUnit.IsLib and IsJsAttr(FToks, FPos, False) then
    begin
      if FJs.Kind <> jsNone then
        Err(Tok, 'a function can have only one JSExport or JSImport');
      FJs.Tok := Tok;
      if Tok.Key.StartsWith('jsexport') then
        FJs.Kind := jsExport
      else
        FJs.Kind := jsImport;
      Next;
      if AcceptSym('(') then
      begin
        if not Flag and TextArg(FJs.Name) and AcceptSym(',') and not Flag then
        begin
          At := Tok;
          if FJs.Kind = jsExport then
            Err(At, 'JSExport takes one name');
          if TextArg(Module) then
            Err(At, 'JSImport takes one name; write the module in front of it: [JSImport(''%s.%s'')]',
              [Module, FJs.Name]);
        end;
        ExpectSym(')');
      end;
    end
    else
    begin
      Paren := 0;
      repeat
        if IsSym('(') or IsSym('[') then
          Inc(Paren)
        else if IsSym(')') or IsSym(']') then
          Dec(Paren);
        Next;
      until (Tok.Kind = tkEOF) or (Paren <= 0) and (IsSym(',') or IsSym(']') or IsSym('.'));
    end;
  Next;
end;

function TParser.TakeJs: TJsAttr;
begin
  Result := FJs;
  FJs := Default(TJsAttr);
end;

/// Nitelik fonksiyon olmayan bir şeyin önünde kaldıysa hata
procedure TParser.NoJs;
var
  Js: TJsAttr;
begin
  if FJs.Kind = jsNone then
    Exit;
  Js := TakeJs;
  Report(ECompile.CreateAt(Js.Tok.FileName, Js.Tok.Line, Js.Tok.Col,
    Format('[%s] can only be placed directly before a function', [Js.Tok.Text])));
end;

procedure TParser.ApplyJs(const Js: TJsAttr; R: TRoutine);
const
  GLOBAL_ = 'globalThis.';
begin
  if Js.Kind = jsNone then
    Exit;
  if (R.Cls <> nil) and ((R.Cls.Kind = tyIntf) or not R.Static or (R.Kind <> rkProc) or
     R.Name.Contains('$')) then
    Err(Js.Tok, 'inside a class, [%s] can only be used on "class function ... static" and "class procedure ... static" ' +
      'methods', [Js.Tok.Text]);
  if Js.Kind = jsExport then
  begin
    R.KeepObjects := Js.Keep;
    AddExport(R, IfThen(Js.Name <> '', Js.Name, R.Name), Js.Tok);
    Exit;
  end;
  R.JsImport := True;
  R.Async := Js.Async;
  R.ExtModule := 'globalThis';
  R.ExtName := IfThen(Js.Name <> '', Js.Name, R.Name);
  if R.ExtName.StartsWith(GLOBAL_) then
    R.ExtName := R.ExtName.Substring(Length(GLOBAL_));
end;

/// Tür JavaScript'e çevrilebiliyor mu. Sınıfın çevrilemeyen özelliği (olay, TObject...)
/// hata vermez, uyarıyla atlanır; fonksiyonun kendi türünde hatayı TCodeGen.WebType verir
function TParser.CanWeb(T: TType): Boolean;
var
  F: TSym;
begin
  case T.Kind of
    tyInt, tyFloat, tyBool, tyChar, tyEnum, tyCurrency, tyString:
      Result := True;
    tySet:
      Result := T.IsScalar;
    tyArray, tyDynArray:
      Result := CanWeb(T.Elem);
    tyRecord:
      begin
        Result := T.Vari = 0;
        if PropRecord(T) then
          Exit; // çevrilemeyen özelliği WebClass atlar
        if FWebSeen.Contains(T) then
          Exit; // kendi dizisini içeren kayıt
        FWebSeen.Add(T);
        for F in T.Fields do
          Result := Result and CanWeb(F.Typ);
        FWebSeen.Remove(T);
      end;
    tyClass, tyIntf:
      Result := (T.UnitFile <> nil) and not T.UnitFile.IsLib or (ListElem(T) <> nil) or IsStream(T);
  else
    Result := False;
  end;
end;

function TParser.PropRecord(T: TType): Boolean;
var
  S: TSym;
  N: Integer;
begin
  Result := False;
  if (T.Kind <> tyRecord) or T.IsHelper or (T.UnitFile = nil) or T.UnitFile.IsLib then
    Exit;
  N := 0;
  if T.Shown <> nil then
    for S in T.Shown do
      if S.Kind = skField then
        Inc(N)
      else
        Exit(True);
  Result := N <> T.Fields.Count;
end;

/// TList<T>, TObjectList<T> ve TStrings (ve onlardan türeyenler): elemanın türü
function TParser.ListElem(T: TType): TType;
begin
  Result := nil;
  if T.Kind <> tyClass then
    Exit;
  while T <> nil do
  begin
    if T.UnitFile <> nil then
      if (T.Gen <> nil) and (T.Gen.Name = 'TList') and SameText(T.UnitFile.Name, 'System.Generics.Collections') then
      begin
        if CanWeb(T.GenArgs[0]) then
          Result := T.GenArgs[0];
        Exit;
      end
      else if (T.Name = 'TStrings') and SameText(T.UnitFile.Name, 'System.Classes') then
        Exit(tString);
    T := T.Parent;
  end;
end;

/// TStream ve ondan türeyenler
function TParser.IsStream(T: TType): Boolean;
begin
  if T.Kind = tyClass then
    while T <> nil do
    begin
      if (T.Name = 'TStream') and (T.UnitFile <> nil) and SameText(T.UnitFile.Name, 'System.Classes') then
        Exit(True);
      T := T.Parent;
    end;
  Result := False;
end;

/// Parametresiz çağrılabilen Create. Yoksa Why nedenini söyler
function TParser.CanCreate(T: TType; out Why: string): Boolean;
var
  X: TType;
  S: TSym;
  R: TRoutine;
  P: TSym;
  Over, Fits: Boolean;
begin
  Why := '';
  X := T;
  while X <> nil do
  begin
    if (X.Members <> nil) and X.Members.TryGetValue('create', S) and (S.Kind = skRoutine) then
    begin
      Over := False;
      for R in S.Routines do
      begin
        Over := Over or R.Overload;
        Fits := R.Kind = rkCtor;
        for P in R.Visible do
          Fits := Fits and (P.Default <> nil);
        if Fits then
          Exit(True);
      end;
      if not Over then
        Break;
    end;
    X := X.Parent;
  end;
  Why := Format('%s has no constructor "Create" without parameters', [T.Title]);
  Result := False;
end;

/// Sınıfın görünen özelliklerini bir kayda okuyan ve oradan yazan fonksiyonlar. Pascal
/// olarak üretilip derlenir; getter, setter ve virtual metotlar böylece kendiliğinden çalışır.
/// Özellikli kayıt (PropRecord) da böyle kopyalanır; V adresiyle (var) gelir, _New yoktur.
function TParser.WebClass(T: TType): TWebClass;
var
  U: TUnitFile;
  St: TState;
  Lexer: TLexer;
  X, C, Make: TType;
  S, Old: TSym;
  I: Integer;
  Elem: TType;
  Fields, Reads, Writes, Text, N, Pass: string;
  Chain: TArray<TType>;
  Cands: TArray<TType>;

  procedure Alias(const Name: string; Typ: TType);
  var
    A: TSym;
  begin
    A := TSym.Create(skType, Name, Typ);
    A.UnitFile := U;
    U.Impl.AddOrSetValue(LowerCase(Name), A);
  end;

  procedure Skipped(const Name: string; Typ: TType);
  begin
    FLog(Format('%s(%d,%d): warning DW104: %s.%s is not copied to JavaScript; type %s cannot be converted',
      [T.Tok.FileName, T.Tok.Line, T.Tok.Col, T.Title, Name, Typ.Title]));
  end;

begin
  Result := Default(TWebClass);
  Make := T;
  if T.Kind = tyRecord then
    Make := nil;
  Elem := ListElem(T);
  Result.IsList := Elem <> nil;
  Result.IsStream := IsStream(T);
  if Result.IsStream then
  begin
    if T.Name = 'TStream' then
      Make := T.UnitFile.Intf['tmemorystream'].Typ;
  end
  else if Result.IsList then
  begin
    Result.Props := [TSym.Create(skProperty, 'Items', DynOf(Elem))];
    Fields := 'F0: _T0;';
    if MemberSym(T, 'tostringarray') <> nil then
    begin
      Reads := 'R.F0 := V.ToStringArray;';
      Writes := '0: begin V.Clear; V.AddStrings(R.F0); end;';
      if T.Name = 'TStrings' then
        Make := T.UnitFile.Intf['tstringlist'].Typ;
    end
    else
    begin
      Reads := 'R.F0 := V.ToArray;';
      Writes := '0: begin V.Clear; V.AddRange(R.F0); end;';
    end;
  end
  else
  begin
    // Atanınkiler önce; yeniden bildirilen özellik atasının yerine geçer
    Chain := [];
    X := T;
    while X <> nil do
    begin
      Chain := [X] + Chain;
      X := X.Parent;
    end;
    for X in Chain do
      if X.Shown <> nil then
        for S in X.Shown do
        begin
          if S.Indexed then
            Continue;
          I := High(Result.Props);
          while (I >= 0) and not SameText(Result.Props[I].Name, S.Name) do
            Dec(I);
          if I >= 0 then
            Result.Props[I] := S
          else
            Result.Props := Result.Props + [S];
        end;
    for I := High(Result.Props) downto 0 do
      if not CanWeb(Result.Props[I].Typ) then
      begin
        Skipped(Result.Props[I].Name, Result.Props[I].Typ);
        Delete(Result.Props, I, 1);
      end;
    for I := 0 to High(Result.Props) do
    begin
      S := Result.Props[I];
      N := I.ToString;
      Fields := Fields + 'F' + N + ': _T' + N + ';' + sLineBreak;
      if (S.Kind = skField) or (S.Getter <> nil) then
        Reads := Reads + 'R.F' + N + ' := V.&' + S.Name + ';' + sLineBreak;
      if (S.Kind = skField) or (S.Setter <> nil) then
        Writes := Writes + N + ': V.&' + S.Name + ' := R.F' + N + ';' + sLineBreak;
    end;
  end;
  if T.Kind = tyIntf then
  begin
    // Interface'i uygulayan sınıf; birbirinden türeyenlerin atası alınır
    Cands := [];
    for U in FUserUnits do
      for C in U.Classes do
        if (C.Impls <> nil) and (ImplOf(C, T) >= 0) and ((C.Parent.Impls = nil) or (ImplOf(C.Parent, T) < 0)) then
          Cands := Cands + [C];
    Make := nil;
    if Length(Cands) = 1 then
      Make := Cands[0]
    else if Cands = nil then
      Result.Why := Format('no class implements %s', [T.Title])
    else
      Result.Why := Format('more than one class implements %s (%s, %s)', [T.Title, Cands[0].Title, Cands[1].Title]);
  end;
  if T.Kind = tyRecord then
    Pass := 'var V: _C'
  else
    Pass := 'V: _C';
  if Make <> nil then
    if not CanCreate(Make, Result.Why) then
      Make := nil;
  U := TUnitFile.Create('WasmBuilder.Web', '', False);
  U.State := usDone;
  Alias('_C', T);
  for I := 0 to High(Result.Props) do
    Alias('_T' + I.ToString, Result.Props[I].Typ);
  if Result.IsStream then
    // Yükleyici baytları parça parça taşır (readStream, fillStream). _Get: P nil ise boyut,
    // değilse Ofs'tan N bayt; akışın yeri değişmez. _Set: P nil ise boyutu N yapıp
    // (N -1 ise boyuta dokunmadan) başa döner
    Text := 'function _Get(V: _C; P: Pointer; N: Integer; Ofs: Double): Double; var Old: Int64; begin ' +
      'if P = nil then Exit(V.Size); Old := V.Position; V.Position := Trunc(Ofs); ' +
      'try V.ReadBuffer(P^, N); finally V.Position := Old; end; Result := N; end;' + sLineBreak +
      'procedure _Set(V: _C; P: Pointer; N: Integer); begin if P <> nil then V.WriteBuffer(P^, N) ' +
      'else begin if N >= 0 then V.Size := N; V.Position := 0; end; end;' + sLineBreak
  else
    Text := 'type _J = record' + sLineBreak + Fields + 'end;' + sLineBreak +
      'procedure _Get(' + Pass + '; var R: _J); begin' + sLineBreak + Reads + 'end;' + sLineBreak;
  if not Result.IsStream and (Writes <> '') then
    Text := Text + 'procedure _Set(' + Pass + '; const R: _J; I: Integer); begin case I of' + sLineBreak + Writes +
      'end; end;' + sLineBreak;
  if Make <> nil then
  begin
    Alias('_M', Make);
    Text := Text + 'function _New: _C; begin Result := _M.Create; end;' + sLineBreak;
  end;
  St := SaveState;
  try
    FUnit := U;
    FScope := nil;
    FCur := nil;
    Lexer := TLexer.Create(FOpt.Defines, False, FLog);
    try
      FToks := Lexer.RunText(T.Title, Text);
    finally
      Lexer.Free;
    end;
    FPos := 0;
    ParseSections(True);
  finally
    RestoreState(St);
  end;
  if not Result.IsStream then
  begin
    Result.Rec := U.Impl['_j'].Typ;
    Result.Rec.Name := '';
  end;
  Result.Getter := U.Impl['_get'].Routines[0];
  if U.Impl.TryGetValue('_set', Old) then
    Result.Setter := Old.Routines[0];
  if Make <> nil then
    Result.Maker := U.Impl['_new'].Routines[0];
end;

procedure TParser.AddExport(R: TRoutine; const Name: string; const T: TToken);
var
  Item: TExportItem;
  P: TSym;
begin
  for P in R.Params do
    if P.Mode in [pmVar, pmOut] then
      Err(T, '"%s" cannot be exported: parameter "%s" is var/out. Return the value as the result',
        [R.Name, P.Name])
    else if (P.Typ.Kind = tySet) and not P.Typ.IsScalar then
      Err(T, '"%s" cannot be exported: parameter "%s" is a large set', [R.Name, P.Name])
    else if P.Typ.Kind = tyOpenArray then
      Err(T, '"%s" cannot be exported: parameter "%s" is array of %s. Use TArray<%2:s> instead',
        [R.Name, P.Name, P.Typ.Elem.Title]);
  if Name.StartsWith('$') or (Name = 'memory') or (Name = '_initialize') then
    Err(T, 'the name "%s" is reserved for the loader; choose another name', [Name]);
  for Item in FExports do
    if Item.Name = Name then
      Err(T, 'more than one function is exported as "%s"; give one of them its own name: [JSExport(''name'')]', [Name]);
  Item.Routine := R;
  Item.Name := Name;
  R.Exported := True;
  FExports.Add(Item);
end;

procedure TParser.ParseExports;
var
  S: TSym;
  T, At: TToken;
  Name: string;
begin
  Next;
  repeat
    T := Tok;
    try
      S := ParseSymRef;
      if S.Kind <> skRoutine then
        Err(T, '"%s" is not a function', [T.Text]);
      if S.Routines.Count > 1 then
        Err(T, '"%s" is overloaded; write a separately named function to export it', [T.Text]);
      Name := T.Text;
      At := T;
      if IsWord('index') then
      begin
        Next;
        ConstExpr;
      end;
      if IsWord('name') then
      begin
        Next;
        Name := Tok.Text;
        At := Tok;
        if Tok.Kind <> tkStr then
          Err(Tok, 'the exported name must be a string');
        Next;
      end;
      AddExport(S.Routines[0], Name, At);
    except
      on E: ECompile do
      begin
        Report(E);
        while not (IsSym(',') or IsSym(';')) and (Tok.Kind <> tkEOF) do
          Next;
      end;
    end;
  until not AcceptSym(',');
  ExpectSym(';');
end;

procedure TParser.WriteConst(T: TType; E: TExpr; var Buf: TBytes; Ofs: Integer);
var
  D: Double;
  F: Single;
  V: Int64;
begin
  if T.Kind = tyFloat then
  begin
    if T.Size = 4 then
    begin
      F := E.Val.F;
      Move(F, Buf[Ofs], 4);
    end
    else
    begin
      D := E.Val.F;
      Move(D, Buf[Ofs], 8);
    end;
  end
  else if not T.IsScalar then
    Move(PByte(E.Val.S)[T.Base div 8], Buf[Ofs], T.Size)
  else if T.IsStr or E.Val.IsText then
  begin
    // Metnin adresi dosya yazılırken belli olur
    if (E.Val.S <> '') or E.Val.IsText then
    begin
      SetLength(FFixups, Length(FFixups) + 1);
      FFixups[High(FFixups)].Ofs := Ofs;
      FFixups[High(FFixups)].S := IfThen(E.Val.S = '', #0, E.Val.S);
      FFixups[High(FFixups)].CP := E.Val.CP;
    end;
  end
  else
  begin
    V := E.Val.I;
    if (T.Kind = tyBool) and T.Signed then
      V := -V;
    Move(V, Buf[Ofs], T.Size);
  end;
end;

procedure TParser.ParseInit(T: TType; var Buf: TBytes; Ofs: Integer);
var
  I, N: Integer;
  F: TSym;
  NameTok: TToken;
  E: TExpr;
  G: TGUID;
begin
  case T.Kind of
    tyArray:
      begin
        N := Integer(T.Index.Hi - T.Index.Lo + 1);
        if T.Short then
        begin
          E := ConstExpr;
          if not IsText(E) then
            Err(E.Tok, 'string expected');
          E := AnsiConst(Copy(TextOf(E), 1, N - 1), tAnsi, E.Tok);
          Buf[Ofs] := Length(E.Val.S);
          for I := 1 to Length(E.Val.S) do
            Buf[Ofs + I] := Byte(E.Val.S[I]);
          Exit;
        end;
        if (Tok.Kind = tkStr) and (T.Elem.Kind = tyChar) and (T.Elem.Size = 1) then
        begin
          E := AnsiConst(ConstExpr.Val.S, tAnsi, Tok);
          if Length(E.Val.S) > N then
            Err(Tok, 'the string does not fit in the array: there is room for %d characters', [N]);
          for I := 1 to Length(E.Val.S) do
            Buf[Ofs + I - 1] := Byte(E.Val.S[I]);
          Exit;
        end;
        if (Tok.Kind = tkStr) and (T.Elem.Kind = tyChar) and (T.Elem.Size = 2) then
        begin
          E := ConstExpr;
          if Length(E.Val.S) > N then
            Err(E.Tok, 'the string does not fit in the array: there is room for %d characters', [N]);
          if E.Val.S <> '' then
            Move(E.Val.S[1], Buf[Ofs], Length(E.Val.S) * 2);
          Exit;
        end;
        ExpectSym('(');
        for I := 0 to N - 1 do
        begin
          if (I > 0) and not AcceptSym(',') then
            Err(Tok, 'the array must have %d elements, but %d given', [N, I]);
          ParseInit(T.Elem, Buf, Ofs + I * T.Elem.Size);
        end;
        if IsSym(',') then
          Err(Tok, 'more than %d elements given for the array', [N]);
        ExpectSym(')');
      end;
    tyRecord:
      begin
        if (Tok.Kind = tkStr) and SameText(T.Name, 'TGUID') then
        begin
          G := StringToGUID(Tok.Text);
          Move(G, Buf[Ofs], 16);
          Next;
          Exit;
        end;
        ExpectSym('(');
        while not IsSym(')') do
        begin
          NameTok := ExpectIdent;
          ExpectSym(':');
          for F in T.Fields do
            if SameText(F.Name, NameTok.Text) then
            begin
              ParseInit(F.Typ, Buf, Ofs + F.Ofs);
              NameTok.Key := '';
              Break;
            end;
          if NameTok.Key <> '' then
            Err(NameTok, '%s has no field "%s"', [T.Title, NameTok.Text]);
          if not AcceptSym(';') then
            Break;
        end;
        ExpectSym(')');
      end;
  else
    E := Coerce(ParseExpr, T);
    if (E.Kind = ekConv) and (E.A.Kind = ekClassRef) then
      E := E.A; // TClass = TNesne
    if E.Kind in [ekFuncRef, ekClassRef] then
    begin
      // Adresleri dosya yazılırken belli olur
      SetLength(FFixups, Length(FFixups) + 1);
      FFixups[High(FFixups)].Ofs := Ofs;
      if E.Kind = ekFuncRef then
        FFixups[High(FFixups)].R := E.Routine
      else
        FFixups[High(FFixups)].T := E.Sym.Typ;
    end
    else if E.Kind = ekConst then
      WriteConst(T, E, Buf, Ofs)
    else if E.Kind <> ekZero then
      Err(E.Tok, 'constant expression expected');
  end;
end;

{ --- türler --- }

/// Aynı elemanlı bütün dinamik diziler tek türdür
function TParser.DynOf(Elem: TType): TType;
begin
  if not FDynTypes.TryGetValue(Elem, Result) then
  begin
    Result := TType.Create(tyDynArray, '', 4);
    Result.Elem := Elem;
    Result.Index := tInteger;
    FDynTypes.Add(Elem, Result);
  end;
end;

function TParser.OpenOf(Elem: TType): TType;
begin
  if not FOpenTypes.TryGetValue(Elem, Result) then
  begin
    Result := TType.Create(tyOpenArray, '', 4);
    Result.Elem := Elem;
    Result.Index := tInteger;
    FOpenTypes.Add(Elem, Result);
  end;
end;

/// "TArray" okundu; <Tür> bölümü
function TParser.ParseTArray: TType;
begin
  ExpectSym('<');
  Result := DynOf(ParseType(''));
  ExpectSym('>');
end;

/// Sabit kümenin elemanları
function TParser.SetBits(E: TExpr): TBits;
var
  I: Integer;
begin
  if not E.Typ.IsScalar then
  begin
    Move(E.Val.S[1], Result, 32);
    Exit;
  end;
  Result := [];
  for I := 0 to E.Typ.Size * 8 - 1 do
    if Odd(E.Val.I shr I) then
      Include(Result, I + E.Typ.Base);
end;

/// Büyük kümede değer 32 baytlık bir metin olarak taşınır (0..255 bitleri)
function TParser.SetConst(const Bits: TBits; T: TType; const At: TToken): TExpr;
var
  I: Integer;
  B: TBits;
begin
  Result := OrdConst(0, T, At);
  B := [];
  for I := T.Base to Min(T.Base + T.Size * 8 - 1, 255) do
    if I in Bits then
    begin
      Include(B, I);
      if T.IsScalar then
        Result.Val.I := Result.Val.I or Int64(1) shl (I - T.Base);
    end;
  if T.IsScalar then
    Exit;
  SetLength(Result.Val.S, 16);
  Move(B, Result.Val.S[1], 32);
end;

/// Elemanları aynı türden iki küme
function TParser.SameSet(A, B: TType): Boolean;
begin
  Result := (A.Elem.Kind = B.Elem.Kind) and ((A.Elem.Kind <> tyEnum) or (A.Elem.Root = B.Elem.Root));
end;

function TParser.ParseSet(const Name: string): TType;
var
  T: TToken;
begin
  T := Tok;
  ExpectKw('of');
  Result := SetOf(ParseType(''), Name, T);
end;

function TParser.SetOf(E: TType; const Name: string; const T: TToken): TType;
var
  Size: Integer;
begin
  if not E.IsOrdinal or (E.Lo < 0) then
    Err(T, 'a set element must be of an ordinal type');
  if E.Root = tChar then
    E := tAnsiChar // Delphi de set of Char'ı bayta indirir
  else if E.Hi > 255 then
    Err(T, 'a set can have at most 256 elements (0..255)');
  Size := E.Hi div 8 - E.Lo div 8 + 1;
  if Size = 3 then
    Size := 4
  else if (Size > 4) and (Size < 8) then
    Size := 8;
  Result := TType.Create(tySet, Name, Size);
  Result.Align := 1;
  Result.Elem := E;
  Result.Base := E.Lo div 8 * 8;
end;

function TParser.MakeSubrange(Base: TType; Lo, Hi: Int64; const Name: string): TType;
var
  Size: Integer;
  Signed: Boolean;
begin
  Size := Base.Size;
  Signed := Base.Signed;
  if Base.Kind = tyInt then
  begin
    Signed := Lo < 0;
    if Signed then
    begin
      if (Lo >= -128) and (Hi <= 127) then Size := 1
      else if (Lo >= -32768) and (Hi <= 32767) then Size := 2
      else if (Lo >= -2147483648) and (Hi <= 2147483647) then Size := 4
      else Size := 8;
    end
    else if Hi <= $FF then Size := 1
    else if Hi <= $FFFF then Size := 2
    else if Hi <= 4294967295 then Size := 4
    else Size := 8;
    if not Signed and (Hi <= MaxInt) and (Size = 4) then
      Signed := True;
  end;
  Result := TType.Create(Base.Kind, Name, Size, Signed, Lo, Hi);
  Result.Root := Base.Root;
end;

function TParser.ParseType(const Name: string): TType;
var
  T, N: TToken;
  S, C: TSym;
  Start: Integer;
  A, B: TExpr;
  V, Count: Int64;
begin
  T := Tok;
  if IsSym('^') then
  begin
    Next;
    Result := TType.Create(tyPointer, Name, 4);
    if IsKw('string') or (PeekKey = '<') or (PeekKey = '.') then
    begin
      Result.Elem := ParseType('');
      Exit;
    end;
    N := ExpectIdent;
    S := Lookup(N.Key);
    if (S <> nil) and (S.Kind = skType) and not IsSym('.') then
      Result.Elem := S.Typ
    else if S = nil then
      FPending.Add(TPair<TType, TToken>.Create(Result, N))
    else
    begin
      Dec(FPos);
      S := ParseSymRef;
      if S.Kind <> skType then
        Err(N, '"%s" is not a type', [N.Text]);
      Result.Elem := S.Typ;
    end;
    Exit;
  end;

  if IsSym('(') and (FToks.List[FPos + 1].Kind = tkIdent) and
     ((PeekKey(2) = ',') or (PeekKey(2) = ')') or (PeekKey(2) = '=')) then
  begin
    Next;
    Result := TType.Create(tyEnum, Name, 1);
    V := 0;
    Count := 0;
    repeat
      N := ExpectIdent;
      if AcceptSym('=') then
        V := OrdinalOf(ConstExpr);
      C := TSym.Create(skConst, N.Text, Result);
      C.Val.I := V;
      C.DeclFile := N.FileName;
      C.DeclLine := N.Line;
      if Result.Fields = nil then
        Result.Fields := TList<TSym>.Create;
      Result.Fields.Add(C);
      if not (tfScoped in T.Flags) then
        Declare(C, N);
      if Count = 0 then
      begin
        Result.Lo := V;
        Result.Hi := V;
      end;
      Result.Lo := Min(Result.Lo, V);
      Result.Hi := Max(Result.Hi, V);
      Inc(V);
      Inc(Count);
    until not AcceptSym(',');
    ExpectSym(')');
    Result.Strict_ := (Result.Lo <> 0) or (Result.Hi <> Count - 1);
    if Result.Lo < 0 then
      NotYet(T, 'An ordinal type with negative values', 4);
    if Result.Hi > $FFFF then Result.Size := 4
    else if Result.Hi > $FF then Result.Size := 2;
    Result.Align := Result.Size;
    Exit;
  end;

  if T.Kind = tkKeyword then
  begin
    if AcceptKw('packed') then
    begin
      if AcceptKw('record') then
        Exit(ParseRecord(Name, True));
      if AcceptKw('array') then
        Exit(ParseArray(Name));
    end;
    if AcceptKw('record') then
      Exit(ParseRecord(Name, False));
    if AcceptKw('array') then
      Exit(ParseArray(Name));
    if AcceptKw('string') then
    begin
      if AcceptSym('[') then
      begin
        A := ConstExpr;
        if (A.Typ.Kind <> tyInt) or (A.Val.I < 1) or (A.Val.I > 255) then
          Err(A.Tok, 'N in string[N] must be between 1 and 255');
        ExpectSym(']');
        Exit(ShortOf(A.Val.I));
      end;
      Exit(tString);
    end;
    if AcceptKw('set') then
      Exit(ParseSet(Name));
    if T.Key = 'class' then
      Exit(ParseClass(Name));
    if T.Key = 'interface' then
      Exit(ParseIntf(Name));
    if (T.Key = 'procedure') or (T.Key = 'function') then
      Exit(ParseProcType(Name));
    if (T.Key = 'object') or (T.Key = 'dispinterface') then
      Err(T, 'type "%s" is not supported; use class or interface', [T.Text]);
    if T.Key = 'file' then
      Err(T, 'file types cannot be used in the browser.' + TIP);
  end;

  if T.Kind = tkIdent then
  begin
    if (T.Key = 'reference') and (PeekKey = 'to') then
      Exit(ParseProcType(Name));
    if (T.Key = 'ansistring') and (PeekKey = '(') then
    begin
      // AnsiString(KodSayfası)
      Next;
      Next;
      A := ConstExpr;
      ExpectSym(')');
      Result := AnsiOf(IfThen(Name = '', 'AnsiString', Name), A.Val.I);
      if Result.Base = 0 then
        Result.Base := DefaultSystemCodePage;
      if (Result.Base <> DefaultSystemCodePage) and (Result.Base <> CP_UTF8) and (Result.Base <> $FFFF) and
         (Result.Base <> 20127) and (Result.Base <> 28591) then
        Err(T, 'code page %d does not exist in WASM; use UTF8String or string', [Result.Base]);
      Exit;
    end;
    if (T.Key = 'tarray') and (PeekKey = '<') then
    begin
      Next;
      Exit(ParseTArray);
    end;
    Start := FPos;
    S := ParseSymRef;
    if S.Kind = skType then
    begin
      Result := S.Typ;
      // TFoo.TIcTur, TFoo<T>.TIcTur
      while IsSym('.') and (Result.Members <> nil) and (Result.Kind <> tyIntf) do
      begin
        Next;
        N := ExpectIdent;
        C := nil;
        if IsSym('<') and GenericAhead(0, Start) then
          C := FindMember(Result, N.Key + '`' + Start.ToString);
        if C <> nil then
          Result := Instantiate(C.Gens[0], ParseTypeArgs, N)
        else
        begin
          C := FindMember(Result, N.Key);
          if (C = nil) or (C.Kind <> skType) then
            Err(N, '%s has no type "%s"', [Result.Title, N.Text]);
          Result := C.Typ;
        end;
      end;
      if IsSym('<') then
        Err(T, '"%s" is not a generic type', [T.Text]);
      if not IsSym('..') then
        Exit;
    end;
    FPos := Start;
  end;

  A := ConstExpr;
  if not IsSym('..') then
    Err(T, 'type expected but "%s" found', [T.Text]);
  Next;
  B := ConstExpr;
  if (A.Typ.Kind = tyStr) and (Length(A.Val.S) = 1) then
    A := Coerce(A, tChar);
  if (B.Typ.Kind = tyStr) and (Length(B.Val.S) = 1) then
    B := Coerce(B, tChar);
  if (A.Typ.Root <> B.Typ.Root) and not ((A.Typ.Kind = tyInt) and (B.Typ.Kind = tyInt)) then
    Err(T, 'the bounds of the subrange have different types');
  if not A.Typ.IsOrdinal then
    Err(T, 'a subrange can only be written with ordinal types');
  if A.Val.I > B.Val.I then
    Err(T, 'the low bound of the subrange is greater than its high bound');
  Result := MakeSubrange(A.Typ, A.Val.I, B.Val.I, Name);
end;

function TParser.ParseArray(const Name: string): TType;
var
  T: TToken;
  Dims: TArray<TType>;
  I: Integer;
  E: TType;
  N: Int64;
begin
  T := Tok;
  if AcceptKw('of') then
    Exit(DynOf(ParseType('')));
  ExpectSym('[');
  Dims := [];
  repeat
    E := ParseType('');
    if not E.IsOrdinal or (E.Is64) then
      Err(T, 'an array bound must be of an ordinal type');
    Dims := Dims + [E];
  until not AcceptSym(',');
  ExpectSym(']');
  ExpectKw('of');
  E := ParseType('');
  Result := nil;
  for I := High(Dims) downto 0 do
  begin
    N := (Dims[I].Hi - Dims[I].Lo + 1) * E.Size;
    if N > 512 * 1024 * 1024 then
      Err(T, 'the array is too large');
    Result := TType.Create(tyArray, IfThen(I = 0, Name), Integer(N));
    Result.Align := E.Align;
    Result.Elem := E;
    Result.Index := Dims[I];
    E := Result;
  end;
end;

{ --- sınıf, interface ve kayıt üyeleri --- }

/// Üyeyi türde ve atalarında arar
function TParser.FindMember(T: TType; const Key: string): TSym;
begin
  while T <> nil do
  begin
    if (T.Members <> nil) and T.Members.TryGetValue(Key, Result) then
      Exit;
    T := T.Parent;
  end;
  Result := nil;
end;

/// Buradan görünen class/record helper. Delphi gibi en son bildirilen geçerlidir.
function TParser.HelperOf(T: TType): TType;

  function InFile(U: TUnitFile; X: TType): TType;
  var
    I: Integer;
  begin
    for I := U.Helpers.Count - 1 downto 0 do
      if (U.Helpers[I].HelperFor = X) or
         (X.Kind <> tyClass) and (X.Root = U.Helpers[I].HelperFor.Root) and
         (U.Helpers[I].HelperFor.Canon = nil) and (X.Canon = nil) then
        Exit(U.Helpers[I]);
    Result := nil;
  end;

  function Find(X: TType): TType;
  var
    I: Integer;
  begin
    Result := InFile(FUnit, X);
    for I := FUnit.UsesImpl.Count - 1 downto 0 do
      if Result = nil then
        Result := InFile(FUnit.UsesImpl[I], X);
    for I := FUnit.UsesIntf.Count - 1 downto 0 do
      if Result = nil then
        Result := InFile(FUnit.UsesIntf[I], X);
    if (Result = nil) and (FSystem <> nil) then
      Result := InFile(FSystem, X);
  end;

begin
  if T.Kind = tyStr then
    T := tString
  else if T = tSoft then
    T := tInteger;
  repeat
    Result := Find(T);
    if (Result = nil) and (T.Canon <> nil) then
      Result := Find(T.Canon);
    T := T.Parent;
  until (Result <> nil) or (T = nil);
end;

function TParser.MemberSym(T: TType; const Key: string): TSym;
var
  H: TType;
begin
  Result := nil;
  H := HelperOf(T);
  if H <> nil then
    Result := FindMember(H, Key);
  if Result = nil then
    Result := FindMember(T, Key);
end;

/// Metot gövdesinde görünen adlar: üyeler, dıştaki türler, T'nin karşılığı
function TParser.ClassScope(T: TType; SelfSym: TSym): TScope;
var
  P: TScope;
  N: TPair<string, TSym>;
begin
  if T = nil then
    Exit(nil);
  P := ClassScope(T.Outer, nil);
  if T.TypeScope <> nil then
  begin
    P := TScope.Create(P);
    for N in T.TypeScope do
      P.Add(N.Key, N.Value);
  end;
  if T.HelperFor <> nil then
  begin
    P := TScope.Create(P);
    P.OfType := T.HelperFor;
    P.SelfSym := SelfSym;
  end;
  Result := TScope.Create(P);
  Result.OfType := T;
  Result.SelfSym := SelfSym;
end;

/// Türü gövdesinden önce tanıtır ki içinde kendi adı geçebilsin
function TParser.PreDeclare(const Name: string; K: TTypeKind; Size: Integer): TType;
var
  S: TSym;
  Scope: TScope;
begin
  if FPre <> nil then
  begin
    Result := FPre;
    FPre := nil;
    Exit;
  end;
  Scope := TargetScope;
  if (Name <> '') and Scope.TryGetValue(LowerCase(Name), S) and (S.Kind = skType) and
     S.Typ.IsForward and (S.Typ.Kind = K) then
  begin
    S.Typ.IsForward := False;
    Exit(S.Typ);
  end;
  Result := TType.Create(K, Name, Size);
  Result.UnitFile := FUnit;
  Result.Tok := Tok;
  if Name = '' then
    Exit;
  S := nil;
  if not Scope.TryGetValue(LowerCase(Name), S) or (S.Kind = skUnsupported) or FUnit.IsLib then
  begin
    S := TSym.Create(skType, Name, Result);
    S.Hidden := True;
    S.UnitFile := FUnit;
    Scope.AddOrSetValue(LowerCase(Name), S);
  end;
end;

/// Self parametresi: nesne, sınıf veya kaydın adresi
procedure TParser.AddSelf(R: TRoutine; T: TType);
var
  S: TSym;
  X: TType;
begin
  R.Cls := T;
  if R.Static then
    Exit;
  X := T;
  if T.IsHelper then
    X := T.HelperFor;
  if R.ClassMeth then
  begin
    if X.Kind <> tyClass then
    begin
      R.Static := True;
      Exit;
    end;
    X := RefTo(X);
  end;
  S := TSym.Create(skVar, 'Self', X);
  S.IsParam := True;
  S.Hidden := True;
  S.Owner := R;
  S.UnitFile := R.UnitFile;
  if X.Kind = tyIntf then
    S.Mode := pmConst
  else if not X.IsObj then
    S.Mode := pmVar; // kayıt ve yalın değer: adresi
  R.SelfSym := S;
  R.Params.Insert(0, S);
end;

/// Metodu türe ekler; virtual ise tablodaki yerini belirler
procedure TParser.AddMethod(T: TType; R: TRoutine);
var
  S: TSym;
  K: string;
  I: Integer;
begin
  K := LowerCase(R.Name);
  S := nil;
  if not T.Members.TryGetValue(K, S) or (S.Kind <> skRoutine) then
  begin
    if (S <> nil) and (S.Kind <> skUnsupported) and not FUnit.IsLib then
      Err(R.Tok, 'identifier redeclared: "%s"', [R.Name]);
    S := TSym.Create(skRoutine, R.Name);
    S.Routines := TList<TRoutine>.Create;
    S.UnitFile := FUnit;
    S.Cls := T;
    T.Members.AddOrSetValue(K, S);
  end
  else if not R.Overload and not FUnit.IsLib then
    Err(R.Tok, '"%s" is declared more than once; overload is required', [R.Name]);
  S.Routines.Add(R);
  FUnit.Routines.Add(R);
  if T.Kind = tyIntf then
  begin
    R.Slot := T.Vmt.Add(R);
    R.Root := R;
    R.Abstract_ := True;
    Exit;
  end;
  if R.Slot = -2 then       // virtual
  begin
    if T.Kind <> tyClass then
      Err(R.Tok, 'a record method cannot be virtual');
    R.Slot := T.Vmt.Add(R);
    R.Root := R;
  end
  else if R.Slot = -3 then  // override
  begin
    R.Slot := -1;
    if T.Vmt <> nil then
      for I := T.Vmt.Count - 1 downto 0 do
        if SameText(T.Vmt[I].Name, R.Name) and SameParams(T.Vmt[I], R) then
        begin
          R.Slot := I;
          R.Root := T.Vmt[I].Root;
          T.Vmt[I] := R;
          Break;
        end;
    if (R.Slot < 0) and not FUnit.IsLib then
      Err(R.Tok, '"%s" is marked override, but the ancestor has no such virtual method', [R.Name]);
  end;
end;

/// Alanlar; kayıtlarda "case" bölümü de olabilir
/// JavaScript'in görebileceği üye (bkz. WebClass)
procedure TParser.Show(T: TType; S: TSym);
begin
  if FPrivate or FUnit.IsLib or not (T.Kind in [tyClass, tyIntf, tyRecord]) then
    Exit;
  if T.Shown = nil then
    T.Shown := TList<TSym>.Create;
  T.Shown.Add(S);
end;

procedure TParser.ParseFields(T: TType; Packed_: Boolean; var Ofs: Integer);
var
  Names: TArray<TToken>;
  N, At: TToken;
  Old: TSym;
  FT: TType;
  Start, Top: Integer;
  Weak: Boolean;

  procedure AddField(const Name: TToken; Typ: TType);
  var
    F: TSym;
    A: Integer;
  begin
    F := TSym.Create(skField, Name.Text, Typ);
    F.DeclFile := Name.FileName;
    F.DeclLine := Name.Line;
    F.Cls := T;
    A := IfThen(Packed_, 1, Typ.Align);
    F.Ofs := (Ofs + A - 1) div A * A;
    Ofs := F.Ofs + Typ.Size;
    T.Align := Max(T.Align, A);
    T.Fields.Add(F);
    T.Members.AddOrSetValue(Name.Key, F);
    Show(T, F);
  end;

  /// Dallardaki en geniş alanın hizası
  function VariantAlign: Integer;
  var
    Save, Depth, Ofs2: Integer;
    X: TType;
    Dummy: TScope;
  begin
    Save := FPos;
    Dummy := TScope.Create(FScope);
    FScope := Dummy;
    Result := 1;
    Depth := 0;
    Ofs2 := 0;
    while not ((Depth = 0) and (IsKw('end') or IsSym(')'))) and (Tok.Kind <> tkEOF) do
    begin
      if IsSym('(') then Inc(Depth)
      else if IsSym(')') then Dec(Depth)
      else if IsSym(':') and (Depth > 0) then
      begin
        Next;
        // Etiketten sonraki "(" : iç içe case'in dalı
        if IsSym('(') and not MatchStr(PeekKey(2), [',', ')', '=']) then
          Continue;
        X := ParseType('');
        Result := Max(Result, X.Align);
        Continue;
      end;
      Next;
    end;
    FScope := Dummy.Parent;
    FPos := Save + Ofs2;
  end;

begin
  At := Tok;
  if AcceptKw('case') then
  begin
    // Bütün dallar aynı yerden başlar
    if PeekKey = ':' then
    begin
      N := ExpectIdent;
      Next;
      AddField(N, ParseType(''));
    end
    else
      ParseType('');
    ExpectKw('of');
    if not Packed_ then
    begin
      Start := VariantAlign;
      Ofs := (Ofs + Start - 1) div Start * Start;
    end;
    Start := Ofs;
    Top := Ofs;
    while not IsKw('end') and not IsSym(')') do
    begin
      repeat
        ConstExpr;
        if AcceptSym('..') then
          ConstExpr;
      until not AcceptSym(',');
      ExpectSym(':');
      ExpectSym('(');
      Ofs := Start;
      while not IsSym(')') do
        ParseFields(T, Packed_, Ofs);
      ExpectSym(')');
      Top := Max(Top, Ofs);
      if not AcceptSym(';') then
        Break;
    end;
    Ofs := Top;
    Exit;
  end;
  Weak := False;
  while IsSym('[') do
    while not AcceptSym(']') do
    begin
      Weak := Weak or MatchStr(Tok.Key, ['weak', 'unsafe']);
      Next;
    end;
  Names := [];
  repeat
    Names := Names + [ExpectIdent];
  until not AcceptSym(',');
  ExpectSym(':');
  FT := ParseType('');
  // Masaüstü Delphi'de nesne alanlarında bir etkisi yoktur
  if Weak and (FT.Kind <> tyClass) then
    NotYet(At, '[weak] / [unsafe]', 4);
  if (FT = T) and (T.Kind = tyRecord) then
    Err(At, 'a record cannot contain itself');
  SkipHints;
  for N in Names do
  begin
    if T.Members.TryGetValue(N.Key, Old) and (Old.Kind = skField) and not FUnit.IsLib then
      Err(N, 'field redeclared: "%s"', [N.Text]);
    AddField(N, FT);
  end;
  if not AcceptSym(';') and not (IsSym(')') or IsKw('end')) then
    ExpectSym(';');
end;

procedure TParser.ParseMethodDecl(T: TType);
const
  OPS = ' implicit explicit negative positive inc dec logicalnot trunc round in equal notequal ' +
    'greaterthan greaterthanorequal lessthan lessthanorequal add subtract multiply divide intdivide ' +
    'modulus leftshift rightshift logicaland logicalor logicalxor bitwiseand bitwiseor bitwisexor ';
var
  Count: Integer;
  IsFunc, IsClass, Fwd, Oper, Res: Boolean;
  R: TRoutine;
  Js: TJsAttr;
  K: TRoutineKind;
  N: TToken;
  S: TSym;
  I: TType;
begin
  Js := Default(TJsAttr);
  IsClass := AcceptKw('class');
  Oper := (Tok.Kind = tkIdent) and (Tok.Key = 'operator');
  IsFunc := IsKw('function') or Oper;
  K := rkProc;
  if IsKw('constructor') then K := rkCtor
  else if IsKw('destructor') then K := rkDtor;
  Next;
  N := Tok;
  Res := not Oper and ((PeekKey = '.') or
    (PeekKey = '<') and GenericAhead(1, Count) and (FToks.List[FGenEnd].Key = '.'));
  if (PeekKey = '<') and not Res then
  begin
    if FJs.Kind <> jsNone then
      Err(FJs.Tok, '[%s] cannot be used on a generic method', [FJs.Tok.Text]);
    Next;
    DeclareGeneric(N, IsFunc, IsClass, True, T);
    Exit;
  end;
  // "procedure IArayuz.Metot = BaskaAd"
  if Res then
  begin
    I := ParseType('');
    if I.Kind <> tyIntf then
      Err(N, '"%s" is not an interface', [N.Text]);
    ExpectSym('.');
    N := ExpectIdent;
    ExpectSym('=');
    S := TSym.Create(skUnsupported, I.Title + '.' + N.Text);
    S.Msg := ExpectIdent.Text;
    T.Members.AddOrSetValue(LowerCase(S.Name), S);
    ExpectSym(';');
    Exit;
  end;
  if Oper then
  begin
    if MatchStr(N.Key, ['initialize', 'finalize', 'assign']) then
      NotYet(N, 'class operator ' + N.Text, 4);
    if Pos(' ' + N.Key + ' ', OPS) = 0 then
      Err(N, 'unknown operator: "%s"', [N.Text]);
    R := TRoutine.Create('operator$' + N.Key, FUnit);
    R.Tok := N;
    R.Overload := True;
    R.Static := True;
    Next;
    ParseParams(R, True);
  end
  else
    R := ParseHeading(IsFunc);
  Js := TakeJs;
  R.Kind := K;
  R.ClassMeth := IsClass;
  ExpectSym(';');
  ParseDirectives(R, Fwd);
  if IsClass and (K <> rkProc) then
  begin
    // class constructor: birim başlarken çalışır
    R.Static := True;
    R.Name := 'class$' + R.Name;
    if K = rkCtor then
      FUnit.ClassInits.Add(R);
    R.Kind := rkProc;
  end;
  if (R.Kind <> rkProc) and (T.Kind = tyIntf) then
    Err(N, 'an interface cannot have a constructor or destructor');
  AddSelf(R, T);
  ApplyJs(Js, R);
  AddMethod(T, R);
end;

/// Delphi bazı türlere TypeInfo üretmez (E2134)
function TParser.HasRtti(T: TType): Boolean;
begin
  case T.Kind of
    tyEnum: Result := not T.Root.Strict_;
    tySet: Result := (T.Elem.Name <> '') or (T.Elem.Root.Kind = tyEnum) or T.Elem.Root.Strict_;
    tyVoid, tyUntyped, tyNil, tyFunc, tyArrLit, tyStr, tyOpenArray: Result := False;
  else
    Result := True;
  end;
end;

procedure TParser.ParseProperty(T: TType);
var
  N, M: TToken;
  P, Old: TSym;
  Dummy: TRoutine;

  function Accessor(out Path: TArray<TSym>): TSym;
  var
    X: TType;
    F: TSym;
  begin
    M := ExpectIdent;
    Path := [];
    Result := FindMember(T, M.Key);
    if (Result = nil) and (T.HelperFor <> nil) then
      Result := FindMember(T.HelperFor, M.Key);
    if Result = nil then
      Err(M, '%s has no member "%s"', [T.Title, M.Text]);
    if Result.Kind = skUnsupported then
      Err(M, Result.Msg);
    X := Result.Typ;
    while AcceptSym('.') do
    begin
      M := ExpectIdent;
      F := FindMember(X, M.Key);
      if (F = nil) or (F.Kind <> skField) then
        Err(M, 'field "%s" does not exist', [M.Text]);
      Path := Path + [F];
      X := F.Typ;
    end;
  end;

begin
  ExpectKw('property');
  N := ExpectIdent;
  P := TSym.Create(skProperty, N.Text);
  P.DeclFile := N.FileName;
  P.DeclLine := N.Line;
  P.Cls := T;
  P.UnitFile := FUnit;
  Dummy := TRoutine.Create(N.Text, FUnit);
  if IsSym('[') then
  begin
    P.Indexed := True;
    ParseParams(Dummy, False);
    P.Routines := TList<TRoutine>.Create;
    P.Routines.Add(Dummy);
  end;
  if AcceptSym(':') then
  begin
    P.Typ := ParseType('');
    if not (P.Typ.Kind in [tyString, tyAnsi, tyFloat, tyCurrency]) then
      P.DefVal := Low(Integer);
  end
  else
  begin
    // Yalnızca görünürlüğü veya varsayılanı değiştiren bildirim
    Old := FindMember(T.Parent, N.Key);
    if (Old = nil) or (Old.Kind <> skProperty) then
      Err(N, 'the property needs a type');
    P.Typ := Old.Typ;
    P.Getter := Old.Getter;
    P.Setter := Old.Setter;
    P.GetPath := Old.GetPath;
    P.SetPath := Old.SetPath;
    P.PropIndex := Old.PropIndex;
    P.Indexed := Old.Indexed;
    P.DefVal := Old.DefVal;
    P.Stored := Old.Stored;
    P.StoredPath := Old.StoredPath;
    P.NotStored := Old.NotStored;
    P.Routines := Old.Routines;
  end;
  while not IsSym(';') do
  begin
    M := Tok;
    Next;
    if M.Key = 'read' then P.Getter := Accessor(P.GetPath)
    else if M.Key = 'write' then P.Setter := Accessor(P.SetPath)
    else if M.Key = 'index' then P.PropIndex := Coerce(ConstExpr, tInteger)
    else if M.Key = 'implements' then NotYet(M, 'implements', 4)
    else if FPublished and (M.Key = 'stored') then
    begin
      P.Stored := nil;
      P.NotStored := False;
      if FindMember(T, Tok.Key) <> nil then
        P.Stored := Accessor(P.StoredPath)
      else
        P.NotStored := Coerce(ConstExpr, tBool).Val.I = 0;
    end
    else if FPublished and not P.Indexed and (M.Key = 'default') and
            (P.Typ.IsOrdinal and (P.Typ.Size <= 4) or (P.Typ.Kind = tySet) and P.Typ.IsScalar) then
      P.DefVal := Integer(Coerce(ConstExpr, P.Typ).Val.I)
    else if M.Key = 'nodefault' then
      P.DefVal := Low(Integer)
    else if MatchStr(M.Key, ['default', 'stored', 'dispid']) then
    begin
      while not IsSym(';') and not MatchStr(Tok.Key, ['default', 'stored', 'read', 'write']) do
        Next;
    end
    else if not MatchStr(M.Key, ['nodefault', 'readonly', 'writeonly']) then
      Err(M, 'unexpected "%s" in the property declaration', [M.Text]);
  end;
  ExpectSym(';');
  if IsWord('default') and (PeekKey = ';') then
  begin
    Next;
    Next;
    T.DefProp := P;
  end;
  SkipHints;
  if (Tok.Kind = tkSym) and IsSym(';') then
    Next;
  T.Members.AddOrSetValue(N.Key, P);
  Show(T, P);
  if FPublished and not P.Indexed and HasRtti(P.Typ) then
  begin
    if T.Pub = nil then
      T.Pub := TList<TSym>.Create;
    T.Pub.Add(P);
  end;
end;

/// "end"e kadar olan üyeler
procedure TParser.ParseMembers(T: TType; Packed_: Boolean);
var
  Save: TScope;
  Ofs, Start: Integer;
  At: TToken;
  S: TSym;
  Skip, SavePub, SavePub2, SavePriv, SavePriv2: Boolean;
begin
  Save := FScope;
  T.Members.Parent := Save;
  T.Members.OfType := T;
  FScope := T.Members;
  if T.Kind = tyRecord then Ofs := T.Size else Ofs := T.InstSize;
  SavePub := FPublished;
  SavePriv := FPrivate;
  FPrivate := False;
  FPublished := (T.Kind = tyClass) and T.RttiOn;
  try
    while not IsKw('end') do
    begin
      At := Tok;
      if Tok.Kind = tkEOF then
        Err(At, '"end" not found');
      if IsVisibility then
      begin
        FPublished := (T.Kind = tyClass) and (Tok.Key = 'published');
        FPrivate := MatchStr(Tok.Key, ['private', 'protected']);
        if FPublished then
          T.RttiOn := True;
        Next;
        Continue;
      end;
      Start := FPos;
      try
        if not (IsSym('[') or IsKw('procedure') or IsKw('function') or IsKw('class') or
           IsKw('constructor') or IsKw('destructor')) then
          NoJs;
        if IsSym('[') and not MatchStr(PeekKey, ['weak', 'unsafe']) then
          ParseAttributes
        else if IsKw('const') or IsKw('resourcestring') then
          ParseConstSection
        else if IsKw('type') then
          ParseTypeSection
        else if IsKw('var') then
          Next
        else if IsKw('class') and ((PeekKey = 'var') or (PeekKey = 'threadvar')) then
        begin
          Next;
          ParseVarSection;
        end
        else if IsKw('property') then
          ParseProperty(T)
        else if IsKw('class') and (PeekKey = 'property') then
        begin
          Next;
          SavePub2 := FPublished;
          SavePriv2 := FPrivate;
          FPublished := False;
          FPrivate := True;
          ParseProperty(T);
          FPublished := SavePub2;
          FPrivate := SavePriv2;
        end
        else if IsKw('class') or IsKw('procedure') or IsKw('function') or IsKw('constructor') or
                IsKw('destructor') then
          ParseMethodDecl(T)
        else if T.Kind = tyIntf then
          Err(At, 'unexpected "%s" in the interface', [At.Text])
        else
          ParseFields(T, Packed_, Ofs);
      except
        on E: ECompile do
        begin
          if not FUnit.IsLib or FUnit.Own then
            raise;
          // Kütüphane: yalnızca bu üye kullanılamaz olur
          FPos := Start;
          Skip := False;
          while MatchStr(Tok.Key, ['class', 'procedure', 'function', 'constructor', 'destructor',
                  'property', 'operator']) do
          begin
            Next;
            Skip := True;
          end;
          if not Skip and (T.Kind = tyRecord) then
            raise; // alanı eksik kayıt kullanılamaz
          if T.Members.TryGetValue(Tok.Key, S) and (S.Kind = skRoutine) then
          begin
            if not AnsiOnly(E.Message) then
              S.Msg := E.Message;
          end
          else
          begin
            S := TSym.Create(skUnsupported, Tok.Text);
            S.Msg := E.Message;
            S.UnitFile := FUnit;
            T.Members.AddOrSetValue(Tok.Key, S);
          end;
          SkipMember;
        end;
      end;
    end;
    Next;
  finally
    FScope := Save;
    FPublished := SavePub;
    FPrivate := SavePriv;
  end;
  if T.Kind = tyRecord then
    T.Size := (Ofs + T.Align - 1) div T.Align * T.Align
  else
    T.InstSize := (Ofs + 3) div 4 * 4;
end;

function TParser.ParseRecord(const Name: string; Packed_: Boolean): TType;
var
  P: TType;
begin
  if IsWord('helper') then
  begin
    Next;
    P := nil;
    if AcceptSym('(') then
    begin
      P := ParseType('');
      ExpectSym(')');
    end;
    ExpectKw('for');
    Result := PreDeclare(Name, tyRecord, 0);
    Result.IsHelper := True;
    Result.Parent := P;
    Result.Fields := TList<TSym>.Create;
    Result.Members := TScope.Create(nil);
    Result.HelperFor := ParseType('');
    ParseMembers(Result, False);
    FUnit.Helpers.Add(Result);
    Exit;
  end;
  Result := PreDeclare(Name, tyRecord, 0);
  Result.Align := 1;
  Result.Fields := TList<TSym>.Create;
  Result.Members := TScope.Create(nil);
  ParseMembers(Result, Packed_);
end;

function TParser.ParseClass(const Name: string): TType;
var
  At: TToken;
  P: TType;
  Bases: TArray<TType>;
  Imp: TImpl;
  S: TSym;
begin
  Next;
  At := Tok;
  if AcceptKw('of') then
  begin
    Result := PreDeclare(Name, tyClassRef, 4);
    At := Tok;
    if (At.Kind = tkIdent) and (Lookup(At.Key) = nil) and (PeekKey = ';') then
    begin
      Next;
      FPending.Add(TPair<TType, TToken>.Create(Result, At));
      Exit;
    end;
    Result.Elem := ParseType('');
    if Result.Elem.Kind <> tyClass then
      Err(At, 'class of expects a class');
    Exit;
  end;
  if IsSym(';') then
  begin
    Result := PreDeclare(Name, tyClass, 4);
    Result.IsForward := True;
    Exit;
  end;
  if (Tok.Kind = tkIdent) and MatchStr(Tok.Key, ['abstract', 'sealed']) and (PeekKey <> ':') then
    Next;
  if IsWord('helper') then
  begin
    Next;
    P := nil;
    if AcceptSym('(') then
    begin
      P := ParseType('');
      ExpectSym(')');
    end;
    ExpectKw('for');
    Result := PreDeclare(Name, tyClass, 4);
    Result.IsHelper := True;
    Result.Parent := P;
    Result.Fields := TList<TSym>.Create;
    Result.Vmt := TList<TRoutine>.Create;
    Result.Impls := TList<TImpl>.Create;
    Result.Members := TScope.Create(nil);
    Result.HelperFor := ParseType('');
    if Result.HelperFor.Kind <> tyClass then
      Err(At, 'a class helper must be written for a class');
    ParseMembers(Result, False);
    if Result.Fields.Count > 0 then
      Err(At, 'a helper cannot declare fields');
    FUnit.Helpers.Add(Result);
    Exit;
  end;
  Result := PreDeclare(Name, tyClass, 4);
  if not FUnit.IsLib then
    FUnit.Classes.Add(Result);
  Result.RttiOn := tfRtti in At.Flags;
  Result.Fields := TList<TSym>.Create;
  Result.Vmt := TList<TRoutine>.Create;
  Result.Impls := TList<TImpl>.Create;
  Result.Members := TScope.Create(nil);
  Bases := [];
  if AcceptSym('(') then
  begin
    repeat
      At := Tok;
      P := ParseType('');
      if (P.Kind <> tyIntf) and ((P.Kind <> tyClass) or (Bases <> nil)) then
        Err(At, 'cannot inherit from %s here', [P.Title]);
      if P.Members = nil then
        Err(At, '"%s" is not defined yet', [P.Title]);
      Bases := Bases + [P];
    until not AcceptSym(',');
    ExpectSym(')');
  end;
  if (Bases <> nil) and (Bases[0].Kind = tyClass) then
    Result.Parent := Bases[0]
  else
  begin
    if FSystem = nil then
      FUnit.Intf.TryGetValue('tobject', S)
    else
      S := FSystem.Intf['tobject'];
    if S.Typ <> Result then
      Result.Parent := S.Typ;
  end;
  Result.InstSize := 4;
  if Result.Parent <> nil then
  begin
    P := Result.Parent;
    Result.InstSize := P.InstSize;
    Result.Vmt.AddRange(P.Vmt);
    Result.Impls.AddRange(P.Impls);
    Result.DefProp := P.DefProp;
    Result.RttiOn := Result.RttiOn or P.RttiOn;
  end;
  // Uygulanan her interface nesnede bir tablo adresi tutar
  for P in Bases do
    if P.Kind = tyIntf then
    begin
      Imp.Intf := P;
      Imp.Ofs := Result.InstSize;
      Inc(Result.InstSize, 4);
      Result.Impls.Add(Imp);
    end;
  if IsSym(';') then
    Exit; // class(TAta); gövdesiz
  ParseMembers(Result, False);
end;

function TParser.ParseIntf(const Name: string): TType;
begin
  Next;
  Result := PreDeclare(Name, tyIntf, 4);
  if IsSym(';') then
  begin
    Result.IsForward := True;
    Exit;
  end;
  Result.Fields := TList<TSym>.Create;
  Result.Vmt := TList<TRoutine>.Create;
  Result.Members := TScope.Create(nil);
  if AcceptSym('(') then
  begin
    Result.Parent := ParseType('');
    if Result.Parent.Kind <> tyIntf then
      Err(Tok, '%s is not an interface', [Result.Parent.Title]);
    ExpectSym(')');
  end
  else if FSystem <> nil then
    Result.Parent := SysType('iinterface');
  if Result.Parent <> nil then
    Result.Vmt.AddRange(Result.Parent.Vmt);
  if IsSym('[') and (FToks.List[FPos + 1].Kind = tkStr) then
  begin
    Next;
    Result.Guid := Tok.Text;
    Next;
    ExpectSym(']');
  end;
  if Result.Parent <> nil then
    Result.DefProp := Result.Parent.DefProp;
  ParseMembers(Result, False);
end;

/// procedure(...) / function(...): T  [of object]  veya  reference to ...
function TParser.ParseProcType(const Name: string): TType;
const
  CONV_ = ' stdcall cdecl register pascal safecall winapi ';
var
  R: TRoutine;
  IsFunc: Boolean;
begin
  // Türün kendisi parametrelerinde geçebilir
  if IsWord('reference') then
  begin
    Next;
    ExpectKw('to');
    Result := PreDeclare(Name, tyRef, 4);
  end
  else
    Result := PreDeclare(Name, tyProc, 4);
  R := TRoutine.Create(Name, FUnit);
  R.Tok := Tok;
  IsFunc := IsKw('function');
  if not IsFunc and not IsKw('procedure') then
    Err(Tok, '"procedure" or "function" expected');
  Next;
  ParseParams(R, IsFunc);
  if IsKw('of') and (PeekKey = 'object') then
  begin
    Next;
    Next;
    Result.Kind := tyMethod;
    Result.Size := 8;
  end;
  Result.Proto := R;
  while (Pos(' ' + Tok.Key + ' ', CONV_) > 0) or
        IsSym(';') and (PeekKey <> '') and (Pos(' ' + PeekKey + ' ', CONV_) > 0) do
    Next;
end;

/// İmzalar aynı mı (Self dışında)
function TParser.SameProto(A, B: TRoutine): Boolean;
begin
  Result := SameParams(A, B) and (A.ResultType = B.ResultType);
end;

/// Sınıfın interface'i nesnenin neresinde tuttuğu; uygulamıyorsa -1
function TParser.ImplOf(C, I: TType): Integer;
var
  N: Integer;
begin
  for N := C.Impls.Count - 1 downto 0 do
    if C.Impls[N].Intf = I then
      Exit(C.Impls[N].Ofs);
  // Türetilmiş interface uygulanıyorsa atası da kullanılabilir
  for N := C.Impls.Count - 1 downto 0 do
    if C.Impls[N].Intf.Inherits(I) then
      Exit(C.Impls[N].Ofs);
  Result := -1;
end;

/// Interface metodunun sınıftaki karşılığı
function TParser.IntfMethod(C, I: TType; R: TRoutine): TRoutine;
var
  S: TSym;
  X: TType;
  K: string;
  D: TRoutine;
begin
  K := LowerCase(R.Name);
  X := C;
  while X <> nil do
  begin
    if X.Members.TryGetValue(LowerCase(I.Title) + '.' + K, S) then
      K := LowerCase(S.Msg);
    if X.Members.TryGetValue(K, S) and (S.Kind = skRoutine) then
      for D in S.Routines do
        if SameProto(D, R) and (D.SelfSym <> nil) and not D.ClassMeth then
        begin
          if D.Slot >= 0 then
            Exit(C.Vmt[D.Slot]);
          Exit(D);
        end;
    X := X.Parent;
  end;
  Err(C.Tok, '%s does not implement method "%2:s" of %1:s', [C.Title, I.Title, R.Name]);
  Result := nil;
end;

/// Bildirimi T içinde bulur; R gövdedeki başlıktır
function TParser.BindMethod(T: TType; const Key: string; R: TRoutine): TRoutine;
var
  S: TSym;
  D: TRoutine;
  A, B: TArray<TSym>;
  I: Integer;
begin
  Result := nil;
  if not T.Members.TryGetValue(Key, S) or (S.Kind <> skRoutine) then
    Exit;
  for D in S.Routines do
    if SameParams(D, R) and ((R.ResultType = nil) or (D.ResultType = R.ResultType)) then
      Result := D;
  if (Result = nil) and (S.Routines.Count = 1) and (R.Visible = nil) and (R.ResultType = nil) then
    Exit(S.Routines[0]);
  if Result = nil then
    Exit;
  A := Result.Visible;
  B := R.Visible;
  for I := 0 to High(A) do
    A[I].Name := B[I].Name;
end;

/// Birim düzeyinde "TSinif.Metot" gövdesi. Start: class/function sözcüğünün
/// yeri; FPos ad üzerindedir.
function TParser.ParseMethodBody(Start: Integer; IsFunc: Boolean): Boolean;
var
  T: TType;
  S: TSym;
  G, MG: TGeneric;
  Path, Key: string;
  N: TToken;
  R, D: TRoutine;
  Count, BodyStart: Integer;
  Fwd, ClassCtor: Boolean;
  Save: TScope;
begin
  Result := True;
  T := nil;
  G := nil;
  MG := nil;
  Path := '';
  ClassCtor := IsKw('class') or (FToks.List[Start].Key = 'class') and
    MatchStr(FToks.List[Start + 1].Key, ['constructor', 'destructor']);
  while True do
  begin
    N := Tok;
    if not (N.Kind in [tkIdent, tkKeyword]) then
      Err(N, 'identifier expected but "%s" found', [N.Text]);
    Key := N.Key;
    if not GenericAhead(1, Count) then
      Count := 0;
    if Count > 0 then
      Key := Key + '`' + Count.ToString;
    if PeekKey(IfThen(Count > 0, FGenEnd - FPos, 1)) <> '.' then
      Break; // metodun kendi adı
    if Count > 0 then
      FPos := FGenEnd
    else
      Next;
    ExpectSym('.');
    if G <> nil then
      Path := Path + Key + '.'
    else
    begin
      S := nil;
      if T = nil then
      begin
        if not FUnit.Impl.TryGetValue(Key, S) then
          FUnit.Intf.TryGetValue(Key, S);
      end
      else
        T.Members.TryGetValue(Key, S);
      if S = nil then
        Err(N, 'undeclared class: "%s"', [N.Text]);
      if S.Kind = skGeneric then
        G := S.Gens[0]
      else if (S.Kind = skType) and (S.Typ.Members <> nil) then
        T := S.Typ
      else
        Err(N, '"%s" is not a class', [N.Text]);
    end;
  end;
  if (T = nil) and (G = nil) then
    if Count > 0 then
      Err(N, 'a generic function can only be written inside a class or record')
    else
      Err(N, 'the class of method "%s" is missing (TClass.%s)', [N.Text, N.Text]);
  if (FToks.List[Start].Key = 'operator') or (FToks.List[Start + 1].Key = 'operator') then
    Key := 'operator$' + Key;
  if ClassCtor then
    Key := 'class$' + Key;
  if (G = nil) and (Count > 0) then
  begin
    if not T.Members.TryGetValue(Key, S) or (S.Kind <> skGeneric) then
      Err(N, '%s does not declare "%s"', [T.Title, N.Text]);
    MG := S.Gens[0];
  end;
  if (G <> nil) or (MG <> nil) then
  begin
    // Her tür için yeniden çözümlenecek: yalnızca yeri saklanır
    Path := Path + Key;
    if MG <> nil then
      // overload: hangisine ait olduğu parametrelerinden anlaşılır (InstRoutine)
      for MG in S.Gens do
        MG.Bodies.Add(TGenBody.Create(IfThen(IsFunc, 'f', 'p'), FPos, FToks, FOverride))
    else
      G.Bodies.Add(TGenBody.Create(IfThen(IsFunc, 'f', 'p') + Path, FPos, FToks, FOverride));
    if Count > 0 then
      FPos := FGenEnd
    else
      Next;
    SkipDecl;
    R := TRoutine.Create('', FUnit);
    ParseDirectives(R, Fwd);
    TrySkipBody;
    Exit;
  end;

  Save := FScope;
  FScope := ClassScope(T, nil);
  try
    Next;
    R := TRoutine.Create(N.Text, FUnit);
    R.Tok := N;
    ParseParams(R, IsFunc);
    ExpectSym(';');
    ParseDirectives(R, Fwd);
  finally
    FScope := Save;
  end;
  D := BindMethod(T, Key, R);
  if D = nil then
  begin
    if not FUnit.IsLib then
      Err(N, '%s does not declare "%s" with these parameters', [T.Title, N.Text]);
    if FOverride then
      Err(N, 'lib: %s.%s is not declared', [T.Title, N.Text]);
    TrySkipBody;
    Exit;
  end;
  if D.Abstract_ then
    Err(N, 'an abstract method cannot have a body');
  if (D.BodyPos >= 0) and not D.Overridden and not FUnit.IsLib then
    Err(N, '"%s.%s" is implemented twice', [T.Title, N.Text]);
  BodyStart := FPos;
  if TrySkipBody and not D.Overridden then
  begin
    D.Src := FToks;
    D.BodyPos := BodyStart;
  end;
end;

{ --- generic --- }

/// FPos + N konumunda <...> tür listesi var mı. Count: kaç tür; FGenEnd: sonrası
function TParser.GenericAhead(N: Integer; out Count: Integer): Boolean;
var
  P, Depth: Integer;
  K: string;
  T: TToken;
begin
  Result := False;
  Count := 0;
  P := FPos + N;
  if FToks.List[P].Key <> '<' then
    Exit;
  Depth := 0;
  Count := 1;
  while P < FToks.Count - 1 do
  begin
    T := FToks.List[P];
    K := T.Key;
    if K = '<' then Inc(Depth)
    else if K = '>' then
    begin
      Dec(Depth);
      if Depth = 0 then
      begin
        FGenEnd := P + 1;
        Exit(True);
      end;
    end
    else if (K = ',') and (Depth = 1) then
      Inc(Count)
    else if not ((T.Kind = tkIdent) or (T.Kind = tkSym) and ((K = '.') or (K = ',') or (K = '^')) or
        (K = 'string')) then
      Exit;
    Inc(P);
  end;
end;

/// "<" üzerinde: tür listesini okur
function TParser.ParseTypeArgs: TArray<TType>;
begin
  ExpectSym('<');
  Result := [];
  repeat
    Result := Result + [ParseType('')];
  until not AcceptSym(',');
  ExpectSym('>');
end;

/// T: class, constructor; gibi kısıtlar. Denetimi Delphi tarafı yapar.
procedure TParser.SkipConstraints;
var
  Depth: Integer;
begin
  Depth := 0;
  while not ((Depth = 0) and (IsSym(';') or IsSym('>') or IsSym(','))) or
        (IsSym(',') and (Depth = 0) and
          (MatchStr(PeekKey, ['constructor', 'class', 'record']) or (PeekKey(2) <> ':') and
           (PeekKey(2) <> ';') and (PeekKey(2) <> '>') and (PeekKey(2) <> ','))) do
  begin
    if IsSym('<') then Inc(Depth)
    else if IsSym('>') then Dec(Depth);
    if Tok.Kind = tkEOF then
      Break;
    Next;
  end;
end;

/// "Ad<T, U: kısıt>" bildirimi; FPos "<" üzerinde. Türde "=" sonrası, metotta
/// parametreler saklanır.
procedure TParser.DeclareGeneric(const NameTok: TToken; IsFunc, IsClass, IsMethod: Boolean; Cls: TType);
var
  G: TGeneric;
  S: TSym;
  Key: string;
  R: TRoutine;
  Fwd: Boolean;
  I: Integer;
begin
  G := TGeneric.Create;
  G.Name := NameTok.Text;
  G.Tok := NameTok;
  G.UnitFile := FUnit;
  G.Toks := FToks;
  G.Cls := Cls;
  G.IsFunc := IsFunc;
  G.IsClass := IsClass;
  G.IsMethod := IsMethod;
  G.TypeScope := FScope;
  ExpectSym('<');
  repeat
    if IsSym('[') then
      while not AcceptSym(']') do
        Next;
    G.Names := G.Names + [ExpectIdent.Text];
    if AcceptSym(':') then
      SkipConstraints;
    if not AcceptSym(',') and not AcceptSym(';') then
      Break;
  until False;
  ExpectSym('>');
  Key := NameTok.Key + '`' + Length(G.Names).ToString;
  if not IsMethod then
    ExpectSym('=');
  G.Pos := FPos;
  if not TargetScope.TryGetValue(Key, S) or (S.Kind <> skGeneric) then
  begin
    S := TSym.Create(skGeneric, NameTok.Text);
    S.UnitFile := FUnit;
    S.Cls := Cls;
    S.Gens := TList<TGeneric>.Create;
    TargetScope.AddOrSetValue(Key, S);
  end;
  if not IsMethod and (S.Gens.Count > 0) then
  begin
    // Önceden "TFoo<T> = class;" yazılmıştı
    S.Gens[0].Pos := G.Pos;
    S.Gens[0].Names := G.Names;
  end
  else
    S.Gens.Add(G);
  if not IsMethod then
  begin
    Dec(FPos); // SkipDecl "=" işaretinden başlamalı
    SkipDecl;
    if not FUnit.IsLib then
      for I := G.Pos to FPos - 1 do
        if IsJsAttr(FToks, I, False) then
          Err(FToks.List[I], '[%s] cannot be used inside a generic type', [FToks.List[I].Text]);
    Exit;
  end;
  SkipDecl;
  R := TRoutine.Create('', FUnit);
  ParseDirectives(R, Fwd);
end;

/// Generic türün adında geçen biçim: System.Integer, Unit1.TFoo
/// TypeInfo ve ClassName'deki ad: birim adı yok, dıştaki tür var
function RttiName(T: TType): string;
begin
  Result := T.Name;
  if (T.Kind = tyPointer) and (Result = 'PChar') then
    Result := 'PWideChar';
  if (T.Kind = tyDynArray) and ((Result = '') or Result.StartsWith('TArray<')) then
    Exit('TArray<' + QualName(T.Elem) + '>');
  if Result = '' then
    if (T.Kind = tyPointer) and (T.Elem <> nil) and (T.Elem.Kind = tyChar) then
      Result := IfThen(T.Elem.Size = 1, 'PAnsiChar', 'PWideChar')
    else
      Result := ':1';
  if T.Outer <> nil then
    Result := RttiName(T.Outer) + '.' + Result;
end;

function QualName(T: TType): string;
begin
  if T.Kind = tyDynArray then
    Exit('System.TArray<' + QualName(T.Elem) + '>');
  Result := T.Title;
  if T.Outer <> nil then
    Result := QualName(T.Outer) + '.' + Result
  else if T.UnitFile <> nil then
    Result := T.UnitFile.Name + '.' + Result
  else
    Result := 'System.' + Result;
end;

function GenKey(const Args: TArray<TType>): string;
var
  T: TType;
begin
  Result := '';
  for T in Args do
    Result := Result + IntToHex(NativeInt(T)) + ',';
end;

function TParser.GenScope(G: TGeneric; const Args: TArray<TType>; Parent: TScope): TScope;
var
  I: Integer;
begin
  Result := TScope.Create(Parent);
  for I := 0 to High(Args) do
    Result.AddOrSetValue(LowerCase(G.Names[I]), TSym.Create(skType, G.Names[I], Args[I]));
end;

function TParser.SaveState: TState;
begin
  Result.Unit_ := FUnit; Result.Toks := FToks; Result.Pos := FPos; Result.Scope := FScope;
  Result.Cur := FCur; Result.Pre := FPre; Result.Pending := FPending;
  Result.Loops := FLoops; Result.Except_ := FExcept; Result.NoCall := FNoCall;
  FLoops := 0; FExcept := 0; FNoCall := False;
end;

procedure TParser.RestoreState(const S: TState);
begin
  FUnit := S.Unit_; FToks := S.Toks; FPos := S.Pos; FScope := S.Scope;
  FCur := S.Cur; FPre := S.Pre; FPending := S.Pending;
  FLoops := S.Loops; FExcept := S.Except_; FNoCall := S.NoCall;
end;

function TParser.Instantiate(G: TGeneric; Args: TArray<TType>; const At: TToken): TType;
var
  Key, K, N: string;
  St: TState;
  I: Integer;
  T: TType;
begin
  if Length(Args) <> Length(G.Names) then
    Err(At, '"%s" takes %d type parameters', [G.Name, Length(G.Names)]);
  Key := GenKey(Args);
  if G.Types.TryGetValue(Key, Result) then
    Exit;
  N := '';
  for T in Args do
    N := N + IfThen(N <> '', ',') + QualName(T);
  N := G.Name + '<' + N + '>';
  if G.Types.Count > 2000 then
    Err(At, '"%s" produces an infinite number of types', [G.Name]);
  St := SaveState;
  try
    FUnit := G.UnitFile;
    FToks := G.Toks;
    FPos := G.Pos;
    FCur := nil;
    FPre := nil;
    FPending := TList<TPair<TType, TToken>>.Create;
    I := FPos;
    if FToks.List[I].Key = 'packed' then
      Inc(I);
    K := FToks.List[I].Key;
    Result := nil;
    if K = 'class' then Result := TType.Create(tyClass, N, 4)
    else if K = 'interface' then Result := TType.Create(tyIntf, N, 4)
    else if K = 'record' then Result := TType.Create(tyRecord, N, 0)
    else if K = 'reference' then Result := TType.Create(tyRef, N, 4)
    else if (K = 'procedure') or (K = 'function') then Result := TType.Create(tyProc, N, 4);
    FScope := GenScope(G, Args, G.TypeScope);
    if Result <> nil then
    begin
      Result.Gen := G;
      Result.GenArgs := Args;
      Result.UnitFile := FUnit;
      Result.Outer := G.Cls;
      Result.Tok := G.Tok;
      Result.TypeScope := GenScope(G, Args, nil);
      G.Types.Add(Key, Result);
      FPre := Result;
    end;
    try
      T := ParseType(N);
      ResolvePending;
    except
      on E: ECompile do
      begin
        G.Types.Remove(Key);
        if G.UnitFile.IsLib and (At.FileName <> '') and not St.Unit_.IsLib then
          raise ECompile.CreateAt(At.FileName, At.Line, At.Col, Format('%s is not available. %s(%d): %s',
            [N, TPath.GetFileName(E.FileName), E.Line, E.Message]));
        raise;
      end;
    end;
    if Result = nil then
    begin
      Result := T;
      G.Types.Add(Key, Result);
    end;
  finally
    FPending.Free;
    RestoreState(St);
  end;
end;

/// Generic metodun verilen türlerle karşılığı
function TParser.InstRoutine(G: TGeneric; const Args: TArray<TType>; const At: TToken): TRoutine;
var
  Key: string;
  St: TState;
  Fwd: Boolean;
  B: TGenBody;
  R: TRoutine;
begin
  Key := GenKey(Args);
  if G.Routines.TryGetValue(Key, Result) then
    Exit;
  ParseImplementation(G.UnitFile);
  BindBodies(G.Cls);
  St := SaveState;
  try
    FUnit := G.UnitFile;
    FToks := G.Toks;
    FPos := G.Pos;
    FCur := nil;
    FScope := GenScope(G, Args, G.TypeScope);
    Result := TRoutine.Create(G.Name, FUnit);
    Result.Tok := G.Tok;
    ParseParams(Result, G.IsFunc);
    ExpectSym(';');
    ParseDirectives(Result, Fwd);
    Result.ClassMeth := G.IsClass;
    AddSelf(Result, G.Cls);
    Result.TypeScope := GenScope(G, Args, nil);
    Result.GenArgs := Args;
    G.Routines.Add(Key, Result);
    for B in G.Bodies do
    begin
      FToks := B.Toks;
      FPos := B.Pos;
      FScope := GenScope(G, Args, ClassScope(G.Cls, nil));
      Next;
      if IsSym('<') then
        ParseTypeArgs;
      R := TRoutine.Create(G.Name, FUnit);
      ParseParams(R, G.IsFunc);
      ExpectSym(';');
      ParseDirectives(R, Fwd);
      if SameProto(R, Result) and not Result.Overridden then
      begin
        for var I := 0 to High(R.Visible) do
          Result.Visible[I].Name := R.Visible[I].Name;
        Result.Src := FToks;
        Result.BodyPos := FPos;
        Result.Overridden := B.Over;
      end;
    end;
  finally
    RestoreState(St);
  end;
end;

/// Generic sınıfın implementation'daki metotlarını bu açılıma bağlar
procedure TParser.BindBodies(T: TType);
var
  St: TState;
  Parts: TArray<string>;
  P: TGenBody;
  X: TType;
  S: TSym;
  I: Integer;
  Fwd, Done: Boolean;
  R, D: TRoutine;
  G: TGeneric;
  N: TToken;
begin
  if T = nil then
    Exit;
  BindBodies(T.Outer);
  if T.Gen = nil then
    Exit;
  while T.Bound < T.Gen.Bodies.Count do
  begin
    P := T.Gen.Bodies[T.Bound];
    Inc(T.Bound);
    Parts := P.Key.Substring(1).Split(['.']);
    X := T;
    Done := False;
    for I := 0 to High(Parts) do
    begin
      if not X.Members.TryGetValue(Parts[I], S) then
        S := nil;
      if (S <> nil) and (S.Kind = skGeneric) then
      begin
        for G in S.Gens do
          G.Bodies.Add(TGenBody.Create(P.Key[1] + string.Join('.', Copy(Parts, I + 1)), P.Pos, P.Toks, P.Over));
        Done := True;
        Break;
      end;
      if I < High(Parts) then
        if (S <> nil) and (S.Kind = skType) then
          X := S.Typ
        else
          Err(P.Toks.List[P.Pos], '"%s" not found', [Parts[I]]);
    end;
    if Done then
      Continue;
    St := SaveState;
    try
      FUnit := T.Gen.UnitFile;
      FToks := P.Toks;
      FPos := P.Pos;
      FCur := nil;
      FScope := ClassScope(X, nil);
      N := Tok;
      Next;
      R := TRoutine.Create(N.Text, FUnit);
      R.Tok := N;
      ParseParams(R, P.Key[1] = 'f');
      ExpectSym(';');
      ParseDirectives(R, Fwd);
      D := BindMethod(X, Parts[High(Parts)], R);
      if D <> nil then
      begin
        if not D.Overridden then
        begin
          D.Src := FToks;
          D.BodyPos := FPos;
          D.Overridden := P.Over;
        end;
      end
      else if not FUnit.IsLib or FUnit.Own or P.Over then
        Err(N, '%s does not declare "%s" with these parameters', [X.Title, N.Text]);
    finally
      RestoreState(St);
    end;
  end;
end;

/// Tür parametreleri yazılmamış çağrıda onları değerlerden bulur
function TParser.Infer(G: TGeneric; const Args: TArray<TExpr>; out Types: TArray<TType>): Boolean;
var
  St: TState;
  A, I: Integer;

  function Plain(T: TType): TType;
  begin
    Result := T;
    if T = tSoft then Result := tInteger
    else if T.Kind = tyStr then Result := tString
    else if T.Kind in [tyNil, tyArrLit, tyFunc, tyVoid] then Result := nil;
  end;

  /// FPos'taki tür yazımını T ile eşler, yazımın sonrasında durur
  procedure Unify(T: TType);
  var
    J, N: Integer;
    K: string;
  begin
    K := Tok.Key;
    if T <> nil then
      T := Plain(T);
    if IsKw('array') then
    begin
      Next;
      Next;
      if T <> nil then
        T := T.Elem;
      Unify(T);
      Exit;
    end;
    Next;
    for J := 0 to High(G.Names) do
      if SameText(G.Names[J], K) and not IsSym('.') then
      begin
        if Types[J] = nil then
          Types[J] := T;
        Exit;
      end;
    while AcceptSym('.') do
      Next;
    if not AcceptSym('<') then
      Exit;
    N := 0;
    repeat
      if (T <> nil) and (K = 'tarray') and (T.Elem <> nil) then
        Unify(T.Elem)
      else if (T <> nil) and (N < Length(T.GenArgs)) and SameText(T.Gen.Name, K) then
        Unify(T.GenArgs[N])
      else
        Unify(nil);
      Inc(N);
    until not AcceptSym(',');
    ExpectSym('>');
  end;

var
  Names, Start: Integer;
  T: TType;
begin
  SetLength(Types, Length(G.Names));
  for I := 0 to High(Types) do
    Types[I] := nil;
  St := SaveState;
  try
    FUnit := G.UnitFile;
    FToks := G.Toks;
    FPos := G.Pos;
    A := 0;
    if AcceptSym('(') then
      while not IsSym(')') and (Tok.Kind <> tkEOF) do
      begin
        if IsKw('const') or IsKw('var') or IsWord('out') and (PeekKey <> ':') and (PeekKey <> ',') then
          Next;
        Names := 0;
        repeat
          Next;
          Inc(Names);
        until not AcceptSym(',');
        ExpectSym(':');
        Start := FPos;
        for I := 1 to Names do
        begin
          FPos := Start;
          T := nil;
          if A < Length(Args) then
            if Args[A].Kind = ekRefOf then T := nil else T := Args[A].Decl;
          Unify(T);
          Inc(A);
        end;
        while not IsSym(';') and not IsSym(')') and (Tok.Kind <> tkEOF) do
          Next;
        AcceptSym(';');
      end;
  finally
    RestoreState(St);
  end;
  Result := True;
  for T in Types do
    Result := Result and (T <> nil);
end;

{ --- fonksiyon başlıkları --- }

function TParser.ParseHeading(IsFunc: Boolean): TRoutine;
var
  T: TToken;
begin
  T := ExpectIdent;
  if IsSym('<') then
    Err(T, 'a generic function can only be written inside a class or record');
  Result := TRoutine.Create(T.Text, FUnit);
  Result.Tok := T;
  ParseParams(Result, IsFunc);
end;

/// (a, b: Tür; var c: Tür = değer): Sonuç. Özelliklerde köşeli ayraç içindedir.
procedure TParser.ParseParams(R: TRoutine; IsFunc: Boolean);
var
  N: TToken;
  Close: string;
  Ref, AnyConst: Boolean;
  Names: TArray<TToken>;
  Mode: TParamMode;
  P: TSym;
  PT: TType;
  Def: TExpr;
begin
  if IsSym('(') or IsSym('[') then
  begin
    Close := IfThen(IsSym('('), ')', ']');
    Next;
    while not IsSym(Close) do
    begin
      Ref := False;
      AnyConst := False;
      while IsSym('[') do // [ref]
        while not AcceptSym(']') do
        begin
          Ref := Ref or (Tok.Key = 'ref');
          Next;
        end;
      Mode := pmValue;
      if AcceptKw('const') then Mode := pmConst
      else if AcceptKw('var') then Mode := pmVar
      else if IsWord('out') and (FToks.List[FPos + 1].Kind = tkIdent) then
      begin
        Next;
        Mode := pmOut;
      end;
      while IsSym('[') do
        while not AcceptSym(']') do
        begin
          Ref := Ref or (Tok.Key = 'ref');
          Next;
        end;
      Names := [];
      repeat
        Names := Names + [ExpectIdent];
      until not AcceptSym(',');
      if not AcceptSym(':') then
      begin
        if Mode = pmValue then
          Err(Names[0], 'the parameter needs a type');
        PT := TType.Create(tyUntyped, 'untyped', 4);
      end
      else if IsKw('array') and (PeekKey = 'of') then
      begin
        Next;
        Next;
        if AcceptKw('const') then
        begin
          PT := OpenOf(SysType('tvarrec'));
          AnyConst := True;
        end
        else
          PT := OpenOf(ParseType(''));
      end
      else
        PT := ParseType('');
      Def := nil;
      if AcceptSym('=') then
        Def := Coerce(ConstExpr, PT);
      for N in Names do
      begin
        P := TSym.Create(skVar, N.Text, PT);
        P.IsParam := True;
        P.Mode := Mode;
        P.ReadOnly := (Mode = pmConst) or (Mode = pmValue) and (PT.Kind = tyOpenArray);
        P.Default := Def;
        P.AnyConst := AnyConst;
        P.ConstRef := Ref and (Mode = pmConst) and PT.IsScalar;
        if P.ConstRef then
          P.Mode := pmVar;
        P.Owner := R;
        P.UnitFile := FUnit;
        R.Params.Add(P);
        if PT.Kind = tyOpenArray then
        begin
          P.HighSym := TSym.Create(skVar, N.Text + '$high', tInteger);
          P.HighSym.IsParam := True;
          P.HighSym.Hidden := True;
          P.HighSym.Owner := R;
          P.HighSym.UnitFile := FUnit;
          R.Params.Add(P.HighSym);
        end;
      end;
      if not AcceptSym(';') then
        Break;
    end;
    ExpectSym(Close);
  end;
  if IsFunc and AcceptSym(':') then
    R.ResultType := ParseType('');
end;

procedure TParser.ParseDirectives(R: TRoutine; out IsForward: Boolean);
var
  K: string;
begin
  IsForward := False;
  while True do
  begin
    K := Tok.Key;
    if (Tok.Kind = tkSym) or (Tok.Kind = tkEOF) then
      Break;
    if (Tok.Kind = tkIdent) and MatchStr(PeekKey, [':', ',', '=']) then
      Break; // aynı adlı bir alan
    if K = 'forward' then
    begin
      Next;
      IsForward := True;
    end
    else if (K = 'virtual') or (K = 'dynamic') then
    begin
      Next;
      R.Slot := -2;
    end
    else if K = 'override' then
    begin
      Next;
      R.Slot := -3;
    end
    else if K = 'abstract' then
    begin
      Next;
      R.Abstract_ := True;
    end
    else if K = 'overload' then
    begin
      Next;
      R.Overload := True;
    end
    else if K = 'static' then
    begin
      Next;
      R.Static := True;
    end
    else if K = 'reintroduce' then
      Next
    else if K = 'message' then
    begin
      Next;
      ConstExpr;
    end
    else if K = 'external' then
    begin
      R.ExtModule := 'env';
      R.ExtName := R.Name;
      Next;
      if Tok.Kind = tkStr then
      begin
        R.ExtModule := Tok.Text;
        Next;
      end;
      if IsWord('name') then
      begin
        Next;
        R.ExtName := Tok.Text;
        Next;
      end;
      if IsWord('delayed') then // masaüstü: DLL ancak çağrılınca aranır
        Next;
      if R.ExtModule.ToLower.EndsWith('.dll') and not FUnit.IsLib then
        Err(R.Tok, 'external DLL ("%s") does not work in the browser.%s', [R.ExtModule, TIP]);
    end
    else if MatchStr(K, ['stdcall', 'cdecl', 'varargs', 'register', 'pascal', 'safecall',
              'winapi', 'inline', 'assembler', 'export', 'platform', 'experimental',
              'library', 'local', 'far', 'near', 'noreturn', 'final', 'unsafe']) then
      Next
    else if K = 'deprecated' then
    begin
      Next;
      if Tok.Kind = tkStr then
        Next;
    end
    else
      Break;
    if not AcceptSym(';') and (Tok.Kind = tkSym) then
      ExpectSym(';');
  end;
end;

function TParser.SameParams(A, B: TRoutine): Boolean;
var
  I: Integer;
  X, Y: TArray<TSym>;
begin
  X := A.Visible;
  Y := B.Visible;
  if Length(X) <> Length(Y) then
    Exit(False);
  for I := 0 to High(X) do
    if (X[I].Typ <> Y[I].Typ) and not ((X[I].Typ.Kind = tyUntyped) and (Y[I].Typ.Kind = tyUntyped)) or
       (X[I].IsRef <> Y[I].IsRef) or ((X[I].Mode in [pmVar, pmOut]) <> (Y[I].Mode in [pmVar, pmOut])) then
      Exit(False);
  Result := True;
end;

/// Birim düzeyinde fonksiyon: başlık, varsa gövdenin yeri.
procedure TParser.ParseRoutine(Impl: Boolean);
var
  Start, I: Integer;
  IsFunc, IsForward, Method, NoBody: Boolean;
  Js: TJsAttr;
  R, D: TRoutine;
  NameTok: TToken;
  S: TSym;
  DeclPos: Integer;
  Msg: string;
begin
  Start := FPos;
  Js := TakeJs;
  R := nil;
  IsForward := False;
  Method := AcceptKw('class');
  IsFunc := IsKw('function');
  Method := Method or IsKw('constructor') or IsKw('destructor');
  IsFunc := IsFunc or IsWord('operator');
  Next;
  NameTok := Tok;
  Method := Method or ((PeekKey = '.') or (PeekKey = '<'));
  try
    if Method then
    begin
      if Js.Kind <> jsNone then
        Report(ECompile.CreateAt(Js.Tok.FileName, Js.Tok.Line, Js.Tok.Col,
          Format('write [%s] on the declaration inside the class, not on the method body', [Js.Tok.Text])));
      ParseMethodBody(Start, IsFunc);
      Exit;
    end;
    R := ParseHeading(IsFunc);
    ExpectSym(';');
    ParseDirectives(R, IsForward);
  except
    on E: ECompile do
    begin
      if FOverride or FUnit.Own then
        raise;
      if not FUnit.IsLib then
        Report(E);
      // Gövdesi geçilen tanım, aynı addaki kullanılabilir olanları gizlemesin
      if not Method and (NameTok.Kind = tkIdent) and
         not (Impl and FUnit.Intf.ContainsKey(NameTok.Key)) then
        DeclareUnsupported(NameTok, E.Message);
      FPos := Start;
      SkipDecl;
      R := TRoutine.Create('', FUnit);
      DeclPos := FPos;
      try
        ParseDirectives(R, IsForward);
      except
        on ECompile do
        begin
          FPos := DeclPos;
          SkipDecl;
        end;
      end;
      if Impl and not IsForward and not R.IsExternal then
        TrySkipBody;
      Exit;
    end;
  end;

  NoBody := not Impl or IsForward or R.IsExternal;

  // Daha önce bildirilmiş mi
  D := nil;
  S := nil;
  if not FUnit.Impl.TryGetValue(NameTok.Key, S) then
    FUnit.Intf.TryGetValue(NameTok.Key, S);
  if (S <> nil) and (S.Kind = skRoutine) and Impl then
  begin
    for I := 0 to S.Routines.Count - 1 do
      if SameParams(S.Routines[I], R) then
        D := S.Routines[I];
    if (D = nil) and (S.Routines.Count = 1) and (R.Params.Count = 0) and (R.ResultType = nil) then
      D := S.Routines[0]; // gövdede parametreler yinelenmemiş
  end;
  if D <> nil then
  begin
    // Parametre adları gövdedekiyle aynı olmalı, varsayılan değerler bildirimden gelir
    if R.Visible <> nil then
      for I := 0 to High(D.Visible) do
        D.Visible[I].Name := R.Visible[I].Name;
    if R.IsExternal and not D.JsImport then
    begin
      D.ExtModule := R.ExtModule;
      D.ExtName := R.ExtName;
    end;
    R := D;
  end
  else
  begin
    if (S = nil) or (S.Kind <> skRoutine) then
    begin
      if (S <> nil) and (S.Kind <> skUnsupported) and not FUnit.IsLib then
        Report(ECompile.CreateAt(NameTok.FileName, NameTok.Line, NameTok.Col,
          Format('identifier redeclared: "%s"', [NameTok.Text])));
      Msg := '';
      if (S <> nil) and (S.Kind = skUnsupported) and not AnsiOnly(S.Msg) then
        Msg := S.Msg;
      S := TSym.Create(skRoutine, NameTok.Text);
      S.Msg := Msg;
      S.Routines := TList<TRoutine>.Create;
      S.UnitFile := FUnit;
      TargetScope.AddOrSetValue(NameTok.Key, S);
    end;
    S.Routines.Add(R);
    FUnit.Routines.Add(R);
  end;

  if Js.Kind <> jsNone then
    try
      ApplyJs(Js, R);
    except
      on E: ECompile do
        Report(E);
    end;
  if NoBody then
    Exit;
  if (R.BodyPos >= 0) and not R.Overridden and not FUnit.IsLib then
    Report(ECompile.CreateAt(NameTok.FileName, NameTok.Line, NameTok.Col,
      Format('"%s" is implemented twice', [NameTok.Text])));
  Start := FPos;
  if TrySkipBody and not R.Overridden then
  begin
    R.Src := FToks;
    R.BodyPos := Start;
  end;
end;

{ --- gövdeler --- }

/// Dosya işleri derlenir ama tarayıcıda dosya yoktur: kullanıcı bunu derlerken görsün
procedure TParser.FileWarning(R: TRoutine; const At: TToken);
begin
  if MatchText(R.Name, ['FileExists', 'DirectoryExists']) and SameText(R.UnitFile.Name, 'System.SysUtils') then
    FLog(Format('%s(%d,%d): warning DW101: %s always returns False in WASM; the browser has no file system',
      [At.FileName, At.Line, At.Col, R.Name]))
  else if SameText(R.UnitFile.Name, 'System.Classes') and (R.Cls <> nil) and
          (MatchText(R.Name, ['LoadFromFile', 'SaveToFile']) or
           SameText(R.Cls.Name, 'TFileStream') and SameText(R.Name, 'Create')) then
    FLog(Format('%s(%d,%d): warning DW101: %s.%s raises an exception in WASM; the browser has no file system',
      [At.FileName, At.Line, At.Col, R.Cls.Name, R.Name]));
end;

procedure TParser.NeedBody(R: TRoutine; const At: TToken);
var
  St: TState;
begin
  if (FUnit <> nil) and not FUnit.IsLib and R.UnitFile.IsLib and (At.FileName <> '') then
    FileWarning(R, At);
  if R.Parsed or R.IsExternal then
    Exit;
  ParseImplementation(R.UnitFile);
  if R.BodyPos < 0 then
    BindBodies(R.Cls);
  if R.Abstract_ then
    Err(At, '"%s.%s" abstract', [R.Cls.Title, R.Name]);
  if R.BodyPos < 0 then
    if R.UnitFile.IsLib then
      Err(At, '"%s" (%s) is not available in WASM: Delphi only has a Windows/Linux version of it.%s',
        [R.Name, R.UnitFile.Name, TIP])
    else
      Err(R.Tok, '"%s" is declared but has no body', [R.Name]);
  R.Parsed := True;
  St := SaveState;
  try
    FUnit := R.UnitFile;
    FToks := R.Src;
    FPos := R.BodyPos;
    FScope := nil;
    FCur := nil;
    try
      BodyAt(R);
    except
      on E: ECompile do
        if R.UnitFile.IsLib and (At.FileName <> '') then
          raise ECompile.CreateAt(At.FileName, At.Line, At.Col,
            Format('"%s" could not be compiled to WASM. %s(%d): %s', [R.Name,
              TPath.GetFileName(E.FileName), E.Line, E.Message]))
        else
          raise;
    end;
  finally
    RestoreState(St);
  end;
end;

/// FPos yerel bildirimlerin başında (veya initialization/begin üzerinde).
procedure TParser.BodyAt(R: TRoutine);
var
  First: TToken;
  P: TSym;
  SaveScope: TScope;
  SaveCur: TRoutine;
  SaveLoops, SaveExcept: Integer;
  N: TPair<string, TSym>;
  Lab: TLabel;
begin
  SaveScope := FScope;
  SaveCur := FCur;
  SaveLoops := FLoops; SaveExcept := FExcept;
  FLoops := 0; FExcept := 0;
  if (R.Cls <> nil) and (FScope = nil) then
  begin
    FScope := ClassScope(R.Cls, R.SelfSym);
    if R.TypeScope <> nil then
    begin
      FScope := TScope.Create(FScope);
      for N in R.TypeScope do
        FScope.Add(N.Key, N.Value);
    end;
  end;
  R.Scope := TScope.Create(FScope);
  FScope := R.Scope;
  FCur := R;
  try
    for P in R.Params do
      Declare(P, R.Tok);
    if R.ResultType <> nil then
    begin
      R.ResultSym := TSym.Create(skVar, 'Result', R.ResultType);
      R.ResultSym.Owner := R;
      if not R.ResultType.IsScalar then
      begin
        // Çağıran, sonucun yazılacağı adresi verir
        R.ResultSym.IsParam := True;
        R.ResultSym.Mode := pmVar;
      end;
      FScope.AddOrSetValue('result', R.ResultSym);
    end;
    while not IsKw('begin') and not IsKw('initialization') do
    begin
      NoJs;
      if IsKw('const') then
        ParseConstSection
      else if IsKw('type') then
        ParseTypeSection
      else if IsKw('var') then
        ParseVarSection
      else if IsKw('procedure') or IsKw('function') then
        ParseNested
      else if IsKw('asm') then
        Err(Tok, 'assembler (asm) does not work in WASM.' + TIP)
      else if IsKw('label') then
      begin
        if R.Labels = nil then
          R.Labels := TDictionary<string, TLabel>.Create;
        repeat
          Next;
          Lab := TLabel.Create;
          Lab.Name := Tok.Text;
          if not (Tok.Kind in [tkIdent, tkInt]) then
            Err(Tok, 'label name expected but "%s" found', [Tok.Text]);
          R.Labels.AddOrSetValue(Tok.Key, Lab);
          Next;
        until not IsSym(',');
        ExpectSym(';');
      end
      else
        Err(Tok, '"begin" expected but "%s" found', [Tok.Text]);
    end;
    First := Tok;
    Next;
    R.Body := ParseBlock(['end', 'finalization']);
    R.Body.Tok := First;
    Next;
  finally
    FScope := SaveScope;
    FCur := SaveCur;
    FLoops := SaveLoops; FExcept := SaveExcept;
  end;
end;

procedure TParser.ParseNested;
var
  IsFunc, IsForward: Boolean;
  R, N, Old: TRoutine;
  S: TSym;
begin
  IsFunc := IsKw('function');
  Next;
  R := ParseHeading(IsFunc);
  ExpectSym(';');
  ParseDirectives(R, IsForward);
  R.Parent := FCur;
  R.Level := FCur.Level + 1;
  FCur.HasNested := True;
  if not FScope.TryGetValue(LowerCase(R.Name), S) or (S.Kind <> skRoutine) then
    S := nil;
  Old := nil;
  if S <> nil then
    for N in S.Routines do
      if (N.BodyPos < 0) and (SameParams(N, R) or (R.Params.Count = 0)) then
        Old := N;
  if Old <> nil then
    R := Old // forward ile bildirilmişti
  else if (S <> nil) and R.Overload then
    S.Routines.Add(R)
  else
  begin
    S := TSym.Create(skRoutine, R.Name);
    S.Routines := TList<TRoutine>.Create;
    S.Routines.Add(R);
    Declare(S, R.Tok);
  end;
  if IsForward then
  begin
    R.BodyPos := -1;
    Exit;
  end;
  R.Src := FToks;
  R.BodyPos := FPos;
  R.Parsed := True;
  BodyAt(R);
  ExpectSym(';');
end;

{ --- metin, dizi ve küme ifadeleri --- }

function TParser.RtlCall(const Name: string; const Args: TArray<TExpr>; T: TType;
  const At: TToken): TExpr;
begin
  Result := NewExpr(ekCall, T, At);
  Result.Routine := RtlRoutine(Name);
  Result.Args := Args;
end;

function TParser.TypeInfoExpr(T: TType; const At: TToken): TExpr;
begin
  Result := NewExpr(ekTypeInfo, tPtr, At);
  Result.Sym := TSym.Create(skType, '', T);
end;

function TParser.Intrin(I: TIntrinsic; T: TType; A: TExpr; const At: TToken): TExpr;
begin
  Result := NewExpr(ekIntr, T, At);
  Result.Intr := I;
  Result.A := A;
end;

function TParser.LengthExpr(E: TExpr; const At: TToken): TExpr;
begin
  case E.Typ.Kind of
    tyStr: Result := IntConst(Length(E.Val.S), At);
    tyArray:
      if E.Typ.Short then
      begin
        Result := NewExpr(ekIndex, tAnsiChar, At);
        Result.A := E;
        Result.B := IntConst(0, At);
        Result := Conv(Result, tInteger);
      end
      else
        Result := IntConst(E.Typ.Index.Hi - E.Typ.Index.Lo + 1, At);
    tyOpenArray: Result := Conv(MkBin(opAdd, E.B, IntConst(1, At), At), tInteger);
    tyString, tyAnsi, tyDynArray: Result := Intrin(inLength, tInteger, E, At);
    tyPointer:
      if (E.Typ.Elem = tChar) or (E.Typ.Elem = tAnsiChar) then
        Result := RtlCall('_PCharLen', [E, IntConst(E.Typ.Elem.Size, At)], tInteger, At)
      else
      begin
        Err(At, 'Length expects a string or array, but %s found', [E.Typ.Title]);
        Result := nil;
      end;
  else
    Err(At, 'Length expects a string or array, but %s found', [E.Typ.Title]);
    Result := nil;
  end;
end;

function TParser.IsText(E: TExpr): Boolean;
begin
  Result := (E.Typ.Kind in [tyStr, tyString, tyAnsi, tyChar]) or E.Typ.Short;
end;

/// AnsiString türleri, AnsiChar ve string[N]
function TParser.IsAnsi(E: TExpr): Boolean;
begin
  Result := (E.Typ.Kind = tyAnsi) or (E.Typ.Kind = tyChar) and (E.Typ.Size = 1) or E.Typ.Short;
end;

/// Kod sayfası tabloları SysUtils'te durur; kullanıcı yazmadıysa birim yüklenir
function TParser.AnsiCall(const Name: string; const Args: TArray<TExpr>; T: TType; const At: TToken): TExpr;
var
  R: TRoutine;
begin
  R := SysUtilsRoutine(Name);
  if R = nil then
  begin
    LoadUnit(At, 'System.SysUtils', '', FSystem);
    R := SysUtilsRoutine(Name);
  end;
  Result := NewExpr(ekCall, T, At);
  Result.Routine := R;
  Result.Args := Args;
end;

/// Metin sabitinin T'nin kod sayfasındaki baytları
function TParser.AnsiConst(const S: string; T: TType; const At: TToken): TExpr;
var
  Enc: TEncoding;
  B: Byte;
  CP: Integer;
begin
  CP := T.Base;
  if (T.Kind <> tyAnsi) or (CP = $FFFF) then
    CP := DefaultSystemCodePage;
  Result := NewExpr(ekConst, T, At);
  Result.Val.CP := CP;
  Enc := TMBCSEncoding.Create(CP);
  try
    for B in Enc.GetBytes(S) do
      Result.Val.S := Result.Val.S + Char(B);
  finally
    Enc.Free;
  end;
end;

/// Metin değerini T türündeki AnsiString'e çevirir; çevrilemezse nil
function TParser.ToAnsiStr(E: TExpr; T: TType): TExpr;
var
  S: TType;
  CP: TExpr;
  N: Integer;
begin
  S := E.Typ;
  N := T.Base;
  if N = $FFFF then
    N := DefaultSystemCodePage;
  CP := IntConst(N, E.Tok);
  if S.Kind = tyAnsi then
  begin
    // RawByteString ile alışverişte baytlara dokunulmaz
    if (S.Base = T.Base) or (S.Base = $FFFF) or (T.Base = $FFFF) then
      Exit(Conv(E, T));
    if E.Kind = ekConst then
      Exit(AnsiConst(TextOf(E), T, E.Tok));
    Exit(AnsiCall('_AnsiToCP', [E, CP], T, E.Tok));
  end;
  if S.Short then
  begin
    if IsLValue(E) then
      TakeAddress(E);
    Result := NewExpr(ekAddr, tPtr, E.Tok);
    Result.A := E;
    Exit(RtlCall('_AnsiFromShort', [Result, CP], T, E.Tok));
  end;
  if (S.Kind = tyStr) or (S.Kind = tyChar) and (E.Kind = ekConst) then
    Exit(AnsiConst(TextOf(E), T, E.Tok));
  if (S.Kind = tyChar) and (S.Size = 1) then
    Exit(RtlCall('_AnsiFromChar', [E, CP], T, E.Tok));
  if S.Kind in [tyString, tyChar] then
    Exit(AnsiCall('_AnsiFromStr', [Coerce(E, tString), CP], T, E.Tok));
  if (S.Kind = tyPointer) and (S.Elem = tAnsiChar) then
    Exit(RtlCall('_AnsiFromBuf', [E, IntConst(MaxInt, E.Tok), CP], T, E.Tok));
  if (S.Kind = tyPointer) and (S.Elem = tChar) then
    Exit(AnsiCall('_AnsiFromStr', [Coerce(E, tString), CP], T, E.Tok));
  if (S.Kind = tyArray) and (S.Elem = tAnsiChar) and (S.Index.Lo = 0) then
  begin
    TakeAddress(E);
    Result := NewExpr(ekAddr, tPtr, E.Tok);
    Result.A := E;
    Exit(RtlCall('_AnsiFromBuf', [Result, IntConst(S.Index.Hi + 1, E.Tok), CP], T, E.Tok));
  end;
  Result := nil;
end;

/// Metin değerinden string[N]: ara yerden hemen kopyalanır
function TParser.ToShort(E: TExpr; T: TType): TExpr;
var
  X: TExpr;
begin
  X := ToAnsiStr(E, tAnsi);
  if X = nil then
    Exit(nil);
  Result := NewExpr(ekDeref, T, E.Tok);
  Result.A := RtlCall('_ShortBuf', [X, IntConst(T.Index.Hi, E.Tok)], PointerTo(T), E.Tok);
  X := Result;
  Result := NewExpr(ekTemp, T, E.Tok);
  Result.A := X;
end;

/// İki yanı da T türünde AnsiString olan işlem
function TParser.MkAnsiText(Op: TOp; A, B: TExpr; T: TType; const At: TToken): TExpr;

  function Empty(E: TExpr): Boolean;
  begin
    Result := (E.Typ.Kind = tyStr) and (E.Val.S = '');
  end;

begin
  if Op = opAdd then
  begin
    if Empty(B) and (A.Typ.Kind = tyAnsi) then
      Exit(A);
    if Empty(A) and (B.Typ.Kind = tyAnsi) then
      Exit(B);
    Exit(RtlCall('_AnsiJoin', [ToAnsiStr(A, T), ToAnsiStr(B, T)], T, At));
  end;
  if (Op in [opEQ, opNE]) and (Empty(A) or Empty(B)) then
  begin
    if Empty(A) then
      A := B;
    Exit(MkBin(Op, Conv(ToAnsiStr(A, T), tPtr), NewExpr(ekConst, tNilType, At), At));
  end;
  A := ToAnsiStr(A, T);
  B := ToAnsiStr(B, T);
  if T = tRaw then
    Result := AnsiCall('_AnsiCompareAny', [A, B], tInteger, At)
  else
    Result := RtlCall('_AnsiCompare', [A, B], tInteger, At);
  Result := MkBin(Op, Result, IntConst(0, At), At);
end;

/// Sabit metnin veya karakterin içeriği
function TParser.TextOf(E: TExpr): string;
var
  Enc: TEncoding;
  B: TBytes;
  C: Char;
begin
  if E.Typ.Kind = tyChar then
    if (E.Typ.Size = 2) or (E.Val.I < 128) then
      Exit(Char(E.Val.I))
    else
      Exit(TEncoding.ANSI.GetString([Byte(E.Val.I)]));
  if E.Val.CP = 0 then
    Exit(E.Val.S);
  for C in E.Val.S do
    B := B + [Byte(C)];
  Enc := TMBCSEncoding.Create(E.Val.CP);
  try
    Result := Enc.GetString(B);
  finally
    Enc.Free;
  end;
end;

/// Birleştirmede parça: tek harfli sabit karakter olarak eklenir
function TParser.TextLeaf(E: TExpr): TExpr;
begin
  if IsAnsi(E) then
    Exit(Coerce(E, tString));
  if E.Typ.Kind <> tyStr then
    Exit(E);
  if Length(E.Val.S) = 1 then
    Result := OrdConst(Ord(E.Val.S[1]), tChar, E.Tok)
  else
    Result := Coerce(E, tString);
end;

function TParser.MkText(Op: TOp; A, B: TExpr; const At: TToken): TExpr;
var
  X, Y: string;
  Cmp: Integer;
  ConstA, ConstB: Boolean;

  /// AnsiString'e uyum sağlayan sabit
  function Plain(E: TExpr): Boolean;
  begin
    Result := (E.Typ.Kind = tyStr) or (E.Kind = ekConst) and (E.Typ.Kind = tyChar);
  end;

  function PageOf(E: TExpr): Integer;
  begin
    if E.Typ.Kind = tyAnsi then
      Result := E.Typ.Base
    else
      Result := tAnsi.Base;
  end;

var
  T: TType;
begin
  if (IsAnsi(A) or IsAnsi(B)) and (IsAnsi(A) or Plain(A)) and (IsAnsi(B) or Plain(B)) then
  begin
    T := tAnsi;
    if not IsAnsi(B) then
    begin
      if A.Typ.Kind = tyAnsi then T := A.Typ;
    end
    else if not IsAnsi(A) then
    begin
      if B.Typ.Kind = tyAnsi then T := B.Typ;
    end
    else if (PageOf(A) = $FFFF) or (PageOf(B) = $FFFF) then
      T := tRaw
    else if PageOf(A) <> PageOf(B) then
      T := nil // farklı kod sayfaları Unicode üzerinden birleşir
    else if A.Typ.Kind = tyAnsi then
      T := A.Typ
    else if B.Typ.Kind = tyAnsi then
      T := B.Typ;
    if T <> nil then
      Exit(MkAnsiText(Op, A, B, T, At));
  end;
  if IsAnsi(A) then
    A := Coerce(A, tString);
  if IsAnsi(B) then
    B := Coerce(B, tString);
  ConstA := A.Kind = ekConst;
  ConstB := B.Kind = ekConst;
  if ConstA then
    X := TextOf(A);
  if ConstB then
    Y := TextOf(B);
  if Op = opAdd then
  begin
    if ConstA and ConstB then
    begin
      Result := NewExpr(ekConst, tStrLit, At);
      Result.Val.S := X + Y;
      Exit;
    end;
    // Boş metin eklemek bir şey değiştirmez
    if ConstA and (X = '') and (B.Typ.Kind = tyString) then
      Exit(B);
    if ConstB and (Y = '') and (A.Typ.Kind = tyString) then
      Exit(A);
    Result := NewExpr(ekBin, tString, At);
    Result.Op := opAdd;
    Result.A := TextLeaf(A);
    Result.B := TextLeaf(B);
    Exit;
  end;
  if ConstA and ConstB then
  begin
    Cmp := CompareStr(X, Y);
    case Op of
      opEQ: Exit(BoolConst(Cmp = 0, At));
      opNE: Exit(BoolConst(Cmp <> 0, At));
      opLT: Exit(BoolConst(Cmp < 0, At));
      opLE: Exit(BoolConst(Cmp <= 0, At));
      opGT: Exit(BoolConst(Cmp > 0, At));
    else
      Exit(BoolConst(Cmp >= 0, At));
    end;
  end;
  if Op in [opEQ, opNE] then
  begin
    // Boş metnin adresi 0'dır
    if ConstB and (Y = '') and (A.Typ.Kind = tyString) then
      Exit(MkBin(Op, Conv(A, tPtr), NewExpr(ekConst, tNilType, At), At));
    if ConstA and (X = '') and (B.Typ.Kind = tyString) then
      Exit(MkBin(Op, Conv(B, tPtr), NewExpr(ekConst, tNilType, At), At));
    Result := RtlCall('_StrEqual', [Coerce(A, tString), Coerce(B, tString)], tBool, At);
    if Op = opNE then
      Result := MkNot(Result, At);
    Exit;
  end;
  Result := MkBin(Op, RtlCall('_StrCompare', [Coerce(A, tString), Coerce(B, tString)], tInteger, At),
    IntConst(0, At), At);
end;

/// 255'ten büyük harf AnsiChar'a Windows'un kod sayfasıyla iner
function TParser.ToAnsi(C: Char): Byte;
var
  B: TBytes;
begin
  if Ord(C) < 128 then
    Exit(Ord(C));
  // Delphi'nin birimleri Windows-1252 ile yazılmıştır
  if FUnit.IsLib and (C <= #$FF) then
    Exit(Ord(C));
  B := TEncoding.ANSI.GetBytes(C);
  if Length(B) <> 1 then
    Exit(Ord('?'));
  Result := B[0];
end;

/// [a, b, c] yazımını hedefin türüne çevirir
function TParser.CoerceLit(E: TExpr; T: TType): TExpr;
var
  I: Integer;
  Mask: TBits;
  V: Int64;
  Lo, Hi, X, Bit: TExpr;
  More: TArray<TExpr>;

  function Elem(A: TExpr): TExpr;
  begin
    if (A.Typ.Kind = tyStr) and (T.Elem.Kind = tyChar) then
      A := Coerce(A, T.Elem);
    if (A.Typ.Kind <> T.Elem.Kind) or (A.Typ.Kind = tyEnum) and (A.Typ.Root <> T.Elem.Root) then
      Err(A.Tok, 'the set element must be %s, but %s found', [T.Elem.Title, A.Typ.Title]);
    if A.Typ.Kind = tyChar then
      if A.Kind <> ekConst then
        A := Conv(A, tAnsiChar)
      else if A.Val.I > 255 then
        A := OrdConst(ToAnsi(Char(A.Val.I)), tAnsiChar, A.Tok);
    if (A.Kind = ekConst) and ((A.Val.I < T.Elem.Lo) or (A.Val.I > T.Elem.Hi)) then
      Err(A.Tok, 'the set element must be between %d and %d', [T.Elem.Lo, T.Elem.Hi]);
    Result := A;
  end;

begin
  case T.Kind of
    tyDynArray, tyOpenArray:
      begin
        Result := NewExpr(ekArrayLit, T, E.Tok);
        SetLength(Result.Args, Length(E.Args));
        for I := 0 to Length(E.Args) div 2 - 1 do
        begin
          if E.Args[I * 2 + 1] <> nil then
            Err(E.Args[I * 2].Tok, 'the range a..b cannot be used in an array');
          Result.Args[I * 2] := Coerce(E.Args[I * 2], T.Elem);
        end;
      end;
    tySet:
      begin
        Mask := [];
        More := [];
        Result := nil;
        for I := 0 to Length(E.Args) div 2 - 1 do
        begin
          Lo := Elem(E.Args[I * 2]);
          Hi := E.Args[I * 2 + 1];
          if Hi <> nil then
            Hi := Elem(Hi);
          if (Lo.Kind = ekConst) and ((Hi = nil) or (Hi.Kind = ekConst)) then
          begin
            if Hi = nil then
              Hi := Lo;
            V := Lo.Val.I;
            while V <= Hi.Val.I do
            begin
              Include(Mask, V);
              Inc(V);
            end;
            Continue;
          end;
          X := MkBin(opSub, Conv(Lo, tInteger), IntConst(T.Base, E.Tok), E.Tok);
          if Hi = nil then
            Bit := nil
          else
            Bit := MkBin(opSub, Conv(Hi, tInteger), IntConst(T.Base, E.Tok), E.Tok);
          if not T.IsScalar then
          begin
            More := More + [X, Bit];
            Continue;
          end;
          if Bit = nil then
            Bit := RtlCall('_SetBit', [X], tInteger, E.Tok)
          else
            Bit := RtlCall('_SetBits', [X, Bit], tInteger, E.Tok);
          if Result = nil then
            Result := Bit
          else
            Result := MkBin(opOr, Result, Bit, E.Tok);
        end;
        X := SetConst(Mask, T, E.Tok);
        if More <> nil then
        begin
          Result := NewExpr(ekSetLit, T, E.Tok);
          Result.A := X;
          Result.Args := More;
          Exit;
        end;
        if Result = nil then
          Exit(X);
        if X.Val.I <> 0 then
          Result := MkBin(opOr, Conv(Result, tInteger), IntConst(Integer(X.Val.I), E.Tok), E.Tok);
        Result := Conv(Result, T);
      end;
  else
    Err(E.Tok, '[ ... ] cannot be assigned to type %s', [T.Title]);
    Result := nil;
  end;
end;

/// Büyük kümenin adresini bekleyen çalışma zamanı fonksiyonuna verilecek değer
function TParser.MkSet(Op: TOp; A, B: TExpr; const At: TToken): TExpr;
var
  X, Y: TBits;

  function Bits(O: TOp; X, Y: TExpr): TExpr;
  begin
    if (X.Kind = ekConst) and (Y.Kind = ekConst) then
    begin
      if O = opOr then
        Exit(OrdConst(X.Val.I or Y.Val.I, A.Typ, At));
      Exit(OrdConst(X.Val.I and Y.Val.I, A.Typ, At));
    end;
    Result := NewExpr(ekBin, A.Typ, At);
    Result.Op := O;
    Result.A := X;
    Result.B := Y;
  end;

  function Inverse(X: TExpr): TExpr;
  begin
    if X.Kind = ekConst then
      Exit(OrdConst((not X.Val.I) and $FFFFFFFF, X.Typ, At));
    Result := NewExpr(ekNot, X.Typ, At);
    Result.A := X;
  end;

  function Test(O: TOp; X, Y: TExpr): TExpr;
  begin
    if (X.Kind = ekConst) and (Y.Kind = ekConst) then
      Exit(BoolConst((X.Val.I = Y.Val.I) = (O = opEQ), At));
    Result := NewExpr(ekBin, tBool, At);
    Result.Op := O;
    Result.A := X;
    Result.B := Y;
  end;

begin
  if not SameSet(A.Typ, B.Typ) then
    Err(At, 'the sets have different types');
  if (A.Kind = ekConst) and (B.Kind = ekConst) then
  begin
    X := SetBits(A);
    Y := SetBits(B);
    case Op of
      opAdd: Exit(SetConst(X + Y, A.Typ, At));
      opMul: Exit(SetConst(X * Y, A.Typ, At));
      opSub: Exit(SetConst(X - Y, A.Typ, At));
      opEQ: Exit(BoolConst(X = Y, At));
      opNE: Exit(BoolConst(X <> Y, At));
      opLE: Exit(BoolConst(X <= Y, At));
      opGE: Exit(BoolConst(X >= Y, At));
    end;
  end;
  if (A.Typ.Size <> B.Typ.Size) or (A.Typ.Base <> B.Typ.Base) then
    if A.Kind = ekConst then
      A := Coerce(A, B.Typ)
    else
      B := Coerce(B, A.Typ);
  if not A.Typ.IsScalar then
  begin
    case Op of
      opAdd, opMul, opSub:
        begin
          Result := NewExpr(ekSetOp, A.Typ, At);
          Result.Op := Op;
          Result.A := A;
          Result.B := B;
        end;
      opEQ: Result := RtlCall('_SetEqual', [A, B, IntConst(A.Typ.Size, At)], tBool, At);
      opNE: Result := MkNot(RtlCall('_SetEqual', [A, B, IntConst(A.Typ.Size, At)], tBool, At), At);
      opLE: Result := RtlCall('_SetInside', [A, B, IntConst(A.Typ.Size, At)], tBool, At);
      opGE: Result := RtlCall('_SetInside', [B, A, IntConst(A.Typ.Size, At)], tBool, At);
    else
      Err(At, '"%s" cannot be used with sets', [At.Text]);
      Result := nil;
    end;
    Exit;
  end;
  case Op of
    opAdd: Result := Bits(opOr, A, B);
    opMul: Result := Bits(opAnd, A, B);
    opSub: Result := Bits(opAnd, A, Inverse(B));
    opEQ, opNE: Result := Test(Op, A, B);
    opLE: Result := Test(opEQ, Bits(opAnd, A, Inverse(B)), OrdConst(0, A.Typ, At));
    opGE: Result := Test(opEQ, Bits(opAnd, B, Inverse(A)), OrdConst(0, A.Typ, At));
  else
    Err(At, '"%s" cannot be used with sets', [At.Text]);
    Result := nil;
  end;
end;

/// A in [ ... ] veya A in küme
function TParser.MkIn(A, B: TExpr; const At: TToken): TExpr;
var
  Hit, Known: Boolean;
  I: Integer;
  T: TType;
  E: TExpr;
begin
  if (A.Typ.Kind = tyStr) and (Length(A.Val.S) = 1) then
    A := Coerce(A, tChar);
  if not A.Typ.IsOrdinal then
    Err(At, 'an ordinal value is expected to the left of "in", but %s found', [A.Typ.Title]);
  Result := NewExpr(ekIn, tBool, At);
  if B.Typ.Kind = tySet then
  begin
    if (A.Typ.Kind <> B.Typ.Elem.Kind) or (A.Typ.Kind = tyEnum) and (A.Typ.Root <> B.Typ.Elem.Root) then
      Err(At, 'the set contains %s, but %s is being looked up', [B.Typ.Elem.Title, A.Typ.Title]);
    if (A.Kind = ekConst) and (B.Kind = ekConst) then
      Exit(BoolConst((A.Val.I >= 0) and (A.Val.I <= 255) and (Integer(A.Val.I) in SetBits(B)), At));
    Result.A := A;
    Result.B := B;
    Exit;
  end;
  if B.Typ.Kind <> tyArrLit then
    Err(At, 'a set is expected to the right of "in", but %s found', [B.Typ.Title]);
  T := A.Typ;
  if T.Kind = tyInt then
    if T.Is64 or (T.Root = tCardinal) or (T = tSoft) then T := tInt64 else T := tInteger;
  if A.Kind = ekConst then
  begin
    Hit := False;
    Known := True;
    for I := 0 to High(B.Args) div 2 do
    begin
      E := B.Args[I * 2];
      Known := Known and (E.Kind = ekConst) and ((B.Args[I * 2 + 1] = nil) or (B.Args[I * 2 + 1].Kind = ekConst));
      if Known then
        if B.Args[I * 2 + 1] = nil then
          Hit := Hit or (A.Val.I = E.Val.I)
        else
          Hit := Hit or (A.Val.I >= E.Val.I) and (A.Val.I <= B.Args[I * 2 + 1].Val.I);
    end;
    Known := Known and (T.Kind = tyEnum);
    for I := 0 to High(B.Args) do
      Known := Known and ((B.Args[I] = nil) or (B.Args[I].Typ.Root = T.Root));
    if Known then
      Exit(BoolConst(Hit, At));
  end;
  if T <> A.Typ then
    A := Conv(A, T);
  Result.A := A;
  SetLength(Result.Args, Length(B.Args));
  for I := 0 to High(B.Args) do
  begin
    E := B.Args[I];
    if E = nil then
      Continue;
    if (E.Typ.Kind = tyStr) and (T.Kind = tyChar) then
      E := Coerce(E, T);
    if (E.Typ.Kind <> T.Kind) or (T.Kind = tyEnum) and (E.Typ.Root <> T.Root) then
      Err(E.Tok, 'the set element must be %s, but %s found', [A.Typ.Title, E.Typ.Title]);
    if (T.Kind = tyInt) and (E.Typ <> T) then
      E := Conv(E, T);
    Result.Args[I] := E;
  end;
end;

/// Açık dizi parametresine verilebilecek değer
function TParser.FitOpenArray(A: TExpr; P: TSym): TExpr;
var
  I: Integer;
  X: TExpr;
begin
  if A.Typ.Kind = tyArrLit then
  begin
    if P.Mode in [pmVar, pmOut] then
      Err(A.Tok, '[ ... ] cannot be passed to a var/out parameter');
    if P.AnyConst then
    begin
      Result := NewExpr(ekArrayLit, P.Typ, A.Tok);
      SetLength(Result.Args, Length(A.Args));
      for I := 0 to Length(A.Args) div 2 - 1 do
      begin
        X := AutoCall(A.Args[I * 2]);
        if X.Typ.Kind = tyStr then
          if Length(X.Val.S) = 1 then
            X := Coerce(X, tChar)
          else
            X := Coerce(X, tString);
        if X.Scaled <> 0 then
          X := Unscale(X);
        // Delphi burada Comp'un bitlerini ondalık sayı sanıp anlamsız değer verir
        if X.Typ = tComp then
          X := Conv(X, tExtended);
        if X.Typ.Vari <> 0 then
        begin
          Result.Args[I * 2] := NewExpr(ekVarRec, P.Typ.Elem, X.Tok);
          Result.Args[I * 2].Val.I := 13; // vtVariant: adresi geçer
          if IsLValue(X) then
            TakeAddress(X)
          else
            X := Addressable(X);
          Result.Args[I * 2].A := NewExpr(ekAddr, tPtr, X.Tok);
          Result.Args[I * 2].A.A := X;
          Result.Args[I * 2].A := VarCall('_VarArg', [Result.Args[I * 2].A], tPtr, X.Tok);
          Continue;
        end;
        if X.Typ.Short then
        begin
          if IsLValue(X) then
            TakeAddress(X)
          else
            X := Addressable(X);
        end
        else if X.Typ.Kind in [tyRecord, tyArray, tyEnum, tySet, tyVoid, tyArrLit, tyMethod, tyRef, tyDynArray] then
          Err(X.Tok, '%s cannot be used in this list', [X.Typ.Title]);
        Result.Args[I * 2] := NewExpr(ekVarRec, P.Typ.Elem, X.Tok);
        Result.Args[I * 2].A := X;
      end;
      Exit;
    end;
    Exit(CoerceLit(A, P.Typ));
  end;
  if not (A.Typ.Kind in [tyArray, tyDynArray, tyOpenArray]) or (A.Typ.Elem.C <> P.Typ.Elem.C) then
    Err(A.Tok, '%s expected but %s given', [P.Typ.Title, A.Typ.Title]);
  if P.Mode in [pmVar, pmOut] then
    if A.Typ.Kind <> tyDynArray then
    begin
      CheckWritable(A);
      TakeAddress(A);
    end;
  // Fonksiyondan dönen dinamik dizi de olur: elemanları zaten yerinde değişir
  Result := A;
end;

{ --- ifade yapıcılar --- }

function TParser.NewExpr(K: TExprKind; T: TType; const At: TToken): TExpr;
begin
  Result := TExpr.Create;
  Result.Kind := K;
  Result.Typ := T;
  Result.Tok := At;
end;

function TParser.IntConst(V: Int64; const At: TToken; Big: Boolean): TExpr;
var
  T: TType;
begin
  if Big and (V < 0) then T := tUInt64
  else if (V >= -2147483648) and (V <= MaxInt) then T := tInteger
  else if (V >= 0) and (V <= 4294967295) then T := tCardinal
  else T := tInt64;
  Result := NewExpr(ekConst, T, At);
  Result.Val.I := V;
end;

function TParser.OrdConst(V: Int64; T: TType; const At: TToken): TExpr;
begin
  Result := NewExpr(ekConst, T, At);
  Result.Val.I := V;
end;

function TParser.StrConst(const V: string; const At: TToken): TExpr;
begin
  Result := NewExpr(ekConst, tStrLit, At);
  Result.Val.S := V;
end;

function TParser.FloatConst(const V: Extended; const At: TToken): TExpr;
begin
  Result := NewExpr(ekConst, tExtended, At);
  Result.Val.F := V;
end;

function TParser.BoolConst(V: Boolean; const At: TToken): TExpr;
begin
  Result := OrdConst(Ord(V), tBool, At);
end;

procedure TParser.AddLibInit(U: TUnitFile; Pos: Integer; R: TRoutine);
var
  N: TLibInit;
  I: Integer;
begin
  for N in LibInits do
    if (N.Unit_ = U) and (N.Pos = Pos) then
      Exit;
  N.Unit_ := U;
  N.Pos := Pos;
  N.Routine := R;
  I := LibInits.Count;
  while (I > 0) and ((LibInits[I - 1].Unit_.Order > U.Order) or
        (LibInits[I - 1].Unit_ = U) and (LibInits[I - 1].Pos > Pos)) do
    Dec(I);
  LibInits.Insert(I, N);
end;

/// Kütüphane sınıfının class var'ı kullanılıyor: class constructor'ı da çalışmalı
procedure TParser.LibClassInit(S: TSym);
var
  I: Integer;
begin
  if S.Init_ then
    Exit;
  S.Init_ := True;
  ParseImplementation(S.UnitFile);
  for I := 0 to S.UnitFile.ClassInits.Count - 1 do
    if S.UnitFile.ClassInits[I].Cls = S.Cls then
      AddLibInit(S.UnitFile, I - MaxInt, S.UnitFile.ClassInits[I]);
end;

/// Kütüphane değişkeni kullanılıyor. Birimin initialization bölümünün tamamı
/// işletim sistemine bağlı olabilir; yalnızca bu değişkeni dolduran deyimler
/// çalıştırılır. Onların kullandığı değişkenler de buraya düşer.
procedure TParser.LibInit(S: TSym; const At: TToken);
var
  U: TUnitFile;
  L: TTokens;
  Key: string;
  Q, I, First, Depth: Integer;
  Hit, Pure: Boolean;
  Seen: TList<TRoutine>;
  X: TSym;

  /// Ad, başlangıç kodundan çağrılan fonksiyonların içinde geçiyor mu
  function Uses_(P: TRoutine): Boolean;
  var
    I, D: Integer;
    X: TSym;
  begin
    Result := False;
    if (P = nil) or (P.BodyPos < 0) or (P.Src = nil) or Seen.Contains(P) then
      Exit;
    Seen.Add(P);
    I := P.BodyPos;
    D := 0;
    while I < P.Src.Count do
    begin
      if P.Src[I].Kind = tkKeyword then
        if MatchStr(P.Src[I].Key, ['begin', 'case', 'try', 'asm']) then
          Inc(D)
        else if P.Src[I].Key = 'end' then
        begin
          Dec(D);
          if D <= 0 then
            Break;
        end;
      if P.Src[I].Kind = tkIdent then
      begin
        if P.Src[I].Key = Key then
          Exit(True);
        if (U.Impl.TryGetValue(P.Src[I].Key, X) or U.Intf.TryGetValue(P.Src[I].Key, X)) and
           (X.Kind = skRoutine) and (X.Routines <> nil) and (X.Routines.Count = 1) and
           Uses_(X.Routines[0]) then
          Exit(True);
      end;
      Inc(I);
    end;
  end;

begin
  U := S.UnitFile;
  if S.Init_ then
    Exit;
  if (U.Init = nil) or (U.Init.Src = nil) then
  begin
    S.Init_ := U.State = usDone;
    Exit;
  end;
  S.Init_ := True;
  L := U.Init.Src;
  Key := LowerCase(S.Name);
  Seen := TList<TRoutine>.Create;
  try
    Q := U.Init.BodyPos + 1;
    while (L[Q].Kind <> tkEOF) and not MatchStr(L[Q].Key, ['finalization', 'end']) do
    begin
      First := Q;
      Depth := 0;
      while (L[Q].Kind <> tkEOF) and not ((Depth = 0) and MatchStr(L[Q].Key, [';', 'finalization', 'end'])) do
      begin
        if L[Q].Kind = tkKeyword then
          if MatchStr(L[Q].Key, ['begin', 'case', 'try']) then
            Inc(Depth)
          else if L[Q].Key = 'end' then
            Dec(Depth);
        Inc(Q);
      end;
      if Q > First then
      begin
        // "Baska := F(Ad)" bu değişkeni yalnızca okur
        Pure := (L[First].Kind = tkIdent) and (L[First + 1].Key = ':=');
        Hit := False;
        for I := First to Q - 1 do
          // @Fonksiyon adresini alır, çağırmaz
          if not Hit and (L[I].Kind = tkIdent) and (L[I - 1].Key <> '@') and (not Pure or (I = First) or (L[I].Key <> Key)) then
            Hit := (L[I].Key = Key) or
              (U.Impl.TryGetValue(L[I].Key, X) or U.Intf.TryGetValue(L[I].Key, X)) and
              (X.Kind = skRoutine) and (X.Routines <> nil) and (X.Routines.Count = 1) and Uses_(X.Routines[0]);
        if Hit then
          AddInitStmt(U, First, Q, At);
      end;
      if L[Q].Key = ';' then
        Inc(Q);
    end;
  finally
    Seen.Free;
  end;
end;

/// Başlangıç kodundaki [First, Last) deyimi ayrı bir fonksiyon olur
procedure TParser.AddInitStmt(U: TUnitFile; First, Last: Integer; const At: TToken);
var
  R: TRoutine;
  T: TTokens;
  K: TToken;

  procedure Add(Kind: TTokKind; const Text: string);
  begin
    K := U.Init.Src[First];
    K.Kind := Kind;
    K.Text := Text;
    K.Key := Text;
    T.Add(K);
  end;

var
  I: Integer;
  N: TLibInit;
begin
  for N in LibInits do
    if (N.Unit_ = U) and (N.Pos = First) then
      Exit;
  T := TTokens.Create;
  Add(tkKeyword, 'begin');
  for I := First to Last - 1 do
    T.Add(U.Init.Src[I]);
  Add(tkSym, ';');
  Add(tkKeyword, 'end');
  Add(tkSym, ';');
  K.Kind := tkEOF;
  K.Text := '';
  K.Key := '';
  T.Add(K);
  R := TRoutine.Create(U.Name + '.initialization', U);
  R.Tok := T[0];
  R.Origin := At;
  R.Src := T;
  R.BodyPos := 0;
  AddLibInit(U, First, R);
end;

/// Delphi bir birimi uses'a yazmakla başlangıç kodunu çalıştırır. Başka birime
/// kayıt yapanlarda (System.StdConvs ölçü birimlerini ConvUtils'e tanıtır)
/// birimin hiçbir değişkeni kullanılmasa da bu kod gerekir.
procedure TParser.RegisterInits;
var
  U, L: TUnitFile;
  I, First, Depth: Integer;
  X: TSym;
  Ok: Boolean;
begin
  for U in FUserUnits.ToArray do
    for L in U.UsesIntf.ToArray + U.UsesImpl.ToArray do
    begin
      if not L.IsLib or L.Own or (L.Tokens = nil) then
        Continue;
      I := L.Tokens.Count - 1;
      Ok := False;
      while (I > 0) and (L.Tokens[I].Key <> 'initialization') and (L.Tokens[I].Key <> 'implementation') do
      begin
        Ok := Ok or (L.Tokens[I].Kind = tkIdent) and L.Tokens[I].Key.StartsWith('register');
        Dec(I);
      end;
      if not Ok or (L.Tokens[I].Key <> 'initialization') then
        Continue;
      ParseImplementation(L);
      if L.Init = nil then
        Continue;
      I := L.Init.BodyPos + 1;
      while (L.Init.Src[I].Kind <> tkEOF) and not MatchStr(L.Init.Src[I].Key, ['finalization', 'end']) do
      begin
        First := I;
        Depth := 0;
        Ok := False;
        while (L.Init.Src[I].Kind <> tkEOF) and
              not ((Depth = 0) and MatchStr(L.Init.Src[I].Key, [';', 'finalization', 'end'])) do
        begin
          if L.Init.Src[I].Kind = tkKeyword then
            if MatchStr(L.Init.Src[I].Key, ['begin', 'case', 'try']) then
              Inc(Depth)
            else if L.Init.Src[I].Key = 'end' then
              Dec(Depth);
          Ok := Ok or (L.Init.Src[I].Kind = tkIdent) and L.Init.Src[I].Key.StartsWith('registerconversion') and
            not L.Impl.TryGetValue(L.Init.Src[I].Key, X) and not L.Intf.TryGetValue(L.Init.Src[I].Key, X);
          Inc(I);
        end;
        if Ok then
          AddInitStmt(L, First, I, L.Init.Src[First]);
        if L.Init.Src[I].Key = ';' then
          Inc(I);
      end;
    end;
end;

function TParser.VarExpr(S: TSym; const At: TToken): TExpr;
var
  R: TRoutine;
  Anon: Boolean;
begin
  if (S.Owner = nil) and (S.UnitFile <> nil) and S.UnitFile.IsLib and (S.InitData = nil) then
    ParseImplementation(S.UnitFile); // değeri lib\Birim.wasm.pas veriyor olabilir
  if (S.Owner = nil) and (S.UnitFile <> nil) and S.UnitFile.IsLib and not S.UnitFile.Own and
     (S.InitData = nil) and (S.Cls = nil) then
    LibInit(S, At);
  if (S.Cls <> nil) and (S.Owner = nil) and (S.UnitFile <> nil) and S.UnitFile.IsLib then
    LibClassInit(S);
  Result := NewExpr(ekVar, S.Typ, At);
  Result.Sym := S;
  // Dıştaki fonksiyonun değişkeni yığında durmalı ki içteki erişebilsin
  if (S.Owner <> nil) and (S.Owner <> FCur) then
  begin
    R := FCur;
    Anon := False;
    while (R <> nil) and (R <> S.Owner) do
    begin
      if Anon and not R.Anon then
        NotYet(At, Format('using variable "%s" from two levels outside the anonymous function', [S.Name]), 4);
      Anon := Anon or R.Anon;
      R := R.Parent;
    end;
    if R = nil then
      Err(At, '"%s" is not visible here', [S.Name]);
    S.InMemory := True;
    S.Shared := True;
    if Anon then
    begin
      if (S = R.ResultSym) or S.IsParam and
         ((S.Mode in [pmVar, pmOut]) or (S.Typ.Kind in [tyOpenArray, tyUntyped]) or S.Hidden and (S.Name <> 'Self')) then
        Err(At, '"%s" cannot be used in an anonymous function (var parameter or Result); copy it to a local variable', [S.Name]);
      S.Captured := True;
      if S.IsParam and (S.Mode = pmConst) then
        S.Mode := pmValue; // çağrıdan sonra da yaşamalı: kopyası tutulur
    end;
  end;
  if S.HighSym <> nil then
    Result.B := VarExpr(S.HighSym, At);
end;

/// Tür değiştirir; uygunluk daha önce denetlenmiş olmalı.
function TParser.Conv(E: TExpr; T: TType): TExpr;
var
  V: Int64;
begin
  T := T.C;
  if E.Scaled <> 0 then
    if T.Kind = tyCurrency then
      Exit(ToCurrency(E))
    else
      E := Unscale(E);
  if E.Typ = T then
    Exit(E);
  if T.Kind = tyCurrency then
    Exit(ToCurrency(E));
  if (E.Typ.Kind = tyCurrency) and (T.Kind = tyFloat) then
  begin
    E := Unscale(E);
    if E.Typ = T then
      Exit(E);
  end;
  if E.Kind = ekConst then
  begin
    Result := NewExpr(ekConst, T, E.Tok);
    Result.Val := E.Val;
    if T.Kind = tyFloat then
    begin
      if E.Typ.Kind = tyInt then
        if E.Typ.IsUInt64 then
          Result.Val.F := UInt64(E.Val.I)
        else
          Result.Val.F := E.Val.I;
      if T.Size = 4 then
        Result.Val.F := Single(Result.Val.F)
      else if T = tDouble then
        Result.Val.F := Double(Result.Val.F);
    end
    else if T.IsOrdinal and (T.Size < 8) then
    begin
      V := E.Val.I;
      case T.Size of
        1: if T.Signed then V := ShortInt(V) else V := Byte(V);
        2: if T.Signed then V := SmallInt(V) else V := Word(V);
        4: if T.Signed then V := Integer(V) else V := Cardinal(V);
      end;
      if T.Kind = tyBool then
        V := Ord(E.Val.I <> 0);
      Result.Val.I := V;
    end;
    Exit;
  end;
  Result := NewExpr(ekConv, T, E.Tok);
  Result.A := E;
end;

/// Atama uyumluluğu denetimi ve örtük dönüşüm.
function TParser.Coerce(E: TExpr; T: TType): TExpr;
var
  Sym: TSym;
  I: Integer;
  S: TType;
  Ok: Boolean;
begin
  T := T.C;
  S := E.Typ;
  if S = T then
    Exit(Conv(E, T));
  if T.IsProc and ((E.Kind in [ekFuncName, ekRefOf]) or (E.Kind = ekCall) and E.NoArgs) then
    Exit(FuncValue(E, T));
  if S.Kind = tyVoid then
    Err(E.Tok, 'this procedure does not return a value');
  if (T.Vari <> 0) or (S.Vari <> 0) then
  begin
    if S.IsProc or (S.Kind = tyFunc) then
    begin
      Result := AutoCall(E);
      if Result <> E then
        Exit(Coerce(Result, T));
    end;
    Result := VarConv(E, T);
    if Result <> nil then
      Exit;
  end;
  if (S.Kind = tyFunc) and (T.Kind = tyPointer) and (T.Elem = nil) and (E.Kind = ekFuncName) and
     (E.Sym.Routines.Count = 1) and (E.NoArgs or (E.Sym.Routines[0].SelfSym = nil)) then
  begin
    Result := NewExpr(ekFuncRef, T, E.Tok);
    Result.Routine := E.Sym.Routines[0];
    Exit;
  end;
  if S.IsObj or S.IsProc or T.IsObj or T.IsProc then
  begin
    Result := ObjConv(E, T);
    if Result <> nil then
      Exit;
  end;
  if IsCharBuf(E, T) then
  begin
    // array[0..N] of Char, PChar olarak kullanılabilir
    TakeAddress(E);
    Result := NewExpr(ekAddr, T, E.Tok);
    Result.A := E;
    Exit;
  end;
  if S.IsProc or (S.Kind = tyFunc) then
  begin
    Result := AutoCall(E);
    if Result <> E then
      Exit(Coerce(Result, T));
  end;
  if (S.Kind = tyRecord) or (T.Kind = tyRecord) then
  begin
    Result := Operator_('implicit', [E], T, E.Tok);
    if Result <> nil then
      Exit;
  end;
  if (S.Kind = tyStr) and (T.Kind = tyChar) and (Length(E.Val.S) = 1) then
    Exit(OrdConst(IfThen(T.Size = 1, ToAnsi(E.Val.S[1]), Ord(E.Val.S[1])), T, E.Tok));
  if S.Kind = tyArrLit then
    Exit(CoerceLit(E, T));
  if T.Short and (S <> T) then
  begin
    Result := ToShort(E, T);
    if Result <> nil then
      Exit;
  end;
  if (T.Kind = tyArray) and (T.Elem.Kind = tyChar) and (T.Index.Lo = 0) and not T.Short and
     ((S.Kind = tyStr) or (E.Kind = ekConst) and (S.Kind = tyChar)) then
  begin
    // Dizi := 'metin': sabit bir dizi kopyalanır
    if T.Elem.Size = 1 then
      E := AnsiConst(TextOf(E), tAnsi, E.Tok)
    else
      E := Coerce(E, tString);
    if Length(E.Val.S) > T.Index.Hi + 1 then
      Err(E.Tok, 'the string does not fit in the array: there is room for %d characters', [T.Index.Hi + 1]);
    Sym := TSym.Create(skVar, 'txt$', T);
    SetLength(Sym.InitData, T.Size);
    for I := 1 to Length(E.Val.S) do
      if T.Elem.Size = 1 then
        Sym.InitData[I - 1] := Byte(E.Val.S[I])
      else
        PWord(@Sym.InitData[(I - 1) * 2])^ := Ord(E.Val.S[I]);
    Result := NewExpr(ekVar, T, E.Tok);
    Result.Sym := Sym;
    Exit;
  end;
  if S.Short and ((T.Kind = tyString) or (T.Kind = tyPointer) and (T.Elem = tChar)) then
    Exit(Coerce(ToAnsiStr(E, tAnsi), T));
  Ok := False;
  case T.Kind of
    tyAnsi:
      begin
        Result := ToAnsiStr(E, T);
        if Result <> nil then
          Exit;
      end;
    tyString:
      begin
        if S.Kind = tyAnsi then
          if E.Kind = ekConst then
          begin
            Result := NewExpr(ekConst, tString, E.Tok);
            Result.Val.S := TextOf(E);
            Exit;
          end
          else
            Exit(AnsiCall('_StrFromAnsi', [E], tString, E.Tok));
        if (S.Kind = tyChar) and (S.Size = 1) and (E.Kind <> ekConst) or
           (S.Kind = tyPointer) and (S.Elem = tAnsiChar) or
           (S.Kind = tyArray) and (S.Elem = tAnsiChar) and (S.Index.Lo = 0) then
          Exit(AnsiCall('_StrFromAnsi', [ToAnsiStr(E, tAnsi)], tString, E.Tok));
        if IsText(E) and (E.Kind = ekConst) then
        begin
          Result := NewExpr(ekConst, tString, E.Tok);
          Result.Val.S := TextOf(E);
          Exit;
        end;
        if S.Kind = tyChar then
          Exit(RtlCall('_StrFromChar', [E], tString, E.Tok));
        if (S.Kind = tyPointer) and (S.Elem = tChar) then
          Exit(RtlCall('_StrFromPChar', [E], tString, E.Tok));
        if (S.Kind = tyArray) and (S.Elem = tChar) and (S.Index.Lo = 0) then
        begin
          TakeAddress(E);
          Result := NewExpr(ekAddr, tPtr, E.Tok);
          Result.A := E;
          Exit(RtlCall('_StrFromBuf', [Result, IntConst(S.Index.Hi + 1, E.Tok)], tString, E.Tok));
        end;
      end;
    tyDynArray:
      Ok := S.Kind = tyNil;

    tySet:
      if (S.Kind = tySet) and (SameSet(S, T) or (E.Kind = ekConst) and (SetBits(E) = [])) then
      begin
        if (S.Size = T.Size) and (S.Base = T.Base) then
          Ok := True
        else if E.Kind = ekConst then
          Exit(SetConst(SetBits(E), T, E.Tok))
        else
        begin
          Result := NewExpr(ekAddr, tPtr, E.Tok);
          Result.A := Addressable(E);
          E := Result;
          Result := NewExpr(ekDeref, T, E.Tok);
          Result.A := RtlCall('_SetConv', [E, IntConst(S.Size, E.Tok), IntConst(S.Base, E.Tok),
            IntConst(T.Size, E.Tok), IntConst(T.Base, E.Tok)], PointerTo(T), E.Tok);
          E := Result;
          Result := NewExpr(ekTemp, T, E.Tok);
          Result.A := E;
          Exit;
        end;
      end;
    tyInt:
      begin
        Ok := S.Kind = tyInt;
        if Ok and (E.Kind = ekConst) and not T.Is64 and ((E.Val.I < T.Lo) or (E.Val.I > T.Hi) or
           S.IsUInt64 and (E.Val.I < 0)) then
          Err(E.Tok, 'constant out of range: type %s accepts values from %d to %d', [T.Title, T.Lo, T.Hi]);
        if Ok and (T <> tComp) then
          if T.IsUInt64 then
            E := InRange(E, 0, High(Int64), E.Tok)
          else
            E := InRange(E, T.Lo, T.Hi, E.Tok);
      end;
    tyFloat:
      Ok := S.Kind in [tyInt, tyFloat, tyCurrency];
    tyCurrency:
      Ok := S.Kind in [tyInt, tyFloat];
    tyBool, tyChar, tyEnum:
      begin
        Ok := (S.Kind = T.Kind) and ((S.Root = T.Root) or (T.Kind = tyChar));
        if Ok and (E.Kind = ekConst) and ((E.Val.I < T.Lo) or (E.Val.I > T.Hi)) then
          Err(E.Tok, 'constant out of range for type %s', [T.Title]);
      end;
    tyPointer:
      if (S.Kind = tyStr) and (T.Elem = tAnsiChar) then
      begin
        Result := AnsiConst(E.Val.S, tAnsi, E.Tok);
        Result.Typ := T;
        Result.Val.IsText := True;
        Exit;
      end
      else if (S.Kind = tyStr) and ((T.Elem = tChar) or (T.Elem = nil)) then
      begin
        Result := NewExpr(ekConst, T, E.Tok);
        Result.Val.S := E.Val.S;
        Result.Val.IsText := True;
        Exit;
      end
      else
      Ok := (S.Kind = tyNil) or ((S.Kind = tyPointer) and
        ((S.Elem = nil) or (T.Elem = nil) or (S.Elem.C = T.Elem.C)));
  end;
  if not Ok and (T = tComp) and (S.Kind in [tyFloat, tyCurrency]) then
  begin
    E := Conv(E, tExtended);
    if E.Kind = ekConst then
      Exit(OrdConst(Round(E.Val.F), tComp, E.Tok));
    Result := NewExpr(ekIntr, tComp, E.Tok);
    Result.Intr := inRound;
    Result.A := E;
    Exit;
  end;
  if not Ok then
    if (T.Kind = tyInt) and (S.Kind in [tyFloat, tyCurrency]) then
      Err(E.Tok, 'a floating-point value (%s) cannot be assigned to type %s directly; use Round or Trunc', [S.Title, T.Title])
    else
      Err(E.Tok, 'incompatible types: %s expected but %s found', [T.Title, S.Title]);
  Result := Conv(E, T);
end;

/// Tür(ifade) yazımı.
/// array[0..N] of Char değişkeni PChar yerine geçebilir
function TParser.IsCharBuf(E: TExpr; T: TType): Boolean;
begin
  Result := (E.Typ.Kind = tyArray) and not E.Typ.Short and (T.Kind = tyPointer) and (T.Elem <> nil) and
    (T.Elem.Kind = tyChar) and (E.Typ.Elem.C = T.Elem.C) and (E.Typ.Index.Lo = 0) and IsLValue(E);
end;

/// TDateTime(X): sonuç Double gibi hesaplanır ama türü TDateTime kalır
function TParser.Cast(E: TExpr; T: TType; const At: TToken): TExpr;
begin
  Result := CastTo(E, T.C, At);
  if (T.Canon <> nil) and (Result.Decl <> T) then
  begin
    // E'nin kendisi dönmüş olabilir; onun türü değişmemeli
    if Result = E then
      Result := E.Copy;
    Result.Typ := T;
  end;
end;

function TParser.CastTo(E: TExpr; T: TType; const At: TToken): TExpr;
var
  S: TType;
begin
  S := E.Typ;
  if (S.Kind = tyStr) and (Length(E.Val.S) = 1) then
  begin
    E := OrdConst(Ord(E.Val.S[1]), tChar, E.Tok);
    S := tChar;
  end;
  if (E.Kind = ekConst) and (T.Kind = tyInt) and S.IsOrdinal then
  begin
    Result := Conv(E, T);
    if Result = E then
      Result := OrdConst(E.Val.I, T, At);
    Result.Val.Typed := True;
    Exit;
  end;
  if S.Kind = tyUntyped then
  begin
    // Türsüz parametre: adresindeki değer
    Result := NewExpr(ekAddr, tPtr, At);
    Result.A := E;
    E := NewExpr(ekConv, PointerTo(T), At);
    E.A := Result;
    Result := NewExpr(ekDeref, T, At);
    Result.A := E;
    Exit;
  end;
  if (E.Kind = ekConst) and E.Val.Cur and (T.Kind = tyFloat) then
  begin
    E := E.Copy; // Double(1.5) artık Currency değil
    E.Val.Cur := False;
  end;
  if S.Root = T.Root then
    Exit(Conv(E, T));
  if (S.Vari <> 0) or (T.Vari <> 0) then
  begin
    Result := VarConv(E, T);
    if Result <> nil then
      Exit;
  end;
  if S.Kind = tyArrLit then
    Exit(CoerceLit(E, T));
  if (S.Kind = tyFunc) or T.IsProc and (E.Kind = ekCall) and E.NoArgs then
    Exit(Coerce(E, T));
  if S.IsProc and not T.IsProc and (T.Kind <> tyPointer) and not ((T.Kind = tyInt) and (T.Size = 4)) then
  begin
    Result := AutoCall(E);
    if Result <> E then
      Exit(Cast(Result, T, At));
  end;
  if (S.Kind = tyRecord) or (T.Kind = tyRecord) then
  begin
    Result := Operator_('explicit', [E], T, At);
    if Result = nil then
      Result := Operator_('implicit', [E], T, At);
    if Result <> nil then
      Exit;
    // Aynı boydaki kayda bakış: TRec(x)
    if IsLValue(E) and (S.Size = T.Size) then
    begin
      TakeAddress(E);
      Result := NewExpr(ekAddr, PointerTo(T), At);
      Result.A := E;
      E := Result;
      Result := NewExpr(ekDeref, T, At);
      Result.A := E;
      Exit;
    end;
  end;
  if IsCharBuf(E, T) then
    Exit(Coerce(E, T));
  if (S.Kind = tyIntf) and (T.Kind = tyClass) then
    Exit(RtlCall('_IntfToClass', [E, ClassRefExpr(T, At)], T, At));
  if S.IsObj or S.IsProc or T.IsObj or T.IsProc then
  begin
    Result := ObjConv(E, T);
    if Result <> nil then
      Exit;
    // Denetimsiz dönüşüm: TFoo(Nesne), Integer(Nesne), TProc(Adres)
    if (S.IsObj or (S.Kind in [tyPointer, tyProc, tyRef]) or (S.Kind = tyInt) and (S.Size = 4)) and
       (T.IsObj or (T.Kind in [tyPointer, tyProc, tyRef]) or (T.Kind = tyInt) and (T.Size = 4)) and
       not ((S.Kind = tyClass) and (T.Kind = tyIntf)) then
      Exit(Conv(E, T));
    if (S.Kind = tyClass) and (T.Kind = tyIntf) then
      Err(At, '%s does not implement interface %s', [S.Title, T.Title]);
  end;
  // Delphi sabiti 4 basamağa yuvarlamaz: Currency(3.14159) * 2 = 6.28318
  if (T.Kind = tyCurrency) and (E.Kind = ekConst) and (S.Kind = tyFloat) and
     (Round(E.Val.F * 10000) / 10000 <> E.Val.F) then
  begin
    Result := ToCurrency(E);
    Result.Val.F := E.Val.F;
    Exit;
  end;
  if T.IsStr or T.Short then
    if T.IsStr and (S.Kind = tyPointer) and (S.Elem <> tChar) and (S.Elem <> tAnsiChar) then
      Exit(Conv(E, T))
    else
      Exit(Coerce(E, T));
  if (T.Kind = tyPointer) and (S.Kind = tyStr) then
    Exit(Coerce(E, T));
  if (T.Kind = tyPointer) and ((S.Kind = tyString) and (T.Elem = tChar) or
     (S.Kind = tyAnsi) and (T.Elem = tAnsiChar)) then
    Exit(RtlCall('_PCharOf', [E], T, At));
  if S.IsHandle and ((T.Kind = tyPointer) or (T.Kind = tyInt) and (T.Size = 4)) or
     (S.Kind = tyPointer) and (T.Kind = tyDynArray) or
     (S.Kind = tySet) and S.IsScalar and T.IsOrdinal and (S.Size = T.Size) or
     (T.Kind = tySet) and T.IsScalar and S.IsOrdinal and (S.Size = T.Size) then
    Exit(Conv(E, T));
  if (S.IsOrdinal and T.IsOrdinal) or
     ((T.Kind in [tyFloat, tyCurrency]) and (S.Kind in [tyInt, tyFloat, tyCurrency])) or
     ((T.Kind = tyPointer) and ((S.Kind in [tyPointer, tyNil]) or (S.Kind = tyInt) and (S.Size = 4))) or
     ((T.Kind = tyInt) and (S.Kind = tyPointer)) then
    Exit(Conv(E, T));
  if (S.Kind = tyDynArray) and (T.Kind = tyDynArray) then
  begin
    Result := E.Copy;
    Result.Typ := T;
    Exit;
  end;
  // Aynı boyda iki değer: baytlar yeni türle okunur
  if ((S.Kind in [tyRecord, tyArray, tySet, tyMethod]) or (T.Kind in [tyRecord, tyArray, tySet, tyMethod])) and
     (S.Size = T.Size) and not (S.Kind in [tyStr, tyNil, tyArrLit, tyFunc, tyVoid, tyUntyped]) then
  begin
    Result := NewExpr(ekAddr, PointerTo(T), At);
    Result.A := Addressable(E);
    E := Result;
    Result := NewExpr(ekDeref, T, At);
    Result.A := E;
    Exit;
  end;
  if (T.Kind = tyInt) and (S.Kind in [tyFloat, tyCurrency]) then
    Err(At, 'a floating-point value cannot be converted to type %s; use Round or Trunc', [T.Title]);
  Err(At, 'type %s cannot be converted to type %s', [S.Title, T.Title]);
  Result := nil;
end;

/// Aşırı yükleme seçimi için uyum puanı. 0 tam eşleşme, -1 uymuyor.
function TParser.Score(E: TExpr; P: TSym): Integer;
var
  S, T: TType;
  R: TRoutine;

  /// [a, b]: elemanların hepsi uymalı
  function LitScore(Base: Integer): Integer;
  var
    Q: TSym;
    I, Sc: Integer;
  begin
    Result := Base;
    Q := TSym.Create(skVar, '', T.Elem);
    for I := 0 to Length(E.Args) div 2 - 1 do
    begin
      if E.Args[I * 2 + 1] <> nil then
        Exit(-1);
      Sc := Score(E.Args[I * 2], Q);
      if Sc < 0 then
        Exit(-1);
      Result := Max(Result, Base + Sc);
    end;
  end;

begin
  S := E.Typ;
  if S = tSoft then
    S := tInteger;
  T := P.Typ.C;
  // -X, Abs(X), Sqr(X) ve 1E2 Extended sayılır; Sqrt, Int, Frac parametresine bakar
  if (T.Kind in [tyFloat, tyCurrency]) and (S.Kind = tyFloat) then
    if (E.Kind in [ekConst, ekNeg]) or (E.Kind = ekIntr) and (E.Intr in [inAbs, inSqr]) then
      S := tExtended
    else if (E.Kind = ekIntr) and (E.Intr in [inSqrt, inInt, inFrac]) and ((E.A.Kind <> ekConv) and
       (E.A.Typ <> tExtended) or (E.A.Kind = ekConv) and (E.A.A.Kind <> ekConst) and ((E.A.A.Typ.Kind = tyInt) and not E.A.A.Typ.Is64 or
       (E.A.A.Typ.Kind = tyFloat) and (E.A.A.Typ <> tExtended))) then
      S := tDouble;
  if T.Kind = tyUntyped then
    Exit(IfThen((P.Mode = pmConst) or IsLValue(E), 50, -1));
  if P.ConstRef then
    Exit(IfThen(IsLValue(E) and ((S = T) or (S.Kind = tyClass) and (T.Kind = tyClass) and S.Inherits(T)), 0, -1));
  if P.Mode in [pmVar, pmOut] then
  begin
    if T.Kind = tyOpenArray then
      Exit(IfThen((S.Elem.C = T.Elem.C) and ((S.Kind = tyDynArray) or
        (S.Kind in [tyArray, tyOpenArray]) and IsLValue(E)), 2, -1));
    Exit(IfThen(IsLValue(E) and ((S = T) or (S.Kind = tyPointer) and (T.Kind = tyPointer) and (S.Elem.C = T.Elem.C) and (S.Elem <> nil)), 0, -1));
  end;
  if T.IsProc and ((E.Kind in [ekFuncName, ekRefOf]) or (E.Kind = ekCall) and E.NoArgs and (S <> T)) then
  begin
    if E.Kind = ekRefOf then
      Exit(IfThen((T.Kind = tyRef) and SameProto(E.Routine, T.Proto), 0, -1));
    for R in Candidates(E.Sym) do
      if SameProto(R, T.Proto) and ((T.Kind = tyRef) or ((R.SelfSym <> nil) = (T.Kind = tyMethod))) then
        Exit(IfThen(T.Kind = tyRef, 1, 0));
    Exit(-1);
  end;
  if S.Kind in [tyFunc, tyVoid] then
    Exit(-1);
  if IsCharBuf(E, T) then
    Exit(3);
  if S = T then
  else if T.Vari <> 0 then
  begin
    // Her tür Variant'a çevrilir, ama başka bir uygun tür varsa o seçilir
    if S.Vari <> 0 then Exit(1);
    if (S.Kind in [tyInt, tyEnum, tyBool, tyFloat, tyCurrency, tyChar, tyStr, tyString, tyAnsi, tyDynArray, tyIntf]) or
       S.Short then
      Exit(90);
    if S.Kind <> tyRecord then
      Exit(-1);
  end
  else if S.Vari <> 0 then
  begin
    // dcc64'te ölçüldü; farklı gruplar (sayı, metin...) arasında seçim belirsizdir, bkz. Choose
    case T.Kind of
      tyIntf: Exit(IfThen(T = GetIIntf, 80, -1));
      tyFloat: Exit(IfThen(P.Typ.Name = 'TDateTime', 101, IfThen(T = tExtended, 100, IfThen(T.Size = 4, 103, 101))));
      tyCurrency: Exit(102);
      tyInt:
        case T.Size of
          8: Exit(IfThen(T.Signed, 106, 105));
          4: Exit(IfThen(T.Signed, 108, 107));
          2: Exit(IfThen(T.Signed, 110, 109));
        else
          Exit(IfThen(T.Signed, 112, 111));
        end;
      tyString: Exit(IfThen(P.Typ = tWide, 120, 121));
      tyAnsi: Exit(122);
      tyArray: Exit(IfThen(T.Short, 125, -1));
      tyBool: Exit(130);
      tyEnum: Exit(131);
      tyDynArray: Exit(132);
    end;
    Exit(-1);
  end;
  if S <> T then
  begin
    if (S.Kind = tyClass) and (T.Kind = tyClass) then
    begin
      Result := 0;
      while (S <> nil) and (S <> T) do
      begin
        Inc(Result);
        S := S.Parent;
      end;
      Exit(IfThen(S = nil, -1, Result));
    end;
    if S.IsObj or S.IsProc or T.IsObj or T.IsProc then
    begin
      if ObjConv(E, T) <> nil then
        Exit(IfThen(S.Kind = tyNil, 5, IfThen(T.Kind = tyPointer, 20, 2)));
      if not S.IsProc or (S.Proto.ResultType = nil) or (MinArgs(S.Proto) > 0) then
        Exit(-1);
      Result := Score(AutoCall(E), P);
      Exit(IfThen(Result < 0, -1, Result + 3));
    end;
    if ((S.Kind = tyRecord) or (T.Kind = tyRecord)) then
      Exit(IfThen(Operator_('implicit', [E], T, E.Tok) <> nil, 30, -1));
  end;
  // Sabit, değerinin sığdığı en küçük türü seçer: 5 -> ShortInt, 200 -> Byte
  if (S.Kind = tyInt) and (T.Kind = tyInt) and (E.Kind = ekConst) and not (E.Val.Typed and (S = T)) then
  begin
    if S.IsUInt64 and (E.Val.I < 0) and not T.IsUInt64 then Exit(-1);
    if not T.Is64 and ((E.Val.I < T.Lo) or (E.Val.I > T.Hi)) then Exit(-1);
    if T.IsUInt64 and (E.Val.I < 0) and not S.IsUInt64 then Exit(-1);
    case T.Size of
      1: Result := 1;
      2: Result := 3;
      4: Result := 5;
    else
      Result := 7;
    end;
    Exit(Result + IfThen(T.Signed, 0, 1));
  end;
  if S = T then
    Exit(0);
  Result := -1;
  if T.Short then
    if IsAnsi(E) then Exit(12)
    else if S.Kind in [tyStr, tyChar, tyString] then Exit(35)
    else Exit;
  if S.Short and T.IsStr then
    Exit(IfThen(T = tAnsi, 8, IfThen(T.Kind = tyAnsi, 9, 11)));
  case T.Kind of
    tyAnsi:
      // dcc64: ansi değer, başka kod sayfası da olsa AnsiString'i string'e yeğler
      if S.Kind = tyAnsi then Result := IfThen(T.Base = S.Base, 0, IfThen(T.Base = $FFFF, 2, IfThen(T = tAnsi, 4, 3)))
      else if (S.Kind = tyChar) and (S.Size = 1) then Result := IfThen(T = tAnsi, 5, IfThen(T = tRaw, 6, 7))
      else if (S.Kind = tyPointer) and (S.Elem = tAnsiChar) then Result := IfThen(T = tAnsi, 8, IfThen(T = tRaw, 9, 10))
      else if S.Kind = tyStr then Result := IfThen(T = tAnsi, 25, 26)
      else if S.Kind in [tyString, tyChar] then Result := IfThen(T = tAnsi, 30, 31)
      else if (S.Kind = tyPointer) and (S.Elem = tChar) then Result := 33
      else if (S.Kind = tyArray) and (S.Elem = tAnsiChar) then Result := 12;
    tyString:
      if S.Kind = tyAnsi then Result := 12
      else if (S.Kind = tyPointer) and (S.Elem = tAnsiChar) then Result := 16
      else if S.Kind = tyStr then Result := IfThen(Length(E.Val.S) = 1, 2, 1) // 'x' önce Char'dır
      else if S.Kind = tyChar then Result := 10
      else if (S.Kind = tyPointer) and (S.Elem = tChar) then Result := 15;
    tyDynArray:
      if S.Kind = tyNil then Result := 5
      else if S.Kind = tyArrLit then Result := LitScore(8);
    tySet:
      if S.Kind = tyArrLit then Result := 4
      else if (S.Kind = tySet) and SameSet(S, T) then Result := 1;
    tyOpenArray:
      if (S.Kind in [tyArray, tyDynArray, tyOpenArray]) and (S.Elem.C = T.Elem.C) then Result := 2
      else if P.AnyConst and (S.Kind <> tyArrLit) then Result := -1
      else if S.Kind = tyArrLit then
        if P.AnyConst then Result := 60 else Result := LitScore(6);
    tyInt:
      if S.Kind = tyInt then
        if (T.Size > S.Size) and (T.Signed or not S.Signed) then
          Result := T.Size - S.Size + IfThen(T.Signed <> S.Signed, 1, 0)
        else
          Result := 40 + Abs(S.Size - T.Size);
    tyFloat:
      if S.Kind = tyFloat then
      begin
        // Puanlar dcc64'te ölçüldü: Single < Double < Extended
        if T.Size < S.Size then
          Result := 20
        else if S = tExtended then
          Result := 10
        else if T = tExtended then
          Result := IfThen(S.Size = 4, 5, 2)
        else
          Result := IfThen(S.Size = 4, 3, 1);
      end
      else if (S.Kind = tyCurrency) or S.Is64 and (S.Kind = tyInt) then
        Result := IfThen(S.Kind = tyInt, 60, 10) + IfThen(T = tExtended, 0, IfThen(T.Size = 8, 1, 2))
      else if S.Kind = tyInt then
        Result := 60 + IfThen(T = tExtended, 4, IfThen(T.Size = 8, 2, 0));
    tyCurrency:
      if S.Kind = tyInt then Result := 61
      else if (S = tExtended) or (S.Kind = tyFloat) and (E.Kind = ekConst) then Result := 1
      else if S.Kind = tyFloat then Result := 3;
    tyChar:
      if (S.Kind = tyChar) or ((S.Kind = tyStr) and (Length(E.Val.S) = 1)) then
        Result := 1 + IfThen((S.Kind = tyStr) and (T.Size = 1), 1, 0);
    tyBool, tyEnum:
      if S.Root = T.Root then
        Result := 1;
    tyPointer:
      if (S.Kind = tyStr) and (T.Elem = tChar) then
        Result := 12
      else if (S.Kind = tyStr) and (T.Elem = tAnsiChar) then
        Result := 14
      else if (S.Kind = tyNil) or ((S.Kind = tyPointer) and
         ((S.Elem = nil) or (T.Elem = nil) or (S.Elem.C = T.Elem.C))) then
        // nil ve türsüz işaretçi: PWideChar, PAnsiChar'dan önce gelir
        Result := 1 + Ord((T.Elem = tAnsiChar) and (S.Elem <> tAnsiChar));
  end;
end;

function NonNegative(E: TExpr): Boolean;
begin
  Result := not E.Typ.Signed or ((E.Kind = ekConst) and (E.Val.I >= 0));
end;

/// İşaretsiz değerin sığdığı bayt sayısı
function Width(E: TExpr): Integer;
begin
  if E.Kind <> ekConst then Result := E.Typ.Size
  else if E.Val.I <= $FF then Result := 1
  else if E.Val.I <= $FFFF then Result := 2
  else Result := 4;
end;

function TParser.CommonInt(A, B: TExpr): TType;
begin
  if A.Typ.Is64 or B.Typ.Is64 then
  begin
    if A.Typ.IsUInt64 or B.Typ.IsUInt64 then
      Exit(tUInt64);
    Exit(tInt64);
  end;
  if (A.Typ.Root = tCardinal) or (B.Typ.Root = tCardinal) then
  begin
    // Integer(7) açıkça yazılmışsa değişken gibi davranır: Cardinal ile Int64'e çıkar
    if NonNegative(A) and NonNegative(B) and not (A.Typ.Signed and A.Val.Typed) and
       not (B.Typ.Signed and B.Val.Typed) then
      Exit(tCardinal);
    Exit(tInt64);
  end;
  if NonNegative(A) and NonNegative(B) then
    Exit(tSoft);
  Result := tInteger;
end;

{$Q-}
function TParser.FoldInt(Op: TOp; A, B: TExpr; T: TType; const At: TToken): TExpr;
var
  X, Y, V: Int64;
  U: Boolean;
begin
  X := A.Val.I;
  Y := B.Val.I;
  // Delphi sabitleri gerçek değeriyle hesaplar: işaretsiz işlem yalnızca Int64'e
  // sığmayan değer varsa gerekir, eksi bir sayı da UInt64'ten küçüktür
  U := (A.Typ.IsUInt64 and (X < 0)) or (B.Typ.IsUInt64 and (Y < 0));
  if U and (Op in [opEQ, opNE, opLT, opLE, opGT, opGE]) then
  begin
    if not A.Typ.IsUInt64 and (X < 0) then
      Exit(BoolConst(Op in [opLT, opLE, opNE], At));
    if not B.Typ.IsUInt64 and (Y < 0) then
      Exit(BoolConst(Op in [opGT, opGE, opNE], At));
  end;
  V := 0;
  case Op of
    opAdd: V := X + Y;
    opSub: V := X - Y;
    opMul: V := X * Y;
    opDivI, opMod:
      begin
        if Y = 0 then
          Err(At, 'division by zero');
        if U then
          if Op = opDivI then V := Int64(UInt64(X) div UInt64(Y)) else V := Int64(UInt64(X) mod UInt64(Y))
        else if Op = opDivI then V := X div Y
        else V := X mod Y;
      end;
    opAnd: V := X and Y;
    opOr: V := X or Y;
    opXor: V := X xor Y;
    // 32 bitlik kaydırmada sonuç 32 bite sarar: 1 shl 31 eksi sayıdır
    opShl:
      if T.Size = 8 then V := X shl (Y and 63)
      else if T.Root = tCardinal then V := Cardinal(X shl (Y and 31))
      else V := Integer(X shl (Y and 31));
    opShr: if T.Size = 4 then V := Cardinal(X) shr (Y and 31) else V := X shr (Y and 63);
    opEQ: Exit(BoolConst(X = Y, At));
    opNE: Exit(BoolConst(X <> Y, At));
    opLT: if U then Exit(BoolConst(UInt64(X) < UInt64(Y), At)) else Exit(BoolConst(X < Y, At));
    opLE: if U then Exit(BoolConst(UInt64(X) <= UInt64(Y), At)) else Exit(BoolConst(X <= Y, At));
    opGT: if U then Exit(BoolConst(UInt64(X) > UInt64(Y), At)) else Exit(BoolConst(X > Y, At));
    opGE: if U then Exit(BoolConst(UInt64(X) >= UInt64(Y), At)) else Exit(BoolConst(X >= Y, At));
  end;
  // Int64'lük hesap, sonucu küçük olsa da Int64 kalır
  if T.Is64 and ((Op <> opAnd) or A.Typ.Is64 or B.Typ.Is64) then
  begin
    if not U and (V < 0) and not ((X >= 0) and (Y >= 0) and (Op in [opAdd, opMul, opShl])) then
      T := tInt64;
    Result := OrdConst(V, T, At);
  end
  else
    Result := IntConst(V, At);
end;

/// Yan etkisi olmayan ifade (çağrı içermez)
function Pure(E: TExpr): Boolean;
begin
  if E = nil then
    Exit(True);
  Result := (E.Kind <> ekCall) and (E.Args = nil) and Pure(E.A) and Pure(E.B);
end;

/// İki ifade harfi harfine aynı mı
function SameExpr(A, B: TExpr): Boolean;
begin
  if (A = nil) or (B = nil) then
    Exit(A = B);
  if A.Kind = ekIntr then
    Exit(False);
  Result := (A.Kind = B.Kind) and (A.Typ = B.Typ) and (A.Sym = B.Sym) and
    (A.Op = B.Op) and (A.Intr = B.Intr) and SameExpr(A.A, B.A) and SameExpr(A.B, B.B);
  if Result and (A.Kind = ekConst) then
    if A.Typ.Kind = tyFloat then
      Result := A.Val.F = B.Val.F
    else
      Result := A.Val.I = B.Val.I;
end;

/// Delphi'nin baştan 0 saydığı işlemler: x * 0, x and 0, x mod 1, x - x
function FoldsToZero(Op: TOp; A, B: TExpr): Boolean;

  function IsConst(E: TExpr; V: Integer): Boolean;
  begin
    Result := E.Kind = ekConst;
    if Result then
      if E.Typ.Kind = tyFloat then
        Result := E.Val.F = V
      else
        Result := E.Val.I = V;
  end;

begin
  case Op of
    opMul, opAnd: Result := IsConst(A, 0) or IsConst(B, 0);
    opMod: Result := IsConst(B, 1);
    opSub: Result := SameExpr(A, B);
  else
    Result := False;
  end;
  Result := Result and Pure(A) and Pure(B);
end;

/// Sabit işlemi 53 bitlik hassasiyetle, tek yuvarlamayla yapar
function DoubleOp(Op: TOp; const X, Y: Double): Double;
var
  Old: TFPUPrecisionMode;
begin
  Result := 0;
  Old := SetPrecisionMode(pmDouble);
  try
    case Op of
      opAdd: Result := X + Y;
      opSub: Result := X - Y;
      opMul: Result := X * Y;
      opDivF: Result := X / Y;
    end;
  finally
    SetPrecisionMode(Old);
  end;
end;

{ --- Currency ---

  Değer 10000 ile çarpılı Int64'tür. Delphi ondalık işleme giren Currency'yi
  10000'e bölmez; sonuç "ölçekli" kalır (TExpr.Scaled: 10000'in kuvveti) ve
  bölme ancak değer bir yere verilirken, bir kez yapılır. Son basamağın
  Delphi ile aynı çıkması için sıra burada da aynıdır. }

function Pow1E4(N: Integer): Extended;
begin
  Result := 1;
  for N := 1 to N do
    Result := Result * 10000;
end;

/// Ölçeği giderilmiş ondalık değer. Currency de verilebilir.
function TParser.Unscale(E: TExpr): TExpr;
var
  N: Integer;
begin
  if E.Typ.Kind = tyCurrency then
  begin
    if E.Kind = ekConst then
      if E.Val.F <> 0 then
        Exit(FloatConst(E.Val.F, E.Tok))
      else
        Exit(FloatConst(E.Val.I / 10000, E.Tok));
    Result := NewExpr(ekConv, tExtended, E.Tok);
    Result.A := E;
    E := Result;
    E.Scaled := 1;
  end;
  N := E.Scaled;
  E.Scaled := 0;
  Result := E;
  if N > 0 then
    Result := MkBin(opDivF, E, FloatConst(Pow1E4(N), E.Tok), E.Tok)
  else if N < 0 then
    Result := MkBin(opMul, E, FloatConst(Pow1E4(-N), E.Tok), E.Tok);
end;

/// Currency'nin içindeki Int64 ve tersi
function TParser.CurRaw(E: TExpr): TExpr;
begin
  if E.Kind = ekConst then
    Exit(OrdConst(E.Val.I, tInt64, E.Tok));
  Result := NewExpr(ekConv, tInt64, E.Tok);
  Result.A := E;
end;

function TParser.CurOf(Raw: TExpr): TExpr;
begin
  if Raw.Kind = ekConst then
    Exit(OrdConst(Raw.Val.I, tCurrency, Raw.Tok));
  Result := NewExpr(ekConv, tCurrency, Raw.Tok);
  Result.A := Raw;
end;

function TParser.ToCurrency(E: TExpr): TExpr;
var
  N: Integer;
begin
  if E.Typ.Kind = tyCurrency then
    Exit(E);
  if E.Typ.Kind = tyInt then
  begin
    if (E.Kind = ekConst) and (Abs(E.Val.I) > High(Int64) div 10000) then
      Err(E.Tok, 'the number does not fit in Currency');
    Exit(CurOf(MkBin(opMul, Conv(E, tInt64), OrdConst(10000, tInt64, E.Tok), E.Tok)));
  end;
  if E.Scaled <> 0 then
    if E.Kind = ekConst then
      E := Unscale(E);
  if E.Kind = ekConst then
  begin
    if Abs(E.Val.F) > 922337203685477.5807 then
      Err(E.Tok, 'the number does not fit in Currency');
    Exit(OrdConst(Round(E.Val.F * 10000), tCurrency, E.Tok));
  end;
  N := 1 - E.Scaled;
  E.Scaled := 0;
  if N > 0 then
    E := MkBin(opMul, E, FloatConst(Pow1E4(N), E.Tok), E.Tok)
  else if N < 0 then
    E := MkBin(opDivF, E, FloatConst(Pow1E4(-N), E.Tok), E.Tok);
  Result := CurOf(Intrin(inRound, tInt64, E, E.Tok));
end;

/// En az biri Currency veya ölçekli olan sayı işlemi
function TParser.MkCur(Op: TOp; A, B: TExpr; const At: TToken): TExpr;
const
  COMPARE = [opEQ .. opGE];
var
  SA, SB, S: Integer;
  BothCur: Boolean;

  /// Virgülden sonra en çok 4 basamaklı ondalık sabit
  function IsCurConst(E: TExpr): Boolean;
  begin
    Result := (E.Kind = ekConst) and (E.Typ.Kind = tyFloat) and (Abs(E.Val.F) < 9E14) and
      (Round(E.Val.F * 10000) / 10000 = E.Val.F);
  end;

  procedure Open(var E: TExpr; WithCur: Boolean; out Scale: Integer);
  var
    X: TExpr;
  begin
    Scale := E.Scaled;
    if E.Typ.Kind = tyCurrency then
    begin
      Scale := 1;
      if E.Kind = ekConst then
        if WithCur then
          X := FloatConst(E.Val.I, E.Tok)
        else
        begin
          // Ondalık sayıyla işleme giren sabit, yazıldığı gibi kalır
          X := Unscale(E);
          Scale := 0;
        end
      else
      begin
        X := NewExpr(ekConv, tExtended, E.Tok);
        X.A := E;
      end;
      E := X;
    end;
    E.Scaled := 0;
  end;

  procedure Raise_(var E: TExpr; N: Integer);
  begin
    if N > 0 then
      E := MkBin(opMul, E, FloatConst(Pow1E4(N), At), At);
  end;

begin
  if (A.Typ.Kind = tyCurrency) and (Op in [opMul, opDivF]) and IsCurConst(B) then
    B := ToCurrency(B);
  if (B.Typ.Kind = tyCurrency) and (Op in [opMul, opDivF]) and IsCurConst(A) then
    A := ToCurrency(A);
  if (A.Typ.Kind in [tyInt, tyCurrency]) and (B.Typ.Kind in [tyInt, tyCurrency]) then
  begin
    if Op in [opAdd, opSub] + COMPARE then
    begin
      Result := MkBin(Op, CurRaw(ToCurrency(A)), CurRaw(ToCurrency(B)), At);
      if not (Op in COMPARE) then
        Result := CurOf(Result);
      Exit;
    end;
    if (Op = opMul) and (A.Typ.Kind = B.Typ.Kind) then
      Exit(RtlCall('_CurMul', [A, B], tCurrency, At));
    if (Op = opDivF) and (A.Typ.Kind = tyInt) then
      Exit(RtlCall('_CurDiv', [ToCurrency(A), B], tCurrency, At));
  end;
  BothCur := (A.Typ.Kind = tyCurrency) and (B.Typ.Kind = tyCurrency);
  Open(A, BothCur, SA);
  Open(B, BothCur, SB);
  case Op of
    opMul: S := SA + SB;
    opDivF: S := SA - SB;
  else
    S := Max(SA, SB);
    Raise_(A, S - SA);
    Raise_(B, S - SB);
  end;
  Result := MkBin(Op, A, B, At);
  if not (Op in COMPARE) then
  begin
    Result := Conv(Result, tExtended);
    Result.Scaled := S;
  end;
end;

/// E, "X Op sabit" biçiminde bir ondalık işlemse parçalarını verir
function WithConst(E: TExpr; Op: TOp; out X, Cst: TExpr): Boolean;
begin
  while (E.Kind = ekConv) and (E.Typ.Kind = tyFloat) and (E.Typ.Size = 8) and
        (E.A.Typ.Kind = tyFloat) and (E.A.Typ.Size = 8) do
    E := E.A;
  if (E.Kind <> ekBin) or (E.Op <> Op) or (E.Typ.Kind <> tyFloat) or E.ToSingle then
    Exit(False);
  X := E.A;
  Cst := E.B;
  if (Op = opMul) and (X.Kind = ekConst) then
  begin
    X := E.B;
    Cst := E.A;
  end;
  Result := (Cst.Kind = ekConst) and (X.Kind <> ekConst);
end;

function TParser.MkBin(Op: TOp; A, B: TExpr; const At: TToken): TExpr;
const
  COMPARE = [opEQ .. opGE];
var
  T: TType;
  X, Y, V: Extended;
  PX, PC, X1, X2: TExpr;
  Const2: Boolean;

  procedure Mismatch;
  begin
    Err(At, 'operator "%s" cannot be applied to types %s and %s', [At.Text, A.Typ.Title, B.Typ.Title]);
  end;

  /// 1.5 + 1 hâlâ Currency'ye sığan bir sabittir; çarpma ve bölme Double yapar
  function KeepCur: Boolean;
  begin
    Result := (Op in [opAdd, opSub]) and (A.Val.Cur or (A.Typ.Kind = tyInt)) and
      (B.Val.Cur or (B.Typ.Kind = tyInt));
  end;

const
  OPNAMES: array[TOp] of string = ('add', 'subtract', 'multiply', 'divide', 'intdivide', 'modulus',
    'bitwiseand', 'bitwiseor', 'bitwisexor', 'leftshift', 'rightshift', 'equal', 'notequal',
    'lessthan', 'lessthanorequal', 'greaterthan', 'greaterthanorequal');
  LOGICAL: array[opAnd .. opXor] of string = ('logicaland', 'logicalor', 'logicalxor');
  // System'deki opAdd, opSubtract... numaraları
  VAROPS: array[TOp] of Byte = (0, 1, 2, 3, 4, 5, 8, 9, 10, 6, 7, 14, 15, 16, 17, 18, 19);
begin
  if B.Typ.Kind <> tyNil then
    A := AutoCall(A);
  if A.Typ.Kind <> tyNil then
    B := AutoCall(B);
  if (A.Typ.Vari <> 0) and ((B.Typ.Kind <> tyRecord) or (B.Typ.Vari <> 0)) or
     (B.Typ.Vari <> 0) and (A.Typ.Kind <> tyRecord) then
  begin
    // Soldaki tek harfli sabit veya Char, WideString sayılır
    if (A.Typ.Kind = tyChar) and (A.Typ.Size = 2) or (A.Typ.Kind = tyStr) and (Length(A.Val.S) = 1) then
      A := VarCall('_VarOfWide', [A], tVariant, At);
    X1 := VarConv(A, tVariant);
    if A.Typ = tVariant then
      X1 := A;
    X2 := VarConv(B, tVariant);
    if B.Typ = tVariant then
      X2 := B;
    if (X1 = nil) or (X2 = nil) then
      Mismatch;
    if Op in COMPARE then
      Exit(VarCall('_VarTest', [X1, X2, IntConst(VAROPS[Op], At)], nil, At));
    Exit(VarCall('_VarCalc', [X1, X2, IntConst(VAROPS[Op], At)], nil, At));
  end;
  if (A.Typ.Kind = tyRecord) or (B.Typ.Kind = tyRecord) then
  begin
    Result := Operator_(OPNAMES[Op], [A, B], nil, At);
    if (Result = nil) and (Op in [opAnd .. opXor]) then
      Result := Operator_(LOGICAL[Op], [A, B], nil, At);
    if Result = nil then
      Mismatch;
    Exit;
  end;
  if (Op in [opEQ, opNE]) and (A.Typ.IsObj or A.Typ.IsProc or B.Typ.IsObj or B.Typ.IsProc) then
  begin
    // Nesne, sınıf, interface ve fonksiyon değerleri adresleriyle karşılaştırılır
    if not (A.Typ.Kind in [tyNil, tyPointer]) and not (B.Typ.Kind in [tyNil, tyPointer]) then
      if (A.Typ.Kind <> B.Typ.Kind) or (A.Typ.Kind = tyMethod) or
         (A.Typ.Kind = tyClass) and not A.Typ.Inherits(B.Typ) and not B.Typ.Inherits(A.Typ) then
        Mismatch;
    Result := NewExpr(ekBin, tBool, At);
    Result.Op := Op;
    Result.A := Conv(A, tPtr);
    Result.B := Conv(B, tPtr);
    Exit;
  end;
  // Tek harflik metin sabiti karakterle karşılaştırılıyorsa karakterdir
  if (A.Typ.Kind = tyChar) and (B.Typ.Kind = tyStr) and (Length(B.Val.S) = 1) then
    B := Coerce(B, A.Typ)
  else if (B.Typ.Kind = tyChar) and (A.Typ.Kind = tyStr) and (Length(A.Val.S) = 1) then
    A := Coerce(A, B.Typ);
  if (A.Typ.Kind = tyVoid) or (B.Typ.Kind = tyVoid) then
    Err(At, 'a procedure that returns no value cannot be used in an expression');

  if (A.Typ.Kind = tyArrLit) and (B.Typ.Kind = tyArrLit) then
    A := NaturalSet(A);
  if A.Typ.Kind = tyArrLit then
    A := Coerce(A, B.Typ)
  else if B.Typ.Kind = tyArrLit then
    B := Coerce(B, A.Typ);
  if A.Typ.Short and IsText(B) then
    A := ToAnsiStr(A, tAnsi);
  if B.Typ.Short and IsText(A) then
    B := ToAnsiStr(B, tAnsi);
  if (A.Typ.Kind in [tyString, tyAnsi]) and (B.Typ.Kind = tyPointer) and (B.Typ.Elem = tAnsiChar) then
    B := ToAnsiStr(B, tAnsi)
  else if (B.Typ.Kind in [tyString, tyAnsi]) and (A.Typ.Kind = tyPointer) and (A.Typ.Elem = tAnsiChar) then
    A := ToAnsiStr(A, tAnsi);
  if (A.Typ.Kind = tyString) and (B.Typ.Kind = tyPointer) and (B.Typ.Elem = tChar) then
    B := Coerce(B, tString)
  else if (B.Typ.Kind = tyString) and (A.Typ.Kind = tyPointer) and (A.Typ.Elem = tChar) then
    A := Coerce(A, tString);
  if IsText(A) and IsText(B) and
     ((Op = opAdd) or (Op in COMPARE) and not ((A.Typ.Kind = tyChar) and (B.Typ.Kind = tyChar))) then
    Exit(MkText(Op, A, B, At));
  if (A.Typ.Kind = tySet) and (B.Typ.Kind = tySet) then
    Exit(MkSet(Op, A, B, At));
  if (A.Typ.Kind = tyDynArray) or (B.Typ.Kind = tyDynArray) then
  begin
    if (Op = opAdd) and (A.Typ = B.Typ) then
      Exit(RtlCall('_ArrConcat', [A, B, TypeInfoExpr(A.Typ, At), IntConst(A.Typ.Elem.Size, At)], A.Typ, At));
    if (Op in [opEQ, opNE]) and ((A.Typ = B.Typ) or (A.Typ.Kind = tyNil) or (B.Typ.Kind = tyNil)) then
      Exit(MkBin(Op, Conv(A, tPtr), Conv(B, tPtr), At));
    Mismatch;
  end;
  if (A.Typ.Kind = tyPointer) and (A.Typ.Elem <> nil) and (Op in [opAdd, opSub]) then
  begin
    if B.Typ.Kind = tyInt then
    begin
      Result := NewExpr(ekBin, A.Typ, At);
      Result.Op := Op;
      Result.A := A;
      Result.B := Conv(MkBin(opMul, Conv(B, tInteger), IntConst(A.Typ.Elem.Size, At), At), tInteger);
      Exit;
    end;
    if (Op = opSub) and (B.Typ.Kind = tyPointer) and (B.Typ.Elem.C = A.Typ.Elem.C) then
      Exit(MkBin(opDivI, MkBin(opSub, Conv(A, tInteger), Conv(B, tInteger), At),
        IntConst(A.Typ.Elem.Size, At), At));
  end;
  if ((A.Typ.Kind = tyCurrency) or (B.Typ.Kind = tyCurrency) or (A.Scaled <> 0) or (B.Scaled <> 0)) and
     (A.Typ.Kind in [tyInt, tyFloat, tyCurrency]) and (B.Typ.Kind in [tyInt, tyFloat, tyCurrency]) and
     (Op in [opAdd, opSub, opMul, opDivF] + COMPARE) then
    Exit(MkCur(Op, A, B, At));
  Const2 := (A.Kind = ekConst) and (B.Kind = ekConst);

  if Op in [opDivI, opMod, opShl, opShr] then
  begin
    if (A.Typ.Kind <> tyInt) or (B.Typ.Kind <> tyInt) then
      Mismatch;
    if (Op in [opDivI, opMod]) and (B.Kind = ekConst) and (B.Val.I = 0) then
      Err(At, 'division by zero');
    if Op in [opShl, opShr] then
    begin
      if A.Typ.Size = 8 then T := A.Typ.Root
      else if A.Typ.Root = tCardinal then T := tCardinal
      else if NonNegative(A) and ((A.Kind <> ekConst) or (B.Kind <> ekConst)) then T := tSoft
      else T := tInteger;
    end
    else
      T := CommonInt(A, B);
    if Const2 then
      Exit(FoldInt(Op, A, B, T, At));
    if (T = tCardinal) and FoldsToZero(Op, A, B) then
      Exit(OrdConst(0, tSoft, At));
    Result := NewExpr(ekBin, T, At);
    Result.Op := Op;
    Result.A := Conv(A, T);
    if Op in [opShl, opShr] then
      Result.B := Conv(B, tInteger)
    else
      Result.B := Conv(B, T);
    Exit;
  end;

  if (Op in [opAnd, opOr, opXor]) and (A.Typ.Kind = tyBool) and (B.Typ.Kind = tyBool) then
  begin
    if Const2 then
      case Op of
        opAnd: Exit(BoolConst((A.Val.I and B.Val.I) <> 0, At));
        opOr: Exit(BoolConst((A.Val.I or B.Val.I) <> 0, At));
      else
        Exit(BoolConst(A.Val.I <> B.Val.I, At));
      end;
    Result := NewExpr(ekBin, tBool, At);
    Result.Op := Op;
    Result.A := A;
    Result.B := B;
    Exit;
  end;

  if (A.Typ.Kind = tyInt) and (B.Typ.Kind = tyInt) and (Op <> opDivF) then
  begin
    T := CommonInt(A, B);
    if Const2 then
      Exit(FoldInt(Op, A, B, T, At));
    if (T = tCardinal) and FoldsToZero(Op, A, B) then
      Exit(OrdConst(0, tSoft, At));
    Result := NewExpr(ekBin, T, At);
    Result.Op := Op;
    Result.A := Conv(A, T);
    Result.B := Conv(B, T);
    Result.SignMix := T.IsUInt64 and not (NonNegative(A) and NonNegative(B));
    if Op in COMPARE then
    begin
      Result.Typ := tBool;
      // Eşitlikte işaret önemsizdir: 64 bit olduğu gibi karşılaştırılır
      if (A.SignMix or B.SignMix) and (Op in [opEq, opNe]) and A.Typ.Is64 and B.Typ.Is64 then
        Exit;
      if A.SignMix or B.SignMix then
        Err(At, 'the mixed result of UInt64 and a signed number is being compared; convert it explicitly: Int64(...) or UInt64(...)');
      Result.Typ := tBool;
      if T.IsUInt64 and not (NonNegative(A) and NonNegative(B)) then
      begin
        Result.Mixed := True;
        if NonNegative(A) then Result.B := Conv(B, tInt64) else Result.A := Conv(A, tInt64);
      end;
    end
    else if (Op = opAnd) and (T = tInt64) and not A.Typ.Is64 and not B.Typ.Is64 then
    begin
      // Cardinal and Integer: sonuç 32 bite sığar, Delphi Cardinal sayar
      Result.Typ := tCardinal;
      Result.A := Conv(A, tCardinal);
      Result.B := Conv(B, tCardinal);
    end
    else if T = tSoft then
      if Op = opSub then
        Result.Typ := tInteger
      else if Op in [opAnd, opOr, opXor] then
        case Max(Width(A), Width(B)) of
          1: Result.Typ := tByte;
          2: Result.Typ := tWord;
        end;
    Exit;
  end;

  if (A.Typ.Kind in [tyInt, tyFloat]) and (B.Typ.Kind in [tyInt, tyFloat]) and
     (Op in [opAdd, opSub, opMul, opDivF] + COMPARE) then
  begin
    T := tExtended; // ondalık işlemin sonucu hep Extended sayılır
    if Const2 then
    begin
      X := Conv(A, tExtended).Val.F;
      Y := Conv(B, tExtended).Val.F;
      V := 0;
      // dcc64 sabit çarpımı ve tam sayı içeren işlemi Double ile, ondalık
      // toplama/çıkarma/bölmeyi Extended ile hesaplar
      if (Op in [opAdd, opSub, opMul, opDivF]) and
         ((Op = opMul) or (A.Typ.Kind = tyInt) or (B.Typ.Kind = tyInt) or
          (A.Typ = tDouble) or (B.Typ = tDouble)) then
      begin
        Result := FloatConst(DoubleOp(Op, X, Y), At);
        Result.Val.Cur := KeepCur;
        Result.Typ := tDouble;
        Exit;
      end;
      case Op of
        opAdd: V := X + Y;
        opSub: V := X - Y;
        opDivF: V := X / Y; // 1.0 / 0.0 sonsuz demektir (System.Math.Infinity)
        opEQ: Exit(BoolConst(X = Y, At));
        opNE: Exit(BoolConst(X <> Y, At));
        opLT: Exit(BoolConst(X < Y, At));
        opLE: Exit(BoolConst(X <= Y, At));
        opGT: Exit(BoolConst(X > Y, At));
        opGE: Exit(BoolConst(X >= Y, At));
      end;
      Result := FloatConst(V, At);
      Result.Val.Cur := KeepCur;
      Exit;
    end;
    if FoldsToZero(Op, A, B) then
    begin
      Result := FloatConst(0, At);
      Result.Typ := tDouble;
      Exit;
    end;
    // Delphi'nin Win64 derleyicisi sabitleri öne toplar; son basamağın aynı
    // çıkması için sıra burada da aynıdır:
    //   (x * c1) * c2 = x * (c1 * c2),  (x / c1) / c2 = x / (c1 * c2),
    //   x * (y * c) = (x * y) * c
    if (Op in [opMul, opDivF]) and not ((tfNoExcess in At.Flags) and (A.Typ = tSingle) and (B.Typ = tSingle)) then
    begin
      if (Op = opMul) and (A.Kind = ekConst) and WithConst(B, opMul, PX, PC) then
        Exit(MkBin(opMul, PX, MkBin(opMul, PC, A, At), At));
      if (B.Kind = ekConst) and WithConst(A, Op, PX, PC) then
        Exit(MkBin(Op, PX, MkBin(opMul, PC, B, At), At));
      if (Op = opMul) and (A.Kind <> ekConst) and WithConst(B, opMul, PX, PC) then
        Exit(MkBin(opMul, MkBin(opMul, A, PX, At), PC, At));
    end;
    Result := NewExpr(ekBin, T, At);
    Result.Op := Op;
    Result.ToSingle := (tfNoExcess in At.Flags) and not (Op in COMPARE) and
      (A.Typ = tSingle) and (B.Typ = tSingle);
    if Result.ToSingle then
      Result.Typ := tSingle;
    // Sabit, Single işlemde bile çift duyarlıklı kalır
    Result.A := Conv(A, T);
    Result.B := Conv(B, T);
    if Op in COMPARE then
      Result.Typ := tBool;
    Exit;
  end;

  if (Op in COMPARE) and
     ((A.Typ.IsOrdinal and (A.Typ.Kind = B.Typ.Kind) and
       ((A.Typ.Root = B.Typ.Root) or (A.Typ.Kind = tyChar))) or
      ((A.Typ.Kind in [tyPointer, tyNil]) and (B.Typ.Kind in [tyPointer, tyNil]))) then
  begin
    if Const2 and A.Typ.IsOrdinal then
      Exit(FoldInt(Op, A, B, tInteger, At));
    Result := NewExpr(ekBin, tBool, At);
    Result.Op := Op;
    Result.A := A;
    Result.B := B;
    Exit;
  end;
  Mismatch;
  Result := nil;
end;

function TParser.MkNeg(E: TExpr; const At: TToken): TExpr;
var
  T: TType;
begin
  E := AutoCall(E);
  if E.Typ.Vari <> 0 then
    Exit(VarCall('_VarSign', [E], nil, At));
  if E.Typ.Kind = tyRecord then
  begin
    Result := Operator_('negative', [E], nil, At);
    if Result <> nil then
      Exit;
  end;
  if E.Typ.Kind = tyFloat then
  begin
    if E.Kind = ekConst then
    begin
      Result := FloatConst(-E.Val.F, At);
      Result.Val.Cur := E.Val.Cur;
      Result.Typ := E.Typ;
      Exit;
    end;
    if E.Kind = ekNeg then
    begin
      E.A.Scaled := E.Scaled;
      Exit(E.A);
    end;
    Result := NewExpr(ekNeg, E.Typ, At);
    Result.A := E;
    Result.Scaled := E.Scaled;
    E.Scaled := 0;
    Exit;
  end;
  if E.Typ.Kind = tyCurrency then
  begin
    if E.Kind = ekConst then
    begin
      Result := OrdConst(-E.Val.I, tCurrency, At);
      Result.Val.F := -E.Val.F;
      Exit;
    end;
    Result := NewExpr(ekNeg, tCurrency, At);
    Result.A := E;
    Exit;
  end;
  if E.Typ.Kind <> tyInt then
    Err(At, 'type %s cannot be negated', [E.Typ.Title]);
  if E.Kind = ekConst then
    Exit(IntConst(-E.Val.I, At));
  if E.Typ.IsUInt64 then T := tUInt64
  else if E.Typ.Is64 or (E.Typ.Root = tCardinal) then T := tInt64
  else T := tInteger;
  Result := NewExpr(ekNeg, T, At);
  Result.A := Conv(E, T);
end;

function TParser.MkNot(E: TExpr; const At: TToken): TExpr;
var
  T: TType;
begin
  if E.Typ.Vari <> 0 then
    Exit(VarCall('_VarInvert', [E], nil, At));
  if E.Typ.Kind = tyBool then
  begin
    if E.Kind = ekConst then
      Exit(BoolConst(E.Val.I = 0, At));
    T := tBool;
  end
  else if E.Typ.Kind = tyInt then
  begin
    if E.Kind = ekConst then
      if E.Typ.Is64 then
      begin
        T := tInt64;
        // UInt64(5)'in tersi büyük sayıdır; Int64'ten gelen eksi değer ise artı olur
        if E.Typ.IsUInt64 and (E.Val.I >= 0) then
          T := tUInt64;
        Result := OrdConst(not E.Val.I, T, At);
        Result.Val.Typed := E.Val.Typed;
        Exit;
      end
      else if E.Typ.Root = tCardinal then
        Exit(IntConst(Cardinal(not E.Val.I), At))
      else
        Exit(IntConst(not E.Val.I, At));
    T := E.Typ.Root;
    if T.Signed and (T.Size < 4) then
      T := tInteger;
  end
  else
  begin
    Err(At, '"not" cannot be used with type %s', [E.Typ.Title]);
    T := nil;
  end;
  Result := NewExpr(ekNot, T, At);
  Result.A := Conv(E, T);
end;

function TParser.IsLValue(E: TExpr): Boolean;
begin
  case E.Kind of
    ekVar, ekDeref: Result := True;
    ekField: Result := (E.A.Typ.Kind = tyClass) or IsLValue(E.A);
    ekConv: Result := (E.Typ.Size = E.A.Typ.Size) and E.Typ.IsScalar and
      E.A.Typ.IsScalar and (E.Typ.Kind <> tyFloat) and (E.A.Typ.Kind <> tyFloat) and IsLValue(E.A);
    ekIndex: Result := (E.A.Typ.Kind in [tyDynArray, tyPointer]) or IsLValue(E.A);
  else
    Result := False;
  end;
end;

procedure TParser.CheckWritable(E: TExpr);
var
  X: TExpr;
begin
  if not IsLValue(E) then
    Err(E.Tok, 'cannot assign here; a variable is required');
  X := E;
  while X.Kind in [ekField, ekIndex, ekConv] do
  begin
    // Nesnenin alanı: nesneyi tutan değişken değişmiyor
    if (X.Kind = ekField) and (X.A.Typ.Kind = tyClass) then
      Exit;
    if X.Kind = ekConv then
      TakeAddress(X.A);
    if X.Kind = ekIndex then
    begin
      // Dizinin kendisi değil içeriği değişiyor
      if X.A.Typ.Kind in [tyDynArray, tyPointer] then
        Exit;
      if X.A.Typ.IsStr then
        X.Unique := True;
    end;
    X := X.A;
  end;
  if (X.Kind = ekVar) and X.Sym.ReadOnly and X.Sym.IsParam and (X.Sym.Mode = pmValue) then
    Err(E.Tok, '"%s" cannot be modified: it is an open array passed by value. Make the parameter var or use TArray', [X.Sym.Name]);
  if (X.Kind = ekVar) and X.Sym.ReadOnly then
    Err(E.Tok, '"%s" is a constant and cannot be modified', [X.Sym.Name]);
end;

procedure TParser.TakeAddress(E: TExpr);
begin
  while E.Kind in [ekField, ekIndex, ekConv] do
  begin
    if (E.Kind = ekIndex) and (E.A.Typ.Kind in [tyString, tyAnsi, tyDynArray, tyPointer, tyOpenArray]) then
      Exit;
    if (E.Kind = ekField) and (E.A.Typ.Kind = tyClass) then
      Exit;
    E := E.A;
  end;
  if (E.Kind = ekVar) and (FDead = 0) then
    E.Sym.InMemory := True;
end;

{ --- ifadeler --- }

/// Hedefi belli olmayan [ ... ] yazımı: elemanlarının türünden küme
function TParser.NaturalSet(E: TExpr): TExpr;
var
  T, S: TType;
begin
  T := nil;
  if E.Args <> nil then
  begin
    T := E.Args[0].Typ;
    if (T.Kind = tyStr) or (T.Kind = tyChar) then T := tAnsiChar
    else if T.Kind = tyEnum then T := T.Root
    else if T.Kind = tyInt then T := nil
    else if T.Kind <> tyBool then
      Exit(E);
  end;
  if T = nil then
    T := tByte;
  if not FSetTypes.TryGetValue(T, S) then
  begin
    S := SetOf(T, '', E.Tok);
    FSetTypes.Add(T, S);
  end;
  Result := CoerceLit(E, S);
end;

function TParser.ConstExpr: TExpr;
var
  T: TToken;
begin
  T := Tok;
  Result := ParseExpr;
  if Result.Typ.Kind = tyArrLit then
    Result := NaturalSet(Result);
  if Result.Kind <> ekConst then
    Err(T, 'constant expression expected');
end;

function TParser.OrdinalOf(E: TExpr): Int64;
begin
  if (E.Typ.Kind = tyStr) and (Length(E.Val.S) = 1) then
    Exit(Ord(E.Val.S[1]));
  if not E.Typ.IsOrdinal then
    Err(E.Tok, 'ordinal value expected but %s found', [E.Typ.Title]);
  Result := E.Val.I;
end;

function TParser.ParseExpr: TExpr;
var
  Save: Boolean;
begin
  Save := FNoCall;
  FNoCall := False;
  try
    Result := ParseRelation;
  finally
    FNoCall := Save;
  end;
end;

function TParser.ParseRelation: TExpr;
var
  T: TToken;
  Op: TOp;
begin
  Result := ParseSimple;
  while True do
  begin
    T := Tok;
    if T.Kind = tkSym then
    begin
      if T.Key = '=' then Op := opEQ
      else if T.Key = '<>' then Op := opNE
      else if T.Key = '<' then Op := opLT
      else if T.Key = '<=' then Op := opLE
      else if T.Key = '>' then Op := opGT
      else if T.Key = '>=' then Op := opGE
      else Exit;
    end
    else if IsKw('in') then
    begin
      Next;
      Result := MkIn(Result, ParseSimple, T);
      Continue;
    end
    else if IsKw('is') or IsKw('as') then
    begin
      Result := MkIsAs(Result, T);
      Continue;
    end
    else
      Exit;
    Next;
    Result := MkBin(Op, Result, ParseSimple, T);
  end;
end;

function TParser.ParseSimple: TExpr;
var
  T: TToken;
  Op: TOp;
begin
  T := Tok;
  // Baştaki eksi, Delphi'de yalnızca ilk çarpana aittir: -a and 7 = (-a) and 7
  Result := ParseTerm;
  while True do
  begin
    T := Tok;
    if IsSym('+') then Op := opAdd
    else if IsSym('-') then Op := opSub
    else if IsKw('or') then Op := opOr
    else if IsKw('xor') then Op := opXor
    else Exit;
    Next;
    Result := MkBin(Op, Result, ParseTerm, T);
  end;
end;

function TParser.ParseTerm: TExpr;
var
  T: TToken;
  Op: TOp;
begin
  Result := ParseFactor;
  while True do
  begin
    T := Tok;
    if IsSym('*') then Op := opMul
    else if IsSym('/') then Op := opDivF
    else if IsKw('div') then Op := opDivI
    else if IsKw('mod') then Op := opMod
    else if IsKw('and') then Op := opAnd
    else if IsKw('shl') then Op := opShl
    else if IsKw('shr') then Op := opShr
    else Exit;
    Next;
    Result := MkBin(Op, Result, ParseFactor, T);
  end;
end;

/// ^T
function TParser.PointerTo(T: TType): TType;
begin
  Result := TType.Create(tyPointer, '', 4);
  Result.Elem := T;
end;

function TParser.ParseFactor: TExpr;
var
  T: TToken;
  E: TExpr;
  S: TSym;
  Save: Boolean;
begin
  T := Tok;
  if AcceptKw('not') then
    Exit(MkNot(ParseFactor, T));
  if AcceptSym('-') then
    Exit(MkNeg(ParseFactor, T));
  if AcceptSym('+') then
    Exit(ParseFactor);
  if AcceptSym('@') then
  begin
    Save := FNoCall;
    FNoCall := True;
    try
      E := ParsePrimary;
    finally
      FNoCall := Save; // kütüphanedeki desteklenmeyen sabit, hata yakalanıp geçilir
    end;
    if E.Kind = ekFuncName then
    begin
      E.NoArgs := True; // @ ile alındı
      Exit(E);
    end;
    if (E.Typ.Kind in [tyProc, tyMethod]) and IsLValue(E) then
      Exit(Conv(E, tPtr)); // fonksiyon değişkeninde gösterdiği fonksiyon
    if (E.Kind = ekConst) and (E.Typ.Kind = tyStr) then
    begin
      // @SMetin: resourcestring'in yeri (PResStringRec)
      S := TSym.Create(skVar, 'res$', tString);
      S.ReadOnly := True;
      SetLength(S.InitData, 4);
      SetLength(S.Fixups, 1);
      S.Fixups[0].S := E.Val.S;
      if E.Val.S = '' then
        S.Fixups := nil;
      Result := NewExpr(ekAddr, PointerTo(tString), T);
      Result.A := NewExpr(ekVar, tString, T);
      Result.A.Sym := S;
      Exit;
    end;
    if not IsLValue(E) then
      Err(T, '"@" expects a variable or function name');
    // const metnin harfinin adresi yalnızca okumak içindir, metin ayrıştırılmaz
    if (E.Kind = ekIndex) and E.A.Typ.IsStr and
       not ((E.A.Kind = ekVar) and E.A.Sym.ReadOnly) then
      CheckWritable(E);
    TakeAddress(E);
    Result := NewExpr(ekAddr, tPtr, T);
    Result.A := E;
    Exit;
  end;
  Result := ParsePrimary;
end;

/// Integer.MaxValue, Double.NaN gibi tür sabitleri; tanınmazsa nil
function TParser.TypeValue(T: TType; const N: TToken): TExpr;
const
  MAX_DBL: Double = 1.7976931348623157081E308;
var
  X: Extended;
begin
  Result := nil;
  if T.Kind = tyInt then
  begin
    if N.Key = 'maxvalue' then
      Result := OrdConst(IfThen(T.IsUInt64, -1, T.Hi), T, N)
    else if N.Key = 'minvalue' then
      Result := OrdConst(IfThen(T.IsUInt64, 0, T.Lo), T, N)
    else if N.Key = 'size' then
      Result := IntConst(T.Size, N);
    Exit;
  end;
  if N.Key = 'maxvalue' then
    X := IfThen(T.Size = 4, 3.4028234663852885981E38, MAX_DBL)
  else if N.Key = 'minvalue' then
    X := -IfThen(T.Size = 4, 3.4028234663852885981E38, MAX_DBL)
  else if N.Key = 'epsilon' then
    X := IfThen(T.Size = 4, 1.4012984643248170709E-45, 4.9406564584124654418E-324)
  else if N.Key = 'positiveinfinity' then
    X := Infinity
  else if N.Key = 'negativeinfinity' then
    X := NegInfinity
  else if N.Key = 'nan' then
    X := NaN
  else
    Exit;
  Result := FloatConst(X, N);
  Result.Typ := T;
end;

function TParser.ParsePrimary: TExpr;
var
  T: TToken;
  S: TSym;
  E: TExpr;
  AT: TType;
  Found: TScope;
begin
  T := Tok;
  case T.Kind of
    tkInt:
      begin
        Next;
        Exit(IntConst(Int64(T.I), T, True));
      end;
    tkFloat:
      begin
        Next;
        Result := FloatConst(T.F, T);
        Result.Val.Cur := (Pos('E', UpperCase(T.Text)) = 0) and (Length(T.Text) - Pos('.', T.Text) <= 4) and
          (Abs(T.F) < 922337203685477);
        if Pos('E', UpperCase(T.Text)) > 0 then
        begin
          // 1E2, 5E-1: üslü yazılan sabit Double'dır ve işlemi de Double yapar
          Result.Val.F := Double(T.F);
          Result.Typ := tDouble;
        end;
        if IsSym('.') then // 1.5.ToString
          Result := ParseSuffix(Result);
        Exit;
      end;
    tkStr:
      begin
        Next;
        Result := NewExpr(ekConst, tStrLit, T);
        Result.Val.S := T.Text;
        if IsSym('[') or IsSym('.') then // 'abc'[I], 'abc'.Length
          Result := ParseSuffix(Coerce(Result, tString));
        Exit;
      end;
    tkSym:
      begin
        if AcceptSym('(') then
        begin
          Result := ParseExpr;
          ExpectSym(')');
          Exit(ParseSuffix(Result));
        end;
        if AcceptSym('[') then
        begin
          Result := NewExpr(ekArrayLit, tArrLit, T);
          if not IsSym(']') then
            repeat
              E := ParseExpr;
              Result.Args := Result.Args + [E, nil];
              if AcceptSym('..') then
                Result.Args[High(Result.Args)] := ParseExpr;
            until not AcceptSym(',');
          ExpectSym(']');
          Exit;
        end;
      end;
    tkKeyword:
      begin
        if AcceptKw('nil') then
          Exit(NewExpr(ekConst, tNilType, T));
        if AcceptKw('string') then
        begin
          if IsSym('.') then
            Exit(ParseSuffix(TypeExpr(tString, T)));
          ExpectSym('(');
          E := ParseExpr;
          ExpectSym(')');
          Exit(ParseSuffix(Cast(E, tString, T)));
        end;
        if IsKw('inherited') then
        begin
          Result := ParseInherited;
          if Result <> nil then
            Result := ParseSuffix(Result);
          Exit;
        end;
        if IsKw('function') or IsKw('procedure') then
          Exit(ParseAnon);
        if IsKw('if') then
          NotYet(T, 'the if ... then ... else expression', 4);
      end;
    tkIdent:
      begin
        if (T.Key = 'tarray') and (PeekKey = '<') then
        begin
          Next;
          AT := ParseTArray;
          Exit(ParseSuffix(TypeExpr(AT, T)));
        end;
        S := ParseSymRef;
        T := FToks.List[FPos - 1];
        if (T.Key = 'self') and (S.Kind = skVar) and (S.Owner <> nil) and not IsSym('.') then
          S.Owner.SelfTested := True
        else if (T.Key = 'self') and (S.Kind = skVar) and (S.Owner <> nil) then
          S.Owner.UsesSelf := True;
        if (FFound <> nil) and (S.Kind in [skField, skRoutine, skProperty, skGeneric]) then
        begin
          Found := FFound;
          Exit(ParseSuffix(Member(BaseOf(Found, T), Found.OfType, S, T, False)));
        end;
        case S.Kind of
          skConst:
            begin
              Result := NewExpr(ekConst, S.Typ, T);
              Result.Val := S.Val;
              if S.Typ.Kind <> tyStr then
                Exit(ParseSuffix(Result));
              if IsSym('[') or IsSym('.') then
                Result := ParseSuffix(Coerce(Result, tString));
              Exit;
            end;
          skVar:
            Exit(ParseSuffix(VarExpr(S, T)));
          skRoutine:
            Exit(ParseSuffix(ParseCall(S, T)));
          skBuiltin:
            Exit(ParseSuffix(ParseBuiltin(S, T)));
          skType:
            Exit(ParseSuffix(TypeExpr(S.Typ, T)));
        end;
      end;
  end;
  Err(T, 'expression expected but "%s" found', [T.Text]);
  Result := nil;
end;

function TParser.ParseSuffix(E: TExpr): TExpr;
var
  T, N: TToken;
  I: TExpr;
begin
  Result := E;
  while True do
  begin
    T := Tok;
    if IsSym('^') then
    begin
      Result := AutoCall(Result);
      if Result.Typ.Kind <> tyPointer then
        Err(T, '"^" can only be used with a pointer');
      Next;
      if Result.Typ.Elem = nil then // TTür(P^) veya türsüz parametreye
        E := NewExpr(ekDeref, TType.Create(tyUntyped, 'untyped', 4), T)
      else
        E := NewExpr(ekDeref, Result.Typ.Elem, T);
      E.A := Result;
      Result := E;
    end
    else if IsSym('.') then
    begin
      Result := AutoCall(Result);
      if (Result.Typ.Kind = tyPointer) and (Result.Typ.Elem <> nil) and
         (Result.Typ.Elem.Kind = tyRecord) then
      begin
        E := NewExpr(ekDeref, Result.Typ.Elem, T);
        E.A := Result;
        Result := E;
      end;
      Next;
      N := Tok;
      if not (N.Kind in [tkIdent, tkKeyword]) then
        Err(N, 'identifier expected but "%s" found', [N.Text]);
      Next;
      Result := DotMember(Result, nil, N, False);
    end
    else if IsSym('(') and Result.Typ.IsProc then
      Result := CallPtr(Result, T)
    else if IsSym('[') then
    begin
      Result := AutoCall(Result);
      // Dizi gösteren işaretçi: P[I] = P^[I]
      if (Result.Typ.Kind = tyPointer) and (Result.Typ.Elem <> nil) and
         (Result.Typ.Elem.Kind in [tyArray, tyString, tyAnsi, tyDynArray]) then
      begin
        E := NewExpr(ekDeref, Result.Typ.Elem, T);
        E.A := Result;
        Result := E;
      end;
      if Result.Typ.Vari <> 0 then
      begin
        // Variant dizisi: V[I], V[I, J]
        Next;
        E := NewExpr(ekArrayLit, tArrLit, T);
        repeat
          E.Args := E.Args + [Coerce(ParseExpr, tInteger), nil];
        until not AcceptSym(',');
        ExpectSym(']');
        if IsSym(':=') then
        begin
          Result.Tok := T;
          I := NewExpr(ekProp, tVariant, T);
          I.A := Result;
          I.Args := [E];
          Exit(I);
        end;
        Result := VarCall('_VarItem', [Result, E], nil, T);
        Continue;
      end;
      if (Result.Typ.Kind in [tyClass, tyIntf, tyRecord]) and (Result.Typ.DefProp <> nil) then
      begin
        Result := Member(Result, nil, Result.Typ.DefProp, T, False);
        Continue;
      end;
      Next;
      repeat
        if Result.Typ.Kind in [tyString, tyAnsi, tyDynArray, tyOpenArray, tyPointer] then
        begin
          if (Result.Typ.Kind = tyPointer) and (Result.Typ.Elem = nil) then
            Err(T, 'cannot read through an untyped pointer');
          I := NumOf(ParseExpr, tInteger);
          if I.Typ.Kind <> tyInt then
            Err(I.Tok, 'the index must be an integer, but %s found', [I.Typ.Title]);
          if Result.Typ.IsStr and (tfZeroBased in T.Flags) then
            I := MkBin(opAdd, I, IntConst(1, I.Tok), I.Tok);
          if (I.Kind = ekConst) and (Result.Typ.Kind <> tyPointer) and
             (I.Val.I < Ord(Result.Typ.IsStr)) then
            Err(I.Tok, 'the index must be at least %d', [Ord(Result.Typ.IsStr)]);
          if Result.Typ.Kind = tyString then
            E := NewExpr(ekIndex, tChar, T)
          else
            E := NewExpr(ekIndex, Result.Typ.Elem, T);
          E.A := Result;
          E.B := Conv(IndexIn(I, Result, T), tInteger);
          Result := E;
          Continue;
        end;
        if Result.Typ.Kind <> tyArray then
          Err(T, '"[ ]" cannot be used here: %s is not an array', [Result.Typ.Title]);
        I := ParseExpr;
        if (I.Typ.Kind = tyStr) and (Result.Typ.Index.Kind = tyChar) then
          I := Coerce(I, Result.Typ.Index);
        if not I.Typ.IsOrdinal or ((I.Typ.Kind <> Result.Typ.Index.Kind)) or
           ((I.Typ.Kind = tyEnum) and (I.Typ.Root <> Result.Typ.Index.Root)) then
          Err(I.Tok, 'the array index must be of type %s, but %s found', [Result.Typ.Index.Title, I.Typ.Title]);
        if (I.Kind = ekConst) and ((I.Val.I < Result.Typ.Index.Lo) or (I.Val.I > Result.Typ.Index.Hi)) then
          Err(I.Tok, 'array index out of bounds: must be between %d and %d',
            [Result.Typ.Index.Lo, Result.Typ.Index.Hi]);
        E := NewExpr(ekIndex, Result.Typ.Elem, T);
        E.A := Result;
        if I.Typ.Kind = tyInt then
          I := InRange(I, Result.Typ.Index.Lo, Result.Typ.Index.Hi, T);
        if I.Typ.Is64 then
          I := Conv(I, tInteger);
        E.B := I;
        Result := E;
      until not AcceptSym(',');
      ExpectSym(']');
    end
    else
      Exit;
  end;
end;

function TParser.ParseArgs: TArray<TExpr>;
begin
  Result := [];
  if not AcceptSym('(') then
    Exit;
  if AcceptSym(')') then
    Exit;
  repeat
    Result := Result + [ParseExpr];
  until not AcceptSym(',');
  ExpectSym(')');
end;

function TParser.ParseCall(S: TSym; const At: TToken): TExpr;
begin
  Result := MethodCall(S, nil, nil, At, False);
end;

/// TObject.ClassInfo; kullanılmıyorsa sınıfların TypeInfo'su üretilmez
function TParser.ClassInfoRoutine: TRoutine;
var
  S: TSym;
begin
  Result := nil;
  S := FindMember(FSystem.Intf['tobject'].Typ, 'classinfo');
  if S <> nil then
    Result := S.Routines[0];
end;

function TParser.GetIIntf: TType;
begin
  Result := FSystem.Intf['iinterface'].Typ;
end;

/// Türün TTypeKind içindeki sırası
function TParser.KindOf(T: TType): Integer;
begin
  case T.Kind of
    tyInt: if T.C = tComp then Result := 4 else if T.Size = 8 then Result := 16 else Result := 1;
    tyEnum, tyBool: Result := 3;
    tyFloat, tyCurrency: Result := 4;
    tySet: Result := 6;
    tyClass: Result := 7;
    tyMethod: Result := 8;
    tyChar: Result := IfThen(T.Size = 1, 2, 9);
    tyArray: Result := IfThen(T.Short, 5, 13);
    tyAnsi: Result := 10;
    tyRecord: Result := IfThen(T.Vari <> 0, 12, 14);
    tyIntf, tyRef: Result := 15;
    tyDynArray: Result := 17;
    tyString: Result := 18;
    tyClassRef: Result := 19;
    tyPointer: Result := 20;
    tyProc: Result := 21;
  else
    Result := 0;
  end;
end;

/// Generic kütüphanede basit iki değerin karşılaştırılması: eşit mi, yoksa sıra mı
function TParser.CompareValues(A, B: TExpr; Equal: Boolean; const At: TToken): TExpr;
var
  T: TType;
begin
  T := A.Typ;
  if T.Vari <> 0 then
  begin
    if Equal then
      Exit(MkBin(opEQ, A, B, At));
    Exit(MkBin(opSub, Conv(MkBin(opGT, A, B, At), tInteger), Conv(MkBin(opLT, A, B, At), tInteger), At));
  end;
  if not (T.Kind in [tyInt, tyEnum, tyBool, tyFloat, tyCurrency, tyChar, tyString, tyAnsi, tyPointer, tyClass,
      tyClassRef, tyIntf, tyRef, tyProc]) or not Equal and T.IsStr then
  begin
    if FDead = 0 then
      Err(At, 'type %s cannot be compared directly', [T.Title]);
    if Equal then
      Exit(OrdConst(0, tBool, At));
    Exit(IntConst(0, At));
  end;
  if T.Kind in [tyPointer, tyClass, tyClassRef, tyIntf, tyRef, tyProc] then
  begin
    A := Conv(A, tCardinal);
    B := Conv(B, tCardinal);
  end;
  if Equal then
    Exit(MkBin(opEQ, A, B, At));
  if (T.Size < 4) and (T.Kind <> tyFloat) then
    Exit(MkBin(opSub, Conv(A, tInteger), Conv(B, tInteger), At));
  Result := MkBin(opSub, Conv(MkBin(opGT, A, B, At), tInteger), Conv(MkBin(opLT, A, B, At), tInteger), At);
end;

function TParser.ParseBuiltin(S: TSym; const At: TToken): TExpr;
var
  K: string;
  E, V: TExpr;
  T: TType;
  X: Extended;
  List: TArray<TExpr>;
  I: Integer;

  function Arg: TExpr;
  begin
    ExpectSym('(');
    Result := ParseExpr;
    ExpectSym(')');
  end;

  /// Low, High, SizeOf, Length, Default: tür adı veya değişken alır
  function TypeArg: TType;
  var
    Start: Integer;
    R: TSym;
  begin
    ExpectSym('(');
    Start := FPos;
    V := nil;
    if IsKw('string') or IsWord('tarray') then
    begin
      Result := ParseType('');
      ExpectSym(')');
      Exit;
    end;
    if Tok.Kind = tkIdent then
    begin
      R := ParseSymRef;
      // TSinif.TIcTur
      while (R <> nil) and (R.Kind = skType) and IsSym('.') and (R.Typ.Members <> nil) do
      begin
        Next;
        R := MemberSym(R.Typ, Tok.Key);
        Next;
      end;
      if (R <> nil) and (R.Kind = skType) and IsSym(')') then
      begin
        Next;
        Exit(R.Typ);
      end;
      FPos := Start;
    end;
    V := ParseExpr;
    ExpectSym(')');
    Result := V.Typ;
  end;

  function Intr(I: TIntrinsic; RT: TType; A: TExpr): TExpr;
  begin
    Result := NewExpr(ekIntr, RT, At);
    Result.Intr := I;
    Result.A := A;
  end;

  function FloatArg: TExpr;
  begin
    Result := NumOf(Arg, tExtended);
    if not (Result.Typ.Kind in [tyInt, tyFloat, tyCurrency]) then
      Err(Result.Tok, 'number expected but %s found', [Result.Typ.Title]);
    if (Result.Typ.Kind <> tyFloat) or (Result.Scaled <> 0) then
      Result := Conv(Result, tExtended);
  end;

begin
  K := S.Name;
  if (K = 'low') or (K = 'high') then
  begin
    T := TypeArg;
    if (V <> nil) and (T.Kind in [tyString, tyAnsi, tyDynArray, tyOpenArray]) then
    begin
      if K = 'low' then
        Exit(IntConst(Ord(T.IsStr and not (tfZeroBased in At.Flags)), At));
      if T.Kind = tyOpenArray then
        Exit(V.B);
      Result := LengthExpr(V, At);
      if (T.Kind = tyDynArray) or (tfZeroBased in At.Flags) then
        Result := MkBin(opSub, Result, IntConst(1, At), At);
      Exit;
    end;
    if T.Kind = tyArray then
      T := T.Index;
    if (T.IsStr or (T.Kind = tyStr)) and (K = 'low') then
      Exit(IntConst(Ord(not (tfZeroBased in At.Flags)), At));
    if not T.IsOrdinal then
      Err(At, 'type %s has no bounds', [T.Title]);
    Exit(OrdConst(IfThen(K = 'low', T.Lo, T.Hi), T, At));
  end;
  if K = 'sizeof' then
    Exit(IntConst(TypeArg.Size, At));
  if K = 'gettypekind' then
    Exit(OrdConst(KindOf(TypeArg), SysType('ttypekind'), At));
  if K = 'ismanagedtype' then
    Exit(OrdConst(Ord(TypeArg.IsManaged), tBool, At));
  if K = 'hasweakref' then
  begin
    TypeArg;
    Exit(OrdConst(0, tBool, At));
  end;
  if K = '__iscurrency' then
    Exit(OrdConst(Ord(TypeArg.Kind = tyCurrency), tBool, At));
  if K = '__elemsize' then
  begin
    T := TypeArg;
    if T.Elem <> nil then
      Exit(IntConst(T.Elem.Size, At));
    Exit(IntConst(0, At));
  end;
  if K = 'typeinfo' then
  begin
    T := TypeArg;
    if FDead <> 0 then
      Exit(NewExpr(ekZero, tPtr, At));
    if not HasRtti(T) then
      Err(At, 'type %s has no TypeInfo', [T.Title]);
    Result := TypeInfoExpr(T, At);
    Result.Val.I := 1; // Delphi'nin TTypeInfo düzeni
    Exit;
  end;
  if (K = '__compare') or (K = '__equal') then
  begin
    List := ParseArgs;
    Exit(CompareValues(List[0], List[1], K = '__equal', At));
  end;
  if K = 'length' then
  begin
    T := TypeArg;
    if V <> nil then
      Exit(LengthExpr(NumOf(V, tString), At));
    if T.Kind <> tyArray then
      Err(At, 'Length expects a string or array, but %s found', [T.Title]);
    Exit(IntConst(T.Index.Hi - T.Index.Lo + 1, At));
  end;
  if K = '__heapbase' then
    Exit(Intrin(inHeapBase, tInteger, nil, At));
  if K = '__memsize' then
    Exit(Intrin(inMemSize, tInteger, nil, At));
  if K = '__runerror' then
    Exit(Intrin(inRunError, TType.Create(tyVoid, 'procedure', 0), Conv(Arg, tInteger), At));
  if K = '__memgrow' then
    Exit(Intrin(inMemGrow, tInteger, Conv(Arg, tInteger), At));
  if K = 'copy' then
  begin
    List := ParseArgs;
    if not (Length(List) in [1..3]) then
      Err(At, 'Copy takes 1 to 3 parameters');
    E := NumOf(List[0], tString);
    if IsAnsi(E) or (E.Typ.Kind = tyPointer) and (E.Typ.Elem = tAnsiChar) then
    begin
      if E.Typ.Kind <> tyAnsi then
        E := Coerce(E, tAnsi);
    end
    else if IsText(E) or (E.Typ.Kind = tyPointer) then
      E := Coerce(E, tString);
    if not E.Typ.IsHandle then
      Err(At, 'Copy expects a string or dynamic array, but %s found', [E.Typ.Title]);
    if Length(List) < 2 then
      List := List + [IntConst(Ord(E.Typ.IsStr), At)];
    if Length(List) < 3 then
      List := List + [IntConst(MaxInt, At)];
    List[0] := E;
    List[1] := Coerce(List[1], tInteger);
    List[2] := Coerce(List[2], tInteger);
    if E.Typ.Kind = tyString then
      Exit(RtlCall('_StrCopy', List, tString, At));
    if E.Typ.Kind = tyAnsi then
      Exit(RtlCall('_AnsiCopy', List, E.Typ, At));
    Exit(RtlCall('_ArrCopy', List + [TypeInfoExpr(E.Typ, At), IntConst(E.Typ.Elem.Size, At)], E.Typ, At));
  end;
  if K = 'concat' then
  begin
    List := ParseArgs;
    if List = nil then
      Err(At, 'Concat takes at least one parameter');
    Result := List[0];
    if IsText(Result) and not IsAnsi(Result) then
      Result := Coerce(Result, tString);
    for I := 1 to High(List) do
      Result := MkBin(opAdd, Result, List[I], At);
    Exit;
  end;
  if K = 'default' then
  begin
    T := TypeArg;
    Exit(NewExpr(ekZero, T, At));
  end;

  if (K = 'abs') or (K = 'sqr') then
  begin
    E := NumOf(Arg, tExtended);
    if E.Scaled <> 0 then
      E := Unscale(E);
    if E.Typ.Kind = tyCurrency then
      if K = 'sqr' then
        E := Unscale(E)
      else if E.Kind = ekConst then
        Exit(OrdConst(Abs(E.Val.I), tCurrency, At))
      else
        Exit(Intr(inAbs, tCurrency, E));
    if not (E.Typ.Kind in [tyInt, tyFloat]) then
      Err(At, '%s expects a number', [K]);
    if E.Typ.Kind = tyInt then
    begin
      if not E.Typ.Is64 then T := tInteger
      else if K = 'abs' then T := tInt64
      else T := E.Typ.Root;
      if E.Kind = ekConst then
      begin
        Result := IntConst(IfThen(K = 'abs', Abs(E.Val.I), E.Val.I * E.Val.I), At);
        if (K = 'abs') and E.Typ.Is64 then
          Result.Typ := E.Typ.Root;
        Exit;
      end;
      E := Conv(E, T);
    end
    else if E.Kind = ekConst then
    begin
      X := Double(E.Val.F);
      if K = 'abs' then
        Result := FloatConst(Abs(X), At)
      else
        Result := FloatConst(DoubleOp(opMul, X, X), At);
      Result.Typ := tDouble;
      Exit;
    end;
    if K = 'abs' then
      Exit(Intr(inAbs, E.Typ, E));
    Exit(Intr(inSqr, E.Typ, E));
  end;
  if (K = 'trunc') or (K = 'round') then
  begin
    E := NumOf(Arg, tExtended);
    if E.Typ.Kind = tyCurrency then
      if K = 'trunc' then
        Exit(MkBin(opDivI, CurRaw(E), OrdConst(10000, tInt64, At), At))
      else
        Exit(RtlCall('_CurRound', [E], tInt64, At));
    if not (E.Typ.Kind in [tyInt, tyFloat]) then
      Err(E.Tok, 'number expected but %s found', [E.Typ.Title]);
    if E.Typ.Kind = tyInt then
      E := Conv(E, tExtended)
    else
      E := Conv(E, E.Typ);
    if E.Kind = ekConst then
      if K = 'trunc' then Exit(OrdConst(Trunc(E.Val.F), tInt64, At))
      else Exit(OrdConst(Round(E.Val.F), tInt64, At));
    if K = 'trunc' then
      Exit(Intr(inTrunc, tInt64, E));
    Exit(Intr(inRound, tInt64, E));
  end;
  if (K = 'sqrt') or (K = 'int') or (K = 'frac') then
  begin
    E := FloatArg;
    // Delphi bunları sabitle bile derlerken değil çalışırken hesaplar
    T := tExtended;
    if K = 'sqrt' then Exit(Intr(inSqrt, T, E));
    if K = 'int' then Exit(Intr(inInt, T, E));
    Exit(Intr(inFrac, T, E));
  end;
  if K = 'odd' then
  begin
    E := NumOf(Arg, tInteger);
    if E.Typ.Kind <> tyInt then
      Err(At, 'Odd expects an integer');
    if E.Kind = ekConst then
      Exit(BoolConst(Odd(E.Val.I), At));
    Exit(Intr(inOdd, tBool, E));
  end;
  if K = 'ord' then
  begin
    E := Arg;
    if E.Kind = ekConst then
      Exit(IntConst(OrdinalOf(E), At));
    if not E.Typ.IsOrdinal then
      Err(At, 'Ord expects an ordinal value');
    if E.Typ.Kind = tyInt then
      Exit(E);
    Exit(Conv(E, tInteger));
  end;
  if K = 'chr' then
  begin
    E := Arg;
    if E.Typ.Kind <> tyInt then
      Err(At, 'Chr expects an integer');
    Exit(Conv(E, tChar));
  end;
  if (K = 'succ') or (K = 'pred') then
  begin
    E := Arg;
    if not E.Typ.IsOrdinal then
      Err(At, '%s expects an ordinal value', [S.Name]);
    if E.Typ.Is64 then T := E.Typ.Root else T := tInteger;
    if K = 'succ' then
      Result := MkBin(opAdd, Conv(E, T), IntConst(1, At), At)
    else
      Result := MkBin(opSub, Conv(E, T), IntConst(1, At), At);
    if (Result.Kind = ekConst) and ((Result.Val.I < E.Typ.Lo) or (Result.Val.I > E.Typ.Hi)) then
      Err(At, 'the result is outside type %s', [E.Typ.Title]);
    Exit(Conv(Result, E.Typ));
  end;
  if K = 'assigned' then
  begin
    E := Arg;
    if E.Typ.IsObj or E.Typ.IsProc or (E.Typ.Kind = tyDynArray) then
      E := Conv(E, tPtr);
    if E.Typ.Kind <> tyPointer then
      Err(At, 'Assigned expects a pointer');
    Exit(MkBin(opNE, E, NewExpr(ekConst, tNilType, At), At));
  end;
  Err(At, '"%s" cannot be used in an expression', [At.Text]);
  Result := nil;
end;

{ --- üye ifadeleri --- }

function TParser.RefTo(T: TType): TType;
begin
  if not FRefTypes.TryGetValue(T, Result) then
  begin
    Result := TType.Create(tyClassRef, '', 4);
    Result.Elem := T;
    FRefTypes.Add(T, Result);
  end;
end;

function TParser.ClassRefExpr(T: TType; const At: TToken): TExpr;
begin
  Result := NewExpr(ekClassRef, RefTo(T), At);
  Result.Sym := TSym.Create(skType, '', T);
end;

/// Interface'in GUID'i: Supports ve "as" bununla arar
function TParser.GuidExpr(T: TType; const At: TToken): TExpr;
var
  G: TGUID;
begin
  if T.Guid = '' then
    Err(At, '%s has no GUID: ["{...}"] is required', [T.Title]);
  if T.Sym = nil then
  begin
    T.Sym := TSym.Create(skVar, T.Title, SysType('tguid'));
    T.Sym.ReadOnly := True;
    G := StringToGUID(T.Guid);
    SetLength(T.Sym.InitData, 16);
    Move(G, T.Sym.InitData[0], 16);
  end;
  Result := NewExpr(ekVar, T.Sym.Typ, At);
  Result.Sym := T.Sym;
end;

/// Adı bulunan üyenin ait olduğu nesne: Self veya with nesnesi
function TParser.BaseOf(Sc: TScope; const At: TToken): TExpr;
begin
  Result := nil;
  if Sc = nil then
    Exit;
  if Sc.Base <> nil then
    Exit(Sc.Base);
  if Sc.SelfSym <> nil then
  begin
    Result := VarExpr(Sc.SelfSym, At);
    if Sc.SelfSym.Owner <> nil then
      Sc.SelfSym.Owner.UsesSelf := True;
  end;
end;

/// Kayıt veya yalın değerin adresi metoda verilecek
function TParser.Addressable(E: TExpr): TExpr;
begin
  if not E.Typ.IsScalar then
  begin
    if IsLValue(E) then
      TakeAddress(E);
    Exit(E);
  end;
  if E.Kind in [ekVar, ekField, ekIndex, ekDeref] then
  begin
    TakeAddress(E);
    Exit(E);
  end;
  Result := NewExpr(ekTemp, E.Typ, E.Tok);
  Result.A := E;
end;

function TParser.Candidates(S: TSym): TArray<TRoutine>;
var
  X: TType;
  P: TSym;
  R, D: TRoutine;
  More, Same: Boolean;
begin
  Result := S.Routines.ToArray;
  if S.Cls = nil then
    Exit;
  // overload metot, atadaki aynı adlıları gizlemez
  X := S.Cls.Parent;
  if (X = nil) and S.Cls.IsHelper then
    X := S.Cls.HelperFor;
  P := S;
  while X <> nil do
  begin
    More := False;
    for R in P.Routines do
      // override, atadaki overload'u sürdürür (Slot atanın tablosundadır)
      More := More or R.Overload or (R.Slot >= 0) and (X.Vmt <> nil) and (R.Slot < X.Vmt.Count);
    if not More then
      Break;
    if X.Members = nil then
      Break;
    if X.Members.TryGetValue(LowerCase(S.Name), P) then
    begin
      if P.Kind <> skRoutine then
        Break;
      for R in P.Routines do
      begin
        Same := False;
        for D in Result do
          Same := Same or SameParams(D, R);
        if not Same then
          Result := Result + [R];
      end;
    end
    else
      P := S;
    X := X.Parent;
  end;
end;

/// Aşırı yüklemelerden parametrelere en iyi uyan
/// TDateTime ile Double aynı hesaplanır ama farklı türdür: birebir olan önce gelir
function Near(E: TExpr; P: TSym): Integer;
begin
  if E.Decl = P.Typ then
    Result := 0
  else if P.Typ.Canon = nil then
    Result := 1
  else
    Result := 2;
end;

function TParser.Distinct(T: TType; const Name: string): TType;
begin
  Result := TType.Create(T.Kind, Name, T.Size, T.Signed, T.Lo, T.Hi);
  Result.Align := T.Align;
  Result.Root := T.Root;
  Result.Canon := T.C;
  Result.DateKind := T.DateKind;
  // lib\System.pas ikisini de TDateTime'dan türetir
  if (T.DateKind = 'date') and (FUnit <> nil) and SameText(FUnit.Name, 'System') then
    if Name = 'TDate' then Result.DateKind := 'day'
    else if Name = 'TTime' then Result.DateKind := 'time';
  Result.UnitFile := FUnit;
end;

/// Score'un Variant puanlarında tür grubu: sayılar, metinler, Boolean, enum, dizi
function VarGroup(Sc: Integer): Integer;
begin
  if Sc < 120 then Result := 0
  else if Sc < 130 then Result := 1
  else Result := Sc;
end;

function TParser.Choose(const List: TArray<TRoutine>; const Args: TArray<TExpr>; S: TSym;
  const At: TToken): TRoutine;
var
  R: TRoutine;
  I, Sc, Total, BestScore: Integer;
  Ambiguous: Boolean;
  Vis: TArray<TSym>;
begin
  Result := nil;
  BestScore := MaxInt;
  Ambiguous := False;
  if Length(List) = 1 then
  begin
    Result := List[0];
    Vis := Result.Visible;
    if Length(Args) > Length(Vis) then
      Err(At, '"%s" takes %d parameters, but %d given', [S.Name, Length(Vis), Length(Args)]);
    BestScore := 0;
    if S.Msg <> '' then
      for I := 0 to High(Args) do
        if not (Score(Args[I], Vis[I]) in [0..2]) then
          BestScore := 99;
  end
  else
  begin
    for R in List do
    begin
      Vis := R.Visible;
      if Length(Args) > Length(Vis) then
        Continue;
      Total := 0;
      for I := 0 to High(Vis) do
      begin
        if I > High(Args) then
        begin
          if Vis[I].Default = nil then
            Total := -1;
        end
        else
        begin
          Sc := Score(Args[I], Vis[I]);
          if Sc < 0 then
            Total := -1
          else
            Inc(Total, Sc * 64 + Near(Args[I], Vis[I]));
        end;
        if Total < 0 then
          Break;
      end;
      if Total < 0 then
        Continue;
      if Total < BestScore then
      begin
        Result := R;
        BestScore := Total;
        Ambiguous := False;
      end
      // Eşitlikte türemiş sınıftaki önce gelir
      else if (Total = BestScore) and (R.Cls = Result.Cls) then
        Ambiguous := True;
    end;
    if Result = nil then
      if S.Msg <> '' then
        Err(At, 'the matching declaration of "%s" is not available in WASM: %s', [S.Name, S.Msg])
      else
        Err(At, 'no declaration of "%s" matches the given parameters', [S.Name]);
    // Variant hem sayıya hem metne çevrilebiliyorsa Delphi de seçim yapmaz
    for I := 0 to High(Args) do
      if (Args[I].Typ.Vari <> 0) and (Result.Visible[I].Typ.C.Vari = 0) then
        for R in List do
        begin
          Vis := R.Visible;
          if (R = Result) or (Length(Vis) < Length(Args)) or (MinArgs(R) > Length(Args)) then
            Continue;
          Total := 0;
          for Sc := 0 to High(Args) do
            if Score(Args[Sc], Vis[Sc]) < 0 then
              Total := -1;
          if (Total = 0) and (VarGroup(Score(Args[I], Vis[I])) <> VarGroup(Score(Args[I], Result.Visible[I]))) and
             (Score(Args[I], Result.Visible[I]) >= 100) then
            Ambiguous := True;
        end;
    if Ambiguous then
      Err(At, 'ambiguous call to "%s": more than one declaration matches', [S.Name]);
  end;
  if (S.Msg <> '') and (Length(List) > 1) then
  begin
    // Kullanılamayan tanım daha iyi uyuyor olabilir mi
    BestScore := 0;
    Vis := Result.Visible;
    for I := 0 to High(Args) do
      if (Args[I].Kind <> ekConst) or (Args[I].Typ.Kind <> tyInt) or (Vis[I].Typ.Kind <> tyInt) then
        Inc(BestScore, Score(Args[I], Vis[I]));
  end;
  if (S.Msg <> '') and (BestScore > 2 * Length(Args)) then
    Err(At, 'the matching declaration of "%s" is not available in WASM: %s', [S.Name, S.Msg]);
end;

/// Değerleri parametre türlerine çevirir, eksikleri varsayılanla tamamlar
function TParser.FitArgs(R: TRoutine; Args: TArray<TExpr>; const Name: string; const At: TToken): TArray<TExpr>;
var
  I: Integer;
  P: TSym;
  Vis: TArray<TSym>;
  A: TExpr;
begin
  Vis := R.Visible;
  if Length(Args) > Length(Vis) then
    Err(At, '"%s" takes %d parameters, but %d given', [Name, Length(Vis), Length(Args)]);
  for I := 0 to High(Vis) do
  begin
    P := Vis[I];
    if I > High(Args) then
    begin
      if P.Default = nil then
        Err(At, '"%s" takes %d parameters, but %d given', [Name, Length(Vis), I]);
      Args := Args + [P.Default];
      Continue;
    end;
    A := Args[I];
    if P.Typ.Kind = tyUntyped then
    begin
      if P.Mode in [pmVar, pmOut] then
        CheckWritable(A)
      else if A.Typ.Kind = tyStr then
        A := Coerce(A, tString);
      if IsLValue(A) then
      begin
        TakeAddress(A);
        Args[I] := A;
      end
      else
        Args[I] := Addressable(A);
    end
    else if P.Typ.Kind = tyOpenArray then
      Args[I] := FitOpenArray(A, P)
    else if P.ConstRef then
    begin
      if not IsLValue(A) then
        Err(A.Tok, 'a variable is required here');
      if (A.Typ <> P.Typ.C) and not ((A.Typ.Kind = tyClass) and (P.Typ.Kind = tyClass) and A.Typ.Inherits(P.Typ)) then
        Err(A.Tok, '%s expected but %s given', [P.Typ.Title, A.Typ.Title]);
      TakeAddress(A);
    end
    else if P.Mode in [pmVar, pmOut] then
    begin
      CheckWritable(A);
      if (A.Typ <> P.Typ.C) and not ((A.Typ.Kind = tyPointer) and (P.Typ.Kind = tyPointer) and
         (A.Typ.Elem.C = P.Typ.Elem.C)) then
        Err(A.Tok, 'the var/out parameter must be exactly %s, but %s given', [P.Typ.Title, A.Typ.Title]);
      TakeAddress(A);
    end
    else
      Args[I] := Coerce(A, P.Typ);
  end;
  Result := Args;
end;

/// Args çevrilmiş olmalı. Base: nesne veya sınıf değeri; yoksa CT türü
function TParser.MkCall(R: TRoutine; Base: TExpr; CT: TType; const Args: TArray<TExpr>;
  const At: TToken; Inh: Boolean): TExpr;
var
  ByClass: Boolean;
  E: TExpr;
begin
  ByClass := (Base = nil) or (Base.Typ.Kind = tyClassRef);
  if (R.UnitFile = FSystem) and (R.Name = '_SetAnsi') then
  begin
    // Kod sayfaları SysUtils'te
    R := SysUtilsRoutine('_SetAnsi');
    if R = nil then
      Err(At, 'add System.SysUtils to uses to convert PAnsiChar to string');
  end;
  if R.IsExternal and FUnit.IsLib and (R.ExtModule <> 'wasmbuilder') then
    Err(At, '"%s" is an operating system function', [R.Name]);
  if (R.Kind = rkCtor) and ByClass then
  begin
    if (CT <> nil) and (CT.Kind = tyClass) or (Base <> nil) then
    begin
      Result := NewExpr(ekNew, CT, At);
      if Base = nil then
        Base := ClassRefExpr(CT, At)
      else
      begin
        Result.Typ := Base.Typ.Elem;
        Result.Virt := R.Slot >= 0;
      end;
      Result.A := Base;
    end
    else
      Result := NewExpr(ekRecNew, CT, At);
    Result.Routine := R;
    Result.Args := Args;
    Exit;
  end;
  if (R.Kind = rkDtor) and not Inh and (FUnit <> FSystem) then
  begin
    // Dışarıdan çağrılan yıkıcı nesnenin yerini de geri verir
    if R.Slot < 0 then
      NotYet(At, 'a non-virtual destructor', 4);
    if Base = nil then
      Err(At, '"%s" must be called on an object', [R.Name]);
    Exit(RtlCall('_DestroyObj', [Base], TType.Create(tyVoid, 'procedure', 0), At));
  end;
  if R.ResultType <> nil then
    Result := NewExpr(ekCall, R.ResultType, At)
  else if R.Kind = rkCtor then
    Result := NewExpr(ekCall, TType.Create(tyVoid, 'procedure', 0), At)
  else
    Result := NewExpr(ekCall, TType.Create(tyVoid, 'procedure', 0), At);
  Result.Routine := R;
  Result.Args := Args;
  if R.SelfSym = nil then
    Exit;
  if R.SelfSym.Typ.Kind = tyClassRef then
  begin
    if Base = nil then
      Base := ClassRefExpr(CT, At)
    else if not ByClass then
    begin
      E := NewExpr(ekVmtOf, RefTo(Base.Typ), At);
      E.A := Base;
      Base := E;
    end;
  end
  else
  begin
    if ByClass then
      Err(At, '"%s" must be called on an object', [R.Name]);
    if R.SelfSym.Mode = pmVar then
      Base := Addressable(Base);
  end;
  Result.A := Base;
  Result.Virt := (R.Slot >= 0) and not Inh;
  if Inh and R.Abstract_ then
    Err(At, '"%s" is abstract in the ancestor: it cannot be called with inherited', [R.Name]);
end;

function TParser.MethodCall(S: TSym; Base: TExpr; CT: TType; const At: TToken; Inh: Boolean): TExpr;
var
  List: TArray<TRoutine>;
  R: TRoutine;
  Args: TArray<TExpr>;
  Paren, Need: Boolean;
begin
  List := Candidates(S);
  Paren := IsSym('(');
  if not Paren then
  begin
    Need := True;
    for R in List do
      Need := Need and (MinArgs(R) > 0);
    if FNoCall or Need then
    begin
      Result := NewExpr(ekFuncName, tFuncName, At);
      Result.Sym := S;
      Result.A := Base;
      if (Base = nil) and (CT <> nil) and (CT.Kind = tyClass) then
        Result.A := ClassRefExpr(CT, At);
      Result.Virt := not Inh;
      Exit;
    end;
  end;
  Args := ParseArgs;
  R := Choose(List, Args, S, At);
  Result := MkCall(R, Base, CT, FitArgs(R, Args, S.Name, At), At, Inh);
  if not Paren and (Result.Kind = ekCall) then
  begin
    Result.NoArgs := True;
    Result.Sym := S;
    Result.B := Base;
  end;
end;

/// "(" üzerindeyken: kaç parametre yazılmış
function TParser.ArgsAhead: Integer;
var
  I, Depth: Integer;
  K: string;
begin
  Result := 0;
  Depth := 0;
  I := FPos;
  repeat
    if FToks.List[I].Kind = tkEOF then
      Exit;
    if FToks.List[I].Kind = tkSym then
    begin
      K := FToks.List[I].Key;
      if (K = '(') or (K = '[') then
        Inc(Depth)
      else if (K = ')') or (K = ']') then
        Dec(Depth)
      else if (K = ',') and (Depth = 1) then
        Inc(Result);
    end;
    Inc(I);
  until Depth = 0;
  if I > FPos + 2 then
    Inc(Result);
end;

/// Bulunan üyenin değeri. N: adın yazıldığı yer (okunmuş)
function TParser.Member(Base: TExpr; CT: TType; S: TSym; const N: TToken; Inh: Boolean): TExpr;
var
  Count: Integer;
  Types: TArray<TType>;
  Args: TArray<TExpr>;
  R: TRoutine;
begin
  Result := nil;
  case S.Kind of
    skUnsupported:
      if (S.UnitFile <> nil) and S.UnitFile.IsLib and not FUnit.IsLib then
        Err(N, '"%s" (%s) is not available in WASM: %s', [N.Text, S.UnitFile.Name, S.Msg])
      else
        Err(N, S.Msg);
    skField:
      begin
        if (Base = nil) or (Base.Typ.Kind = tyClassRef) then
          Err(N, 'field "%s" must be accessed through an object', [N.Text]);
        Result := NewExpr(ekField, S.Typ, N);
        Result.A := Base;
        Result.Sym := S;
      end;
    skConst:
      begin
        Result := NewExpr(ekConst, S.Typ, N);
        Result.Val := S.Val;
      end;
    skVar:
      Result := VarExpr(S, N);
    skType:
      Result := TypeExpr(S.Typ, N);
    skRoutine:
      begin
        // TValue.From(X): aynı adlı generic metot da olabilir
        if IsSym('(') and (CT <> nil) and (CT.Members <> nil) then
        begin
          Count := ArgsAhead;
          R := nil;
          for var M in Candidates(S) do
            if (Length(M.Visible) >= Count) and (MinArgs(M) <= Count) then
              R := M;
          if R = nil then
            for var K := 1 to 4 do
            begin
              var G := MemberSym(CT, N.Key + '`' + K.ToString);
              if G <> nil then
                Exit(Member(Base, CT, G, N, Inh));
            end;
        end;
        Result := MethodCall(S, Base, CT, N, Inh);
      end;
    skGeneric:
      begin
        if not S.Gens[0].IsMethod then
        begin
          Types := ParseTypeArgs;
          Exit(TypeExpr(Instantiate(S.Gens[0], Types, N), N));
        end;
        if IsSym('<') and GenericAhead(0, Count) then
          Types := ParseTypeArgs;
        Args := ParseArgs;
        if Types = nil then
          if not Infer(S.Gens[0], Args, Types) then
            Err(N, 'no type parameter found for "%s"; write %0:s<Type>(...)', [N.Text]);
        R := nil;
        for var G in S.Gens do
        begin
          var X := InstRoutine(G, Types, N);
          if (Length(X.Visible) >= Length(Args)) and (MinArgs(X) <= Length(Args)) then
          begin
            var Fits := True;
            for var I := 0 to High(Args) do
              Fits := Fits and ((Score(Args[I], X.Visible[I]) >= 0) or (S.Gens.Count = 1));
            if Fits then
              R := X;
          end;
        end;
        if R = nil then
          Err(N, 'no declaration of "%s" matches the given parameters', [N.Text]);
        Result := MkCall(R, Base, CT, FitArgs(R, Args, S.Name, N), N, Inh);
      end;
    skProperty:
      begin
        Result := NewExpr(ekProp, S.Typ, N);
        Result.Sym := S;
        Result.A := Base;
        if CT <> nil then
          Result.B := ClassRefExpr(CT, N);
        if S.Indexed then
        begin
          ExpectSym('[');
          repeat
            Result.Args := Result.Args + [ParseExpr];
          until not AcceptSym(',');
          ExpectSym(']');
        end;
        if not IsSym(':=') then
          Result := PropRead(Result);
      end;
  end;
end;

/// Base.N yazımı; N okunmuş
function TParser.DotMember(Base: TExpr; CT: TType; const N: TToken; Inh: Boolean): TExpr;
var
  S: TSym;
  T: TType;
  Count: Integer;
begin
  T := CT;
  if Base <> nil then
  begin
    T := Base.Decl;
    if T.Kind = tyClassRef then
      T := T.Elem;
  end;
  S := nil;
  if IsSym('<') and GenericAhead(0, Count) then
    S := MemberSym(T, N.Key + '`' + Count.ToString);
  if S = nil then
    S := MemberSym(T, N.Key);
  if S = nil then
    for Count := 1 to 4 do
      if (S = nil) and IsSym('(') then
        S := MemberSym(T, N.Key + '`' + Count.ToString);
  if S = nil then
    if T.Members = nil then
      Err(N, '%s has no member "%s" (is SysUtils in uses?)', [T.Title, N.Text])
    else
      Err(N, '%s has no member "%s"', [T.Title, N.Text]);
  Result := Member(Base, T, S, N, Inh);
end;

/// İfadede tür adı okundu: TFoo.Create, TFoo(x), TFoo, TRenk.Mavi
function TParser.TypeExpr(T: TType; const At: TToken): TExpr;
var
  N: TToken;
  F: TSym;
  E: TExpr;
begin
  if IsSym('.') then
  begin
    Next;
    N := Tok;
    if not (N.Kind in [tkIdent, tkKeyword]) then
      Err(N, 'identifier expected but "%s" found', [N.Text]);
    Next;
    if T.Kind = tyEnum then
      for F in T.Root.Fields do
        if SameText(F.Name, N.Text) then
          Exit(OrdConst(F.Val.I, T, N));
    if (T.Kind = tyDynArray) and (N.Key = 'create') then
    begin
      Result := NewExpr(ekArrayLit, tArrLit, N);
      for E in ParseArgs do
        Result.Args := Result.Args + [E, nil];
      Exit(CoerceLit(Result, T));
    end;
    if T.Kind in [tyInt, tyFloat] then
    begin
      Result := TypeValue(T, N);
      if Result <> nil then
        Exit;
    end;
    Exit(DotMember(nil, T, N, False));
  end;
  if AcceptSym('(') then
  begin
    E := ParseExpr;
    ExpectSym(')');
    Exit(Cast(E, T, At));
  end;
  case T.Kind of
    tyClass: Exit(ClassRefExpr(T, At));
    tyIntf: Exit(GuidExpr(T, At));
  end;
  Err(At, '"%s" is a type; a value is required here', [T.Title]);
  Result := nil;
end;

/// Özelliğin okunması: alan veya fonksiyon
function TParser.PropRead(E: TExpr): TExpr;
var
  S, F: TSym;
  Args: TArray<TExpr>;
  R: TRoutine;
  X: TExpr;
  CT: TType;
begin
  S := E.Sym;
  if S.Getter = nil then
    Err(E.Tok, '"%s" is write-only', [S.Name]);
  CT := nil;
  if E.B <> nil then
    CT := E.B.Sym.Typ;
  if S.Getter.Kind = skRoutine then
  begin
    Args := E.Args;
    if S.Indexed then
      Args := FitArgs(S.Routines[0], Args, S.Name, E.Tok);
    if S.PropIndex <> nil then
      Args := Args + [S.PropIndex];
    R := Choose(S.Getter.Routines.ToArray, Args, S.Getter, E.Tok);
    Result := MkCall(R, E.A, CT, FitArgs(R, Args, S.Name, E.Tok), E.Tok, False);
    if Result.Typ.Kind = tyVoid then
      Err(E.Tok, 'internal error: read method of "%s"', [S.Name]);
    Exit;
  end;
  Result := Member(E.A, CT, S.Getter, E.Tok, False);
  for F in S.GetPath do
  begin
    X := NewExpr(ekField, F.Typ, E.Tok);
    X.A := Result;
    X.Sym := F;
    Result := X;
  end;
end;

/// Özelliğe atama
function TParser.PropStore(E, V: TExpr; const At: TToken): TStmt;
var
  S, F: TSym;
  Args: TArray<TExpr>;
  R: TRoutine;
  X, D: TExpr;
  CT: TType;
begin
  S := E.Sym;
  if S = nil then
  begin
    // V[I] := X
    if IsLValue(E.A) then
      CheckWritable(E.A)
    else
      E.A := Addressable(E.A);
    Result := NewStmt(stCall, At);
    Result.A := VarCall('_VarPut', [E.A, V, E.Args[0]], nil, At);
    Exit;
  end;
  if S.Setter = nil then
    Err(E.Tok, '"%s" is read-only', [S.Name]);
  CT := nil;
  if E.B <> nil then
    CT := E.B.Sym.Typ;
  V := Coerce(V, S.Typ);
  if S.Setter.Kind = skRoutine then
  begin
    Args := E.Args;
    if S.Indexed then
      Args := FitArgs(S.Routines[0], Args, S.Name, E.Tok);
    if S.PropIndex <> nil then
      Args := Args + [S.PropIndex];
    Args := Args + [V];
    R := Choose(S.Setter.Routines.ToArray, Args, S.Setter, E.Tok);
    Result := NewStmt(stCall, At);
    Result.A := MkCall(R, E.A, CT, FitArgs(R, Args, S.Name, E.Tok), E.Tok, False);
    Exit;
  end;
  D := Member(E.A, CT, S.Setter, E.Tok, False);
  for F in S.SetPath do
  begin
    X := NewExpr(ekField, F.Typ, E.Tok);
    X.A := D;
    X.Sym := F;
    D := X;
  end;
  Result := NewStmt(stAssign, At);
  Result.A := D;
  Result.B := V;
end;

/// Fonksiyon değişkeninin çağrılması
function TParser.CallPtr(E: TExpr; const At: TToken): TExpr;
var
  P: TRoutine;
begin
  P := E.Typ.Proto;
  if P.ResultType = nil then
    Result := NewExpr(ekCallPtr, TType.Create(tyVoid, 'procedure', 0), At)
  else
    Result := NewExpr(ekCallPtr, P.ResultType, At);
  Result.A := E;
  Result.Routine := P;
  Result.Args := FitArgs(P, ParseArgs, E.Typ.Title, At);
end;

/// Fonksiyon değişkeni bir değer beklenen yerde parantezsiz yazılmışsa çağrılır
function TParser.AutoCall(E: TExpr): TExpr;
var
  Save: Integer;
begin
  Result := E;
  if (E.Typ.Kind = tyFunc) and E.NoArgs and (E.Sym.Routines.Count = 1) then
    Exit(Coerce(E, tPtr)); // @Fonksiyon
  if E.Typ.Kind = tyFunc then
    Err(E.Tok, 'not enough parameters for "%s"', [E.Sym.Name]);
  if not E.Typ.IsProc or (E.Typ.Proto = nil) or (MinArgs(E.Typ.Proto) > 0) or
     (E.Typ.Proto.ResultType = nil) then
    Exit;
  Save := FPos;
  FPos := FToks.Count - 1; // parametre okunmasın
  try
    Result := CallPtr(E, E.Tok);
  finally
    FPos := Save;
  end;
end;

/// Fonksiyon adını veya anonim fonksiyonu T türünde değere çevirir; olmazsa nil
function TParser.FuncValue(E: TExpr; T: TType): TExpr;
var
  R, Hit: TRoutine;
  Base, X: TExpr;
begin
  Result := nil;
  if E.Kind = ekRefOf then
  begin
    if not SameProto(E.Routine, T.Proto) then
      Err(E.Tok, 'the parameters of the anonymous function do not match type %s', [T.Title]);
    if T.Kind <> tyRef then
      Err(E.Tok, 'an anonymous function can only be assigned to a "reference to" type');
    E.Typ := T;
    Exit(E);
  end;
  if E.Kind = ekFuncName then Base := E.A else Base := E.B;
  Hit := nil;
  for R in Candidates(E.Sym) do
    if (Hit = nil) and SameProto(R, T.Proto) then
      Hit := R;
  // Delphi'de @ ile alınan adresin imzasına bakılmaz; kütüphane hata fonksiyonlarını
  // böyle bağlar (System.Variants: ClearAnyProc := @VarInvalidOp)
  if (Hit = nil) and FUnit.IsLib and (T.Kind = tyProc) and E.NoArgs and (E.Sym.Routines.Count = 1) then
    Hit := E.Sym.Routines[0];
  if Hit = nil then
    Err(E.Tok, 'the parameters or result of function "%s" do not match type %s', [E.Sym.Name, T.Title]);
  if Hit.Level > 0 then
    Err(E.Tok, 'a nested function ("%s") cannot be assigned to a variable', [Hit.Name]);
  if Hit.IsExternal then
    NotYet(E.Tok, 'the address of an external function', 4);
  if Hit.SelfSym <> nil then
  begin
    if Base = nil then
      Err(E.Tok, '"%s" must be written through an object', [Hit.Name]);
    if not Hit.SelfSym.Typ.IsObj then
      NotYet(E.Tok, 'assigning a record method to a variable', 4);
    if (Hit.SelfSym.Typ.Kind = tyClassRef) and (Base.Typ.Kind <> tyClassRef) then
    begin
      X := NewExpr(ekVmtOf, RefTo(Base.Typ), E.Tok);
      X.A := Base;
      Base := X;
    end
    else if (Hit.SelfSym.Typ.Kind <> tyClassRef) and (Base.Typ.Kind = tyClassRef) then
      Err(E.Tok, '"%s" must be written through an object', [Hit.Name]);
  end;
  case T.Kind of
    tyProc:
      begin
        if Hit.SelfSym <> nil then
          Err(E.Tok, '"%s" is a method: the type must be "of object"', [Hit.Name]);
        Result := NewExpr(ekFuncRef, T, E.Tok);
      end;
    tyMethod:
      begin
        if Hit.SelfSym = nil then
          Err(E.Tok, '"%s" is not a method: %s expects "of object"', [Hit.Name, T.Title]);
        Result := NewExpr(ekMethodRef, T, E.Tok);
        Result.A := Base;
      end;
  else
    Result := NewExpr(ekRefOf, T, E.Tok);
    if Hit.SelfSym <> nil then
      Result.A := Base;
  end;
  Result.Routine := Hit;
  Result.Virt := (Hit.Slot >= 0) and ((E.Kind <> ekFuncName) or E.Virt);
end;

/// function(...): T begin ... end  yazımı
function TParser.ParseAnon: TExpr;
var
  R: TRoutine;
  IsFunc: Boolean;
  T: TToken;
  Save: Boolean;
begin
  T := Tok;
  if FCur = nil then
    Err(T, 'an anonymous function cannot be written here');
  IsFunc := IsKw('function');
  Next;
  R := TRoutine.Create(FCur.Name + '$' + T.Line.ToString, FUnit);
  R.Tok := T;
  ParseParams(R, IsFunc);
  R.Parent := FCur;
  R.Level := FCur.Level + 1;
  R.Anon := True;
  if (FCur.Level > 0) and not FCur.Anon then
    NotYet(T, 'an anonymous function inside a nested function', 4);
  FCur.HeapFrame := True;
  FCur.HasNested := True;
  R.Src := FToks;
  R.BodyPos := FPos;
  R.Parsed := True;
  Save := FNoCall;
  FNoCall := False;
  BodyAt(R);
  FNoCall := Save;
  Result := NewExpr(ekRefOf, tFuncName, T);
  Result.Routine := R;
end;

/// "inherited" sözcüğü üzerinde. Atada karşılığı yoksa nil (deyim boştur)
function TParser.ParseInherited: TExpr;
var
  T, N: TToken;
  R, D, Hit: TRoutine;
  C: TType;
  S, P: TSym;
  Base: TExpr;
  Args: TArray<TExpr>;
  Count: Integer;
begin
  T := Tok;
  Next;
  R := FCur;
  while (R <> nil) and (R.Cls = nil) do
    R := R.Parent;
  if R = nil then
    Err(T, 'inherited can only be used inside a method');
  C := R.Cls.Parent;
  if (C = nil) and R.Cls.IsHelper then
    C := R.Cls.HelperFor;
  if C = nil then
    Err(T, '%s has no ancestor', [R.Cls.Title]);
  Base := nil;
  if R.SelfSym <> nil then
    Base := VarExpr(R.SelfSym, T);
  if Tok.Kind = tkIdent then
  begin
    N := ExpectIdent;
    S := nil;
    if IsSym('<') and GenericAhead(0, Count) then
      S := FindMember(C, N.Key + '`' + Count.ToString);
    if S = nil then
      S := FindMember(C, N.Key);
    if S = nil then
      Err(N, '%s has no member "%s"', [C.Title, N.Text]);
    Exit(Member(Base, C, S, N, True));
  end;
  S := FindMember(C, LowerCase(R.Name));
  if (S = nil) or (S.Kind <> skRoutine) then
    Exit(nil);
  Hit := nil;
  for D in Candidates(S) do
    if (Hit = nil) and SameParams(D, R) then
      Hit := D;
  if (Hit = nil) or Hit.Abstract_ then
    if (Hit = nil) and (S.Routines.Count = 1) and (S.Routines[0].Visible = nil) then
      Hit := S.Routines[0]
    else
      Exit(nil);
  Args := [];
  if Hit.Visible <> nil then
    for P in R.Visible do
      Args := Args + [VarExpr(P, T)];
  Result := MkCall(Hit, Base, C, Args, T, True);
end;

/// x is TFoo, x as TFoo, x as IFoo; "is"/"as" üzerinde
function TParser.MkIsAs(E: TExpr; const At: TToken): TExpr;
var
  IsAs: Boolean;
  Start: Integer;
  S: TSym;
  T: TType;
  C: TExpr;
begin
  IsAs := IsKw('as');
  Next;
  E := AutoCall(E);
  T := nil;
  Start := FPos;
  if Tok.Kind = tkIdent then
  begin
    S := ParseSymRef;
    if (S.Kind = skType) and not IsSym('(') and (S.Typ.Kind in [tyClass, tyIntf]) then
    begin
      T := S.Typ;
      while IsSym('.') and (T.Members <> nil) and T.Members.TryGetValue(PeekKey, S) and (S.Kind = skType) do
      begin
        Next;
        Next;
        T := S.Typ;
      end;
    end
    else
      FPos := Start;
  end;
  if T = nil then
  begin
    C := ParseSimple;
    if C.Typ.Kind <> tyClassRef then
      Err(At, '"%s" expects a class on its right', [At.Text]);
    T := C.Typ.Elem;
  end
  else if T.Kind = tyIntf then
    C := GuidExpr(T, At)
  else
    C := ClassRefExpr(T, At);
  if not (E.Typ.Kind in [tyClass, tyIntf]) then
    Err(At, '"%s" expects an object or interface on its left, but %s found', [At.Text, E.Typ.Title]);
  if not IsAs then
  begin
    if T.Kind = tyIntf then
      NotYet(At, '"is" with an interface (use Supports)', 4);
    Exit(RtlCall(IfThen(E.Typ.Kind = tyClass, '_IsClass', '_IntfIsClass'), [E, C], tBool, At));
  end;
  if T.Kind = tyIntf then
    Exit(RtlCall(IfThen(E.Typ.Kind = tyClass, '_ObjAsIntf', '_IntfAsIntf'), [E, C], T, At));
  if (E.Typ.Kind = tyClass) and not E.Typ.Inherits(T) and not T.Inherits(E.Typ) then
    Err(At, '%s and %s are not related', [E.Typ.Title, T.Title]);
  Result := RtlCall(IfThen(E.Typ.Kind = tyClass, '_AsClass', '_IntfAsClass'), [E, C], T, At);
end;

/// Sınıf, interface ve fonksiyon türleri arasındaki örtük dönüşüm; yoksa nil
function TParser.ObjConv(E: TExpr; T: TType): TExpr;
var
  S: TType;
  N: Integer;
  Ok: Boolean;
begin
  Result := nil;
  S := E.Typ;
  if S.Kind = tyNil then
  begin
    if T.Kind = tyMethod then
      Exit(NewExpr(ekZero, T, E.Tok));
    if T.IsObj or T.IsProc then
      Exit(Conv(E, T));
    Exit;
  end;
  Ok := False;
  case T.Kind of
    tyClass:
      Ok := (S.Kind = tyClass) and S.Inherits(T) or (S.Kind = tyPointer) and (S.Elem = nil);
    tyClassRef:
      Ok := (S.Kind = tyClassRef) and S.Elem.Inherits(T.Elem) or (S.Kind = tyPointer) and (S.Elem = nil);
    tyIntf:
      if S.Kind = tyIntf then
        Ok := S.Inherits(T)
      else if S.Kind = tyClass then
      begin
        N := ImplOf(S, T);
        if N >= 0 then
        begin
          Result := NewExpr(ekIntfOf, T, E.Tok);
          Result.A := E;
          Result.Val.I := N;
          Exit;
        end;
      end;
    tyPointer:
      Ok := (T.Elem = nil) and (S.IsObj and (S.Kind <> tyIntf) or (S.Kind = tyProc));
    tyProc:
      Ok := (S.Kind = tyProc) and SameProto(S.Proto, T.Proto) or (S.Kind = tyPointer) and (S.Elem = nil);
    tyMethod, tyRef:
      Ok := (S.Kind = T.Kind) and SameProto(S.Proto, T.Proto);
  end;
  if (T.Kind = tyRef) and (S.Kind = tyMethod) and SameProto(S.Proto, T.Proto) then
  begin
    Result := NewExpr(ekRefOf, T, E.Tok);
    Result.B := E;
    Exit;
  end;
  if (T.Kind = tyRef) and (S.Kind = tyProc) and SameProto(S.Proto, T.Proto) then
    NotYet(E.Tok, 'assigning a function variable to a "reference to" type', 4);
  if Ok then
    Result := Conv(E, T);
end;

/// Kaydın "class operator" tanımı; uyan yoksa nil
function TParser.Operator_(const Name: string; const Args: TArray<TExpr>; Res: TType;
  const At: TToken): TExpr;
var
  Best: TRoutine;
  BestScore: Integer;

  procedure Search(T: TType);
  var
    S: TSym;
    R: TRoutine;
    I, Sc, Total: Integer;
    Vis: TArray<TSym>;
  begin
    if (T = nil) or (T.Members = nil) or not (T.Kind in [tyRecord, tyClass]) then
      Exit;
    S := MemberSym(T, 'operator$' + Name);
    if (S = nil) or (S.Kind <> skRoutine) then
      Exit;
    for R in S.Routines do
    begin
      Vis := R.Visible;
      if (Length(Vis) <> Length(Args)) or (Res <> nil) and (R.ResultType.C <> Res.C) then
        Continue;
      Total := 0;
      for I := 0 to High(Vis) do
      begin
        // Dönüşüm işleci içinde başka dönüşüm işleci denenmez
        if (Res <> nil) and (Vis[I].Typ.Kind = tyRecord) and (Args[I].Typ <> Vis[I].Typ.C) then Sc := -1
        else Sc := Score(Args[I], Vis[I]);
        if Sc < 0 then
          Total := -1
        else if Total >= 0 then
          Inc(Total, Sc * 64 + Near(Args[I], Vis[I]));
      end;
      if (Total >= 0) and (Total < BestScore) then
      begin
        Best := R;
        BestScore := Total;
      end;
    end;
  end;

var
  E: TExpr;
begin
  Best := nil;
  BestScore := MaxInt;
  for E in Args do
    Search(E.Typ);
  Search(Res);
  if Best = nil then
    Exit(nil);
  Result := MkCall(Best, nil, Best.Cls, FitArgs(Best, Args, Name, At), At, False);
end;

{ --- try, raise --- }

function TParser.ParseTry: TStmt;
var
  H: THandler;
  N: TToken;
  Save: TScope;
begin
  Result := NewStmt(stTryFinally, Tok);
  Next;
  Result.Body := [ParseBlock(['finally', 'except'])];
  if AcceptKw('finally') then
  begin
    Result.Body := Result.Body + [ParseBlock(['end'])];
    Next;
    Exit;
  end;
  Result.Kind := stTryExcept;
  Next;
  Inc(FExcept);
  Result.Body := Result.Body + [nil];
  while AcceptSym(';') do;
  if (Tok.Kind = tkIdent) and (Tok.Key = 'on') or IsKw('else') then
  begin
    while (Tok.Kind = tkIdent) and (Tok.Key = 'on') do
    begin
      Next;
      H.Sym := nil;
      Save := FScope;
      FScope := TScope.Create(Save);
      N := Tok;
      if PeekKey = ':' then
      begin
        Next;
        Next;
        H.Typ := ParseType('');
        H.Sym := TSym.Create(skVar, N.Text, H.Typ);
        H.Sym.Owner := FCur;
        FCur.Locals.Add(H.Sym);
        Declare(H.Sym, N);
      end
      else
        H.Typ := ParseType('');
      if H.Typ.Kind <> tyClass then
        Err(N, 'on expects a class, but %s found', [H.Typ.Title]);
      ExpectKw('do');
      H.Body := ParseStmt;
      FScope := Save;
      Result.Handlers := Result.Handlers + [H];
      while AcceptSym(';') do;
    end;
    if AcceptKw('else') then
      Result.Body[1] := ParseBlock(['end']);
    if not IsKw('end') then
      Err(Tok, '"on" or "end" expected but "%s" found', [Tok.Text]);
  end
  else
    Result.Body[1] := ParseBlock(['end']);
  Dec(FExcept);
  ExpectKw('end');
end;

function TParser.ParseRaise: TStmt;
var
  T: TToken;
begin
  T := Tok;
  Next;
  if FUnit = FSystem then
  begin
    // Temel birimde exception sınıfı yoktur: yalnızca bellek bitince olur
    while not IsSym(';') and not IsKw('end') and not IsKw('else') do
      Next;
    Exit(NewStmt(stTrap, T));
  end;
  Result := NewStmt(stRaise, T);
  if IsSym(';') or IsKw('end') or IsKw('else') or IsKw('until') then
  begin
    if FExcept = 0 then
      Err(T, 'raise without an object can only be used in an except block');
    Exit;
  end;
  Result.A := AutoCall(ParseExpr);
  if Result.A.Typ.Kind <> tyClass then
    Err(T, 'raise expects an object, but %s found', [Result.A.Typ.Title]);
  if IsWord('at') then
  begin
    Next;
    ParseExpr;
  end;
end;

/// Küme üzerinde for ... in: elemanlar küçükten büyüğe
function TParser.ForSet(const At: TToken; Src, V: TExpr; ElemVar: TToken; ElemType: TType): TStmt;
var
  S, I: TSym;
  A, L, C: TStmt;
  T: TType;
begin
  T := Src.Typ.Elem;
  Result := NewStmt(stBlock, At);
  S := HiddenVar('in$', Src.Typ);
  A := NewStmt(stAssign, At);
  A.A := VarExpr(S, At);
  A.B := Src;
  Result.Body := [A];
  if V = nil then
  begin
    if ElemType = nil then
      ElemType := T;
    I := TSym.Create(skVar, ElemVar.Text, ElemType);
    I.Owner := FCur;
    FCur.Locals.Add(I);
    Declare(I, ElemVar);
    V := VarExpr(I, ElemVar);
  end;
  I := HiddenVar('i$', tInteger);
  L := NewStmt(stFor, At);
  L.A := VarExpr(I, At);
  L.B := IntConst(Src.Typ.Base, At);
  L.C := IntConst(Src.Typ.Base + Src.Typ.Size * 8 - 1, At);
  C := NewStmt(stIf, At);
  C.A := NewExpr(ekIn, tBool, At);
  C.A.A := VarExpr(I, At);
  C.A.B := VarExpr(S, At);
  A := NewStmt(stAssign, At);
  A.A := V;
  A.B := Conv(VarExpr(I, At), V.Typ);
  ExpectKw('do');
  Inc(FLoops);
  C.Body := [NewStmt(stBlock, At), nil];
  C.Body[0].Body := [A, ParseStmt];
  Dec(FLoops);
  L.Body := [C];
  Result.Body := Result.Body + [L];
end;

/// GetEnumerator veren nesne veya kayıt üzerinde for ... in
function TParser.ForEnum(const At: TToken; Src, V: TExpr; ElemVar: TToken; ElemType: TType): TStmt;
var
  S, En: TSym;
  E, Cur, Cond: TExpr;
  A, L, B, T, F: TStmt;
  N: TToken;

  function Call(Base: TExpr; const Name: string): TExpr;
  var
    X: TSym;
  begin
    X := MemberSym(Base.Typ, LowerCase(Name));
    if X = nil then
      Err(At, 'for ... in cannot be used on %s: "%s" is missing', [Base.Typ.Title, Name]);
    N := At;
    N.Text := Name;
    if X.Kind = skProperty then
    begin
      Result := NewExpr(ekProp, X.Typ, At);
      Result.Sym := X;
      Result.A := Base;
      Result := PropRead(Result);
    end
    else
      Result := MkCall(X.Routines[0], Base, Base.Typ, [], At, False);
  end;

begin
  Result := NewStmt(stBlock, At);
  if (Src.Typ.Kind <> tyClass) and not Src.Typ.IsHandle and not IsLValue(Src) then
  begin
    S := HiddenVar('in$', Src.Typ);
    A := NewStmt(stAssign, At);
    A.A := VarExpr(S, At);
    A.B := Src;
    Result.Body := [A];
    Src := VarExpr(S, At);
  end;
  E := Call(Src, 'GetEnumerator');
  En := HiddenVar('enum$', E.Typ);
  A := NewStmt(stAssign, At);
  A.A := VarExpr(En, At);
  A.B := E;
  Result.Body := Result.Body + [A];
  Cur := Call(VarExpr(En, At), 'Current');
  if V = nil then
  begin
    if ElemType = nil then
      ElemType := Cur.Typ;
    S := TSym.Create(skVar, ElemVar.Text, ElemType);
    S.Owner := FCur;
    FCur.Locals.Add(S);
    Declare(S, ElemVar);
    V := VarExpr(S, ElemVar);
  end;
  Cond := Call(VarExpr(En, At), 'MoveNext');
  L := NewStmt(stWhile, At);
  L.A := Cond;
  A := NewStmt(stAssign, At);
  A.A := V;
  A.B := Coerce(Cur, V.Typ);
  ExpectKw('do');
  Inc(FLoops);
  B := NewStmt(stBlock, At);
  B.Body := [A, ParseStmt];
  Dec(FLoops);
  L.Body := [B];
  if E.Typ.Kind <> tyClass then
  begin
    Result.Body := Result.Body + [L];
    Exit;
  end;
  T := NewStmt(stTryFinally, At);
  F := NewStmt(stCall, At);
  F.A := MkCall(FindMember(E.Typ, 'free').Routines[0], VarExpr(En, At), nil, [], At, False);
  T.Body := [L, F];
  Result.Body := Result.Body + [T];
end;

{ --- deyimler --- }

function TParser.NewStmt(K: TStmtKind; const At: TToken): TStmt;
begin
  Result := TStmt.Create;
  Result.Kind := K;
  Result.Tok := At;
end;

/// Kendi bloğunun adları dışarı taşmaz. Bitiren sözcüğün üzerinde durur.
/// "Etiket:" yazılmışsa okur, değilse nil
function TParser.LabelHere: TStmt;
var
  L: TLabel;
begin
  Result := nil;
  if (FCur = nil) or (FCur.Labels = nil) or not (Tok.Kind in [tkIdent, tkInt]) or (PeekKey <> ':') or
     not FCur.Labels.TryGetValue(Tok.Key, L) then
    Exit;
  if L.Placed then
    Err(Tok, 'label "%s" is placed twice', [Tok.Text]);
  L.Placed := True;
  Result := NewStmt(stLabel, Tok);
  Result.Lab := L;
  Next;
  Next;
end;

function TParser.ParseBlock(const Ends: array of string): TStmt;
var
  Save: TScope;
  S: TStmt;
begin
  Result := NewStmt(stBlock, Tok);
  Save := FScope;
  FScope := TScope.Create(Save);
  try
    while True do
    begin
      while (tfNoOS in Tok.Flags) or AcceptSym(';') do
        if tfNoOS in Tok.Flags then
          Err(Tok, 'there is only Windows/Linux code here; it has no WASM version.' + TIP);
      if (Tok.Kind = tkKeyword) and MatchStr(Tok.Key, Ends) then
        Break;
      if Tok.Kind = tkEOF then
        Err(Tok, '"%s" not found', [Ends[0]]);
      S := LabelHere;
      if S <> nil then
      begin
        Result.Body := Result.Body + [S];
        Continue;
      end;
      S := ParseStmt;
      if S <> nil then
        Result.Body := Result.Body + [S];
      if not IsSym(';') and not ((Tok.Kind = tkKeyword) and MatchStr(Tok.Key, Ends)) then
        Err(Tok, '";" expected but "%s" found', [Tok.Text]);
    end;
    Result.EndLine := Tok.Line;
    Result.EndCol := Tok.Col;
  finally
    FScope := Save;
  end;
end;

/// "FonksiyonAdı := değer" yazımı için sonuç değişkeni
function TParser.ResultTarget: TSym;
var
  R: TRoutine;
begin
  Result := nil;
  if (Tok.Kind <> tkIdent) or (PeekKey <> ':=') then
    Exit;
  R := FCur;
  while R <> nil do
  begin
    if SameText(R.Name, Tok.Key) and (R.ResultSym <> nil) then
      Exit(R.ResultSym);
    R := R.Parent;
  end;
end;

function TParser.ParseInlineVar: TStmt;
var
  IsConst: Boolean;
  Names: TArray<TToken>;
  N, T: TToken;
  Typ: TType;
  E: TExpr;
  S: TSym;
  A: TStmt;
begin
  T := Tok;
  IsConst := IsKw('const');
  Next;
  Names := [];
  repeat
    Names := Names + [ExpectIdent];
  until not AcceptSym(',');
  Typ := nil;
  E := nil;
  if AcceptSym(':') then
    Typ := ParseType('');
  if AcceptSym(':=') or (IsConst and AcceptSym('=')) then
  begin
    E := ParseExpr;
    if Typ = nil then
    begin
      Typ := E.Decl;
      if (Typ.Kind = tyFloat) and (E.Kind = ekConst) then
        Typ := tExtended;
      if Typ.Kind = tyNil then
        Typ := tPtr;
      if Typ = tSoft then
        Typ := tInteger;
      if Typ.Kind = tyStr then
        Typ := tString;
      if Typ.Kind = tyArrLit then
        Err(E.Tok, 'write the type of the array: var %s: TArray<...> := [...]', [Names[0].Text]);
    end;
  end;
  if Typ = nil then
    Err(T, 'the variable needs a type or an initial value');
  Result := NewStmt(stBlock, T);
  for N in Names do
  begin
    S := TSym.Create(skVar, N.Text, Typ);
    S.Owner := FCur;
    S.ReadOnly := IsConst;
    FCur.Locals.Add(S);
    Declare(S, N);
    if E <> nil then
    begin
      A := NewStmt(stAssign, T);
      A.A := VarExpr(S, N);
      A.B := Coerce(E, Typ);
      Result.Body := Result.Body + [A];
    end
    else if Typ.IsManaged then
    begin
      // Döngüdeyse her turda boş başlar
      A := NewStmt(stAssign, T);
      A.A := VarExpr(S, N);
      A.B := NewExpr(ekZero, Typ, T);
      Result.Body := Result.Body + [A];
    end;
  end;
end;

/// Derleyicinin kendisi için yerel değişken
function TParser.HiddenVar(const Name: string; T: TType): TSym;
begin
  Result := TSym.Create(skVar, Name, T);
  Result.Owner := FCur;
  FCur.Locals.Add(Result);
end;

function TParser.ParseWith: TStmt;
var
  T: TToken;
  E, P: TExpr;
  V: TSym;
  A: TStmt;
  Save: TScope;
  PT: TType;
begin
  T := Tok;
  Next;
  Result := NewStmt(stBlock, T);
  Save := FScope;
  try
    repeat
      E := AutoCall(ParseExpr);
      if not (E.Typ.Kind in [tyRecord, tyClass, tyIntf]) then
        Err(E.Tok, 'with expects a record or object, but %s found', [E.Typ.Title]);
      FScope := TScope.Create(FScope);
      FScope.OfType := E.Typ;
      if (E.Typ.Kind <> tyRecord) or not IsLValue(E) then
      begin
        V := HiddenVar('with$', E.Typ);
        A := NewStmt(stAssign, T);
        A.A := VarExpr(V, T);
        A.B := E;
        Result.Body := Result.Body + [A];
        FScope.Base := VarExpr(V, T);
        Continue;
      end;
      // Kaydın adresi bir kez hesaplanır
      TakeAddress(E);
      PT := PointerTo(E.Typ);
      V := HiddenVar('with$', PT);
      A := NewStmt(stAssign, T);
      A.A := VarExpr(V, T);
      A.B := NewExpr(ekAddr, PT, T);
      A.B.A := E;
      Result.Body := Result.Body + [A];
      P := NewExpr(ekDeref, E.Typ, T);
      P.A := VarExpr(V, T);
      FScope.Base := P;
    until not AcceptSym(',');
    ExpectKw('do');
    Result.Body := Result.Body + [ParseStmt];
  finally
    FScope := Save;
  end;
end;

/// for x in dizi/metin do. Dizi bir kez alınır, döngü sayaçla yürür.
function TParser.ParseForIn(const At: TToken; V: TExpr; ElemVar: TToken; ElemType: TType): TStmt;
var
  Src, Item: TExpr;
  S, I: TSym;
  T: TType;
  A, L, B: TStmt;
  Lo, Hi: TExpr;
  N: Integer;
  Ranged, Letters: Boolean;
begin
  ExpectKw('in');
  Src := AutoCall(ParseExpr);
  if Src.Typ.Kind = tyStr then
    Src := Coerce(Src, tString);
  if Src.Typ.Kind = tyArrLit then
  begin
    // [5..8, 1] kümedir, sıralı dolaşılır; [3, 1, 2] dizidir, yazıldığı sırayla
    Ranged := Src.Args = nil;
    Letters := True;
    T := nil;
    for N := 0 to High(Src.Args) do
      if Odd(N) then
        Ranged := Ranged or (Src.Args[N] <> nil)
      else
      begin
        Letters := Letters and ((Src.Args[N].Typ.Kind = tyChar) or
          (Src.Args[N].Typ.Kind = tyStr) and (Length(Src.Args[N].Val.S) = 1));
        if (T = nil) or (T.Kind = tyInt) and ((Src.Args[N].Typ.Size > T.Size) or (Src.Args[N].Typ.Kind <> tyInt)) then
          T := Src.Args[N].Typ;
      end;
    if Ranged then
      Src := NaturalSet(Src)
    else
    begin
      if V <> nil then T := V.Typ
      else if ElemType <> nil then T := ElemType
      else if Letters then T := tChar
      else if T.Kind in [tyStr, tyChar] then T := tString
      else if (T.Kind = tyInt) and (T.Size < 8) then T := tInteger
      else if T.Kind = tyFloat then T := tDouble;
      Src := CoerceLit(Src, DynOf(T));
    end;
  end;
  if Src.Typ.Kind in [tyClass, tyIntf, tyRecord] then
    Exit(ForEnum(At, Src, V, ElemVar, ElemType));
  if Src.Typ.Kind = tySet then
    Exit(ForSet(At, Src, V, ElemVar, ElemType));
  if Src.Typ.Short then
    Src := ToAnsiStr(Src, tAnsi);
  if not (Src.Typ.Kind in [tyString, tyAnsi, tyDynArray, tyOpenArray, tyArray]) then
    Err(At, 'for ... in cannot be used on %s', [Src.Typ.Title]);
  Result := NewStmt(stBlock, At);
  if Src.Typ.IsHandle then
  begin
    S := HiddenVar('in$', Src.Typ);
    A := NewStmt(stAssign, At);
    A.A := VarExpr(S, At);
    A.B := Src;
    Result.Body := [A];
    Src := VarExpr(S, At);
  end
  else if not IsLValue(Src) then
    Err(At, 'for ... in expects an array variable here');
  if Src.Typ.Kind = tyString then T := tChar else T := Src.Typ.Elem;
  if V = nil then
  begin
    if ElemType = nil then
      ElemType := T;
    S := TSym.Create(skVar, ElemVar.Text, ElemType);
    S.Owner := FCur;
    FCur.Locals.Add(S);
    Declare(S, ElemVar);
    V := VarExpr(S, ElemVar);
  end;
  if Src.Typ.Kind = tyArray then
  begin
    I := HiddenVar('i$', Src.Typ.Index);
    Lo := OrdConst(Src.Typ.Index.Lo, Src.Typ.Index, At);
    Hi := OrdConst(Src.Typ.Index.Hi, Src.Typ.Index, At);
  end
  else
  begin
    I := HiddenVar('i$', tInteger);
    Lo := IntConst(Ord(Src.Typ.IsStr), At);
    if Src.Typ.Kind = tyOpenArray then
      Hi := Src.B
    else
    begin
      Hi := LengthExpr(Src, At);
      if Src.Typ.Kind = tyDynArray then
        Hi := MkBin(opSub, Hi, IntConst(1, At), At);
    end;
  end;
  L := NewStmt(stFor, At);
  L.A := VarExpr(I, At);
  L.B := Lo;
  L.C := Hi;
  Item := NewExpr(ekIndex, T, At);
  Item.A := Src;
  Item.B := VarExpr(I, At);
  A := NewStmt(stAssign, At);
  A.A := V;
  A.B := Coerce(Item, V.Typ);
  ExpectKw('do');
  Inc(FLoops);
  B := NewStmt(stBlock, At);
  B.Body := [A, ParseStmt];
  Dec(FLoops);
  L.Body := [B];
  Result.Body := Result.Body + [L];
end;

/// Değer döndürmeyen yerleşikler
function TParser.ParseBuiltinStmt(const Name: string; const At: TToken): TStmt;
var
  R: TRoutine;
  L: TArray<TExpr>;
  X: TExpr;
  Set_: TExpr;

  procedure Need(Lo, Hi: Integer);
  begin
    if (Length(L) < Lo) or (Length(L) > Hi) then
      if Lo = Hi then
        Err(At, '%s takes %d parameters, but %d given', [At.Text, Lo, Length(L)])
      else
        Err(At, '%s takes %d to %d parameters, but %d given', [At.Text, Lo, Hi, Length(L)]);
  end;

  function Int(E: TExpr): TExpr;
  begin
    if E.Typ.Kind <> tyInt then
      Err(E.Tok, 'integer expected but %s found', [E.Typ.Title]);
    Result := Conv(E, tInteger);
  end;

  function AddrOf(E: TExpr; Write: Boolean): TExpr;
  begin
    // Move('sabit metin'[1], ...) yalnızca okur
    if not IsLValue(E) and (Write or (E.Kind <> ekIndex) or (E.A.Kind <> ekConst)) then
      Err(E.Tok, 'a variable is required here');
    if Write then
      CheckWritable(E);
    TakeAddress(E);
    Result := NewExpr(ekAddr, tPtr, At);
    Result.A := E;
  end;

begin
  L := ParseArgs;
  Result := NewStmt(stModify, At);
  if Name.StartsWith('var') then
  begin
    Need(IfThen(Name = 'varclear', 1, IfThen(Name = 'varcast', 3, 2)), IfThen(Name = 'varclear', 1, IfThen(Name = 'varcast', 3, 2)));
    if L[0].Typ.Vari = 0 then
      Err(L[0].Tok, 'Variant variable expected but %s found', [L[0].Typ.Title]);
    CheckWritable(L[0]);
    if Name = 'varcopy' then
    begin
      Result.Kind := stAssign;
      Result.A := L[0];
      Result.B := Coerce(L[1], L[0].Typ);
      Exit;
    end;
    TakeAddress(L[0]);
    L[0] := L[0].Copy;
    L[0].Typ := tVariant;
    Result.Kind := stCall;
    Result.A := VarCall(IfThen(Name = 'varclear', 'WipeVar', IfThen(Name = 'varcast', 'CastVar', 'RedimVar')), L, nil, At);
    Exit;
  end;
  if Name = 'assert' then
  begin
    Need(1, 2);
    Result.Kind := stBlock;
    if (tfNoAssert in At.Flags) or FUnit.IsLib then
      Exit;
    Result.Kind := stIf;
    Result.A := MkNot(Coerce(L[0], tBool), At);
    if Length(L) = 1 then
      L := L + [StrConst('', At)];
    Result.Body := [NewStmt(stCall, At), nil];
    R := SysUtilsRoutine('_AssertFail');
    if R = nil then
      Result.Body[0].A := Intrin(inRunError, TType.Create(tyVoid, 'procedure', 0), IntConst(21, At), At)
    else
    begin
      X := NewExpr(ekCall, TType.Create(tyVoid, 'procedure', 0), At);
      X.Routine := R;
      X.Args := [Coerce(L[1], tString), Coerce(StrConst(At.FileName, At), tString), IntConst(At.Line, At)];
      Result.Body[0].A := X;
    end;
    Exit;
  end;
  if Name = 'new' then
  begin
    Need(1, 1);
    X := L[0];
    CheckWritable(X);
    if (X.Typ.Kind <> tyPointer) or (X.Typ.Elem = nil) then
      Err(At, 'New expects a typed pointer variable, but %s found', [X.Typ.Title]);
    Result.Kind := stAssign;
    Result.A := X;
    // Delphi gibi: yalnızca sayaçlı alanı olan tür sıfırlanır
    Result.B := RtlCall(IfThen(X.Typ.Elem.IsManaged, '_NewMem', '_NewRaw'), [IntConst(X.Typ.Elem.Size, At)], X.Typ, At);
  end
  else if MatchStr(Name, ['dispose', 'finalize', 'initialize']) then
  begin
    Need(1, 1);
    X := L[0];
    Result.Kind := stCall;
    if Name = 'dispose' then
    begin
      if (X.Typ.Kind <> tyPointer) or (X.Typ.Elem = nil) then
        Err(At, 'Dispose expects a typed pointer, but %s found', [X.Typ.Title]);
      Set_ := IntConst(0, At);
      if X.Typ.Elem.IsManaged then
        Set_ := TypeInfoExpr(X.Typ.Elem, At);
      if X.Typ.Elem.IsManaged then
        Result.A := RtlCall('_DisposeMem', [Conv(X, tInteger), Set_], TType.Create(tyVoid, 'procedure', 0), At)
      else
        Result.A := RtlCall('_DisposeRaw', [Conv(X, tInteger), IntConst(X.Typ.Elem.Size, At)],
          TType.Create(tyVoid, 'procedure', 0), At);
    end
    else
    begin
      CheckWritable(X);
      if not X.Typ.IsManaged then
        Result.A := RtlCall('_FillChar', [Conv(AddrOf(X, True), tInteger), IntConst(0, At), IntConst(0, At)],
          TType.Create(tyVoid, 'procedure', 0), At)
      else if Name = 'finalize' then
        Result.A := RtlCall('_Finalize', [Conv(AddrOf(X, True), tInteger), TypeInfoExpr(X.Typ, At)],
          TType.Create(tyVoid, 'procedure', 0), At)
      else
        Result.A := RtlCall('_FillChar', [Conv(AddrOf(X, True), tInteger), IntConst(X.Typ.Size, At), IntConst(0, At)],
          TType.Create(tyVoid, 'procedure', 0), At);
    end;
  end
  else if Name = 'setlength' then
  begin
    Need(2, 3);
    X := L[0];
    CheckWritable(X);
    Result.A := X;
    if (X.Typ.Kind = tyString) and (Length(L) = 2) then
      Result.B := RtlCall('_StrSetLength', [nil, Int(L[1])], tString, At)
    else if (X.Typ.Kind = tyAnsi) and (Length(L) = 2) then
      Result.B := RtlCall('_AnsiSetLength', [nil, Int(L[1]),
        IntConst(IfThen(X.Typ = tRaw, tAnsi.Base, X.Typ.Base), At)], X.Typ, At)
    else if X.Typ.Short and (Length(L) = 2) then
    begin
      Result.Kind := stAssign;
      Result.A := NewExpr(ekIndex, tAnsiChar, At);
      Result.A.A := X;
      Result.A.B := IntConst(0, At);
      Result.B := Conv(Int(L[1]), tAnsiChar);
    end
    else if X.Typ.Kind <> tyDynArray then
      Err(At, 'SetLength expects a string or dynamic array, but %s found', [X.Typ.Title])
    else if Length(L) = 2 then
      Result.B := RtlCall('_ArrSetLength', [nil, Int(L[1]), TypeInfoExpr(X.Typ, At)], X.Typ, At)
    else if X.Typ.Elem.Kind <> tyDynArray then
      Err(At, 'this array has one dimension')
    else
      Result.B := RtlCall('_ArrSetLength2', [nil, Int(L[1]), Int(L[2]), TypeInfoExpr(X.Typ, At)], X.Typ, At);
  end
  else if Name = 'delete' then
  begin
    Need(3, 3);
    X := L[0];
    CheckWritable(X);
    Result.A := X;
    if X.Typ.Kind = tyString then
      Result.B := RtlCall('_StrDelete', [nil, Int(L[1]), Int(L[2])], tString, At)
    else if X.Typ.Kind = tyAnsi then
      Result.B := RtlCall('_AnsiDelete', [nil, Int(L[1]), Int(L[2])], X.Typ, At)
    else if X.Typ.Short then
    begin
      Result.Kind := stCall;
      Result.A := RtlCall('_ShortDelete', [AddrOf(X, True), Int(L[1]), Int(L[2])], TType.Create(tyVoid, 'procedure', 0), At);
    end
    else if X.Typ.Kind = tyDynArray then
      Result.B := RtlCall('_ArrDelete', [nil, Int(L[1]), Int(L[2]), TypeInfoExpr(X.Typ, At)], X.Typ, At)
    else
      Err(At, 'Delete expects a string or dynamic array, but %s found', [X.Typ.Title]);
  end
  else if Name = 'insert' then
  begin
    Need(3, 3);
    X := L[1];
    CheckWritable(X);
    Result.A := X;
    if X.Typ.Kind = tyString then
      Result.B := RtlCall('_StrInsert', [nil, Coerce(L[0], tString), Int(L[2])], tString, At)
    else if X.Typ.Kind = tyAnsi then
      Result.B := RtlCall('_AnsiInsert', [nil, Coerce(L[0], X.Typ), Int(L[2])], X.Typ, At)
    else if X.Typ.Short then
    begin
      Result.Kind := stCall;
      Result.A := RtlCall('_ShortInsert', [AddrOf(X, True), Coerce(L[0], tAnsi), Int(L[2]),
        IntConst(X.Typ.Index.Hi, At)], TType.Create(tyVoid, 'procedure', 0), At);
    end
    else if X.Typ.Kind = tyDynArray then
    begin
      // Tek eleman da verilebilir
      if L[0].Typ <> X.Typ then
        if L[0].Typ.Kind = tyArrLit then
          L[0] := CoerceLit(L[0], X.Typ)
        else
        begin
          Set_ := NewExpr(ekArrayLit, tArrLit, At);
          Set_.Args := [L[0], nil];
          L[0] := CoerceLit(Set_, X.Typ);
        end;
      Result.B := RtlCall('_ArrInsert', [nil, L[0], Int(L[2]), TypeInfoExpr(X.Typ, At)], X.Typ, At);
    end
    else
      Err(At, 'Insert expects a string or dynamic array, but %s found', [X.Typ.Title]);
  end
  else if Name = 'move' then
  begin
    Need(3, 3);
    Result.Kind := stMove;
    Result.A := AddrOf(L[0], False);
    Result.B := AddrOf(L[1], True);
    Result.C := Int(L[2]);
  end
  else if Name = 'fillchar' then
  begin
    Need(3, 3);
    Result.Kind := stFill;
    Result.A := AddrOf(L[0], True);
    Result.B := Int(L[1]);
    if L[2].Typ.Kind = tyStr then
      L[2] := Coerce(L[2], tChar);
    if not L[2].Typ.IsOrdinal then
      Err(L[2].Tok, 'FillChar expects a byte value');
    Result.C := Conv(L[2], tInteger);
  end
  else
  begin
    // Include(Küme, x), Exclude(Küme, x)
    Need(2, 2);
    X := L[0];
    CheckWritable(X);
    if X.Typ.Kind <> tySet then
      Err(At, '%s expects a set variable, but %s found', [At.Text, X.Typ.Title]);
    Set_ := NewExpr(ekArrayLit, tArrLit, At);
    Set_.Args := [L[1], nil];
    Result.Kind := stAssign;
    Result.A := X;
    if Name = 'include' then
      Result.B := MkSet(opAdd, X, CoerceLit(Set_, X.Typ), At)
    else
      Result.B := MkSet(opSub, X, CoerceLit(Set_, X.Typ), At);
  end;
end;

/// Str(Sayı[:Genişlik[:Basamak]], Metin)
function TParser.ParseStr(const At: TToken): TStmt;
var
  E, W, D, S, T: TExpr;

  function Size: TExpr;
  begin
    Result := ParseExpr;
    if Result.Typ.Kind <> tyInt then
      Err(Result.Tok, 'the width must be an integer');
    Result := Conv(Result, tInteger);
  end;

begin
  ExpectSym('(');
  E := ParseExpr;
  W := nil;
  D := nil;
  if AcceptSym(':') then
    W := Size;
  if AcceptSym(':') then
    D := Size;
  ExpectSym(',');
  S := ParseExpr;
  ExpectSym(')');
  CheckWritable(S);
  if (S.Typ.Kind = tyAnsi) or S.Typ.Short then
  begin
    // Str(Sayı, Ansi): önce string'e
    T := VarExpr(HiddenVar('str$', tString), At);
    Result := NewStmt(stBlock, At);
    Result.Body := [StrStmt(E, W, D, T, At), NewStmt(stAssign, At)];
    Result.Body[1].A := S;
    Result.Body[1].B := Coerce(T, S.Typ);
    Exit;
  end;
  if S.Typ.Kind <> tyString then
    Err(S.Tok, 'Str writes its result to a string variable, but %s given', [S.Typ.Title]);
  Result := StrStmt(E, W, D, S, At);
end;

function TParser.StrStmt(E, W, D, S: TExpr; const At: TToken): TStmt;
begin
  Result := NewStmt(stAssign, At);
  Result.A := S;
  if E.Typ.Kind = tyInt then
  begin
    if D <> nil then
      Err(At, 'the number of decimals can only be given for a floating-point number');
    if W = nil then
      W := IntConst(0, At);
    if E.Typ.IsUInt64 then
      Result.B := RtlCall('_StrUInt', [E, W], tString, At)
    else
      Result.B := RtlCall('_StrInt', [Conv(E, tInt64), W], tString, At);
    Exit;
  end;
  if not (E.Typ.Kind in [tyFloat, tyCurrency]) then
    Err(E.Tok, 'number expected but %s found', [E.Typ.Title]);
  if W = nil then
    W := IntConst(23, At);
  if D = nil then
    D := IntConst(-1, At);
  if E.Typ.Kind = tyCurrency then
    Result.B := RtlCall('_StrCur', [CurRaw(E), W, D], tString, At)
  else
    Result.B := RtlCall('_StrExt', [Conv(E, tExtended), W, D], tString, At);
end;

/// Val(Metin, Sayı, HataYeri)
function TParser.ParseVal(const At: TToken): TStmt;
var
  L: TArray<TExpr>;
  Code, F: TExpr;
  S1, S2: TStmt;
  T: TType;
begin
  L := ParseArgs;
  if Length(L) <> 3 then
    Err(At, 'Val takes 3 parameters, but %d given', [Length(L)]);
  L[0] := Coerce(L[0], tString);
  CheckWritable(L[1]);
  CheckWritable(L[2]);
  if L[2].Typ.Kind <> tyInt then
    Err(L[2].Tok, 'the error position must be an integer variable, but %s found', [L[2].Typ.Title]);
  Code := VarExpr(HiddenVar('val$code', tInteger), At);
  TakeAddress(Code);
  T := L[1].Typ;
  case T.Kind of
    tyInt:
      if T.IsUInt64 then
        F := RtlCall('_ValUInt64', [L[0], Code], tUInt64, At)
      else if T.Is64 or T.IsCardinal then
        F := RtlCall('_ValInt', [L[0], IntConst(High(Int64), At), Code], tInt64, At)
      else
        F := RtlCall('_ValInt', [L[0], Conv(IntConst(MaxInt, At), tInt64), Code], tInt64, At);
    tyFloat, tyCurrency:
      F := RtlCall('_ValExt', [L[0], Code], tExtended, At);
  else
    F := nil;
    Err(L[1].Tok, 'Val writes its result to a numeric variable, but %s given', [T.Title]);
  end;
  S1 := NewStmt(stAssign, At);
  S1.A := L[1];
  if T.Kind = tyInt then
    S1.B := Cast(F, T, At)
  else
    S1.B := Coerce(F, T);
  S2 := NewStmt(stAssign, At);
  S2.A := L[2];
  S2.B := Coerce(Code, L[2].Typ);
  Result := NewStmt(stBlock, At);
  Result.Body := [S1, S2];
end;

function TParser.ParseFor: TStmt;
var
  N: TToken;
  S: TSym;
  Save: TScope;
  T: TType;
  E: TExpr;
begin
  Result := NewStmt(stFor, Tok);
  Next;
  Save := FScope;
  FScope := TScope.Create(Save);
  try
    if AcceptKw('var') then
    begin
      N := ExpectIdent;
      T := nil;
      if AcceptSym(':') then
        T := ParseType('');
      if IsKw('in') then
        Exit(ParseForIn(Result.Tok, nil, N, T));
      ExpectSym(':=');
      E := ParseExpr;
      if T = nil then
        T := E.Typ;
      if T = tSoft then
        T := tInteger;
      S := TSym.Create(skVar, N.Text, T);
      S.Owner := FCur;
      FCur.Locals.Add(S);
      Declare(S, N);
      Result.A := VarExpr(S, N);
    end
    else
    begin
      N := Tok;
      S := ParseSymRef;
      if S.Kind <> skVar then
        Err(N, '"%s" is not a variable', [N.Text]);
      if S.IsParam and S.IsRef or S.ReadOnly then
        Err(N, 'the loop variable must be a simple variable');
      Result.A := VarExpr(S, N);
      if IsKw('in') then
        Exit(ParseForIn(Result.Tok, Result.A, N, nil));
      ExpectSym(':=');
      E := ParseExpr;
    end;
    T := Result.A.Typ;
    if not T.IsOrdinal then
      Err(N, 'the loop variable must be of an ordinal type, not %s', [T.Title]);
    Result.B := Coerce(E, T);
    if AcceptKw('downto') then
      Result.Down := True
    else
      ExpectKw('to');
    Result.C := Coerce(ParseExpr, T);
    ExpectKw('do');
    Inc(FLoops);
    Result.Body := [ParseStmt];
    Dec(FLoops);
  finally
    FScope := Save;
  end;
end;

function TParser.ParseCase: TStmt;
var
  Sel: TExpr;
  T: TToken;

  function CaseConst: Int64;
  var
    E: TExpr;
  begin
    T := Tok;
    E := ConstExpr;
    if (E.Typ.Kind = tyStr) and (Sel.Typ.Kind = tyChar) then
      E := Coerce(E, Sel.Typ);
    if (E.Typ.Kind <> Sel.Typ.Kind) or
       ((E.Typ.Kind = tyEnum) and (E.Typ.Root <> Sel.Typ.Root)) then
      Err(T, 'the case value must be of type %s, but %s found', [Sel.Typ.Title, E.Typ.Title]);
    Result := E.Val.I;
  end;

var
  R, Old: TCaseRange;
  Known, Hit, Found: Boolean;
  Chosen: TStmt;
begin
  Result := NewStmt(stCase, Tok);
  Next;
  Sel := NumOf(ParseExpr, tInteger);
  Result.A := Sel;
  if not Sel.Typ.IsOrdinal then
    Err(Result.Tok, 'case needs an ordinal value, but %s found', [Sel.Typ.Title]);
  ExpectKw('of');
  Known := Sel.Kind = ekConst;
  Found := False;
  Chosen := nil;
  while not (IsKw('end') or IsKw('else')) do
  begin
    Hit := False;
    repeat
      R.Lo := CaseConst;
      R.Hi := R.Lo;
      if AcceptSym('..') then
        R.Hi := CaseConst;
      R.Branch := Length(Result.Body);
      for Old in Result.Ranges do
        if (R.Lo <= Old.Hi) and (R.Hi >= Old.Lo) then
          Err(T, 'duplicate case value');
      Result.Ranges := Result.Ranges + [R];
      Hit := Hit or Known and (R.Lo <= Sel.Val.I) and (Sel.Val.I <= R.Hi);
    until not AcceptSym(',');
    ExpectSym(':');
    Result.Body := Result.Body + [Branch(not Known or Hit)];
    if Hit then
    begin
      Found := True;
      Chosen := Result.Body[High(Result.Body)];
    end;
    if not AcceptSym(';') then
      Break;
  end;
  if AcceptKw('else') then
  begin
    if Found then
      Inc(FDead);
    Result.Body := Result.Body + [ParseBlock(['end'])];
    if Found then
      Dec(FDead);
  end
  else
    Result.Body := Result.Body + [nil];
  ExpectKw('end');
  if Known then
  begin
    if not Found then
      Chosen := Result.Body[High(Result.Body)];
    Result := Chosen;
  end;
end;

/// Live değilse dal yalnızca denetlenir, koda girmez
function TParser.Branch(Live: Boolean): TStmt;
begin
  if Live then
    Exit(ParseStmt);
  Inc(FDead);
  try
    ParseStmt;
  finally
    Dec(FDead);
  end;
  Result := nil;
end;

function TParser.ParseStmt: TStmt;
var
  Known: Boolean;
  T: TToken;
  S: TSym;
  E: TExpr;
  Lab: TStmt;
begin
  T := Tok;
  if T.Kind = tkKeyword then
  begin
    if AcceptKw('begin') then
    begin
      Result := ParseBlock(['end']);
      Next;
      Exit;
    end;
    if AcceptKw('if') then
    begin
      Result := NewStmt(stIf, T);
      Result.A := ParseCond;
      if Result.A.Typ.Kind <> tyBool then
        Err(T, 'the if condition must be Boolean, but %s found', [Result.A.Typ.Title]);
      ExpectKw('then');
      Result.Body := [nil, nil];
      Known := Result.A.Kind = ekConst;
      if not IsKw('else') then
        Result.Body[0] := Branch(not Known or (Result.A.Val.I <> 0));
      if AcceptKw('else') then
        Result.Body[1] := Branch(not Known or (Result.A.Val.I = 0));
      if Known then
        Result := Result.Body[Ord(Result.A.Val.I = 0)];
      Exit;
    end;
    if AcceptKw('while') then
    begin
      Result := NewStmt(stWhile, T);
      Result.A := ParseCond;
      if Result.A.Typ.Kind <> tyBool then
        Err(T, 'the while condition must be Boolean, but %s found', [Result.A.Typ.Title]);
      ExpectKw('do');
      Inc(FLoops);
      Result.Body := [ParseStmt];
      Dec(FLoops);
      Exit;
    end;
    if AcceptKw('repeat') then
    begin
      Result := NewStmt(stRepeat, T);
      Inc(FLoops);
      Result.Body := [ParseBlock(['until'])];
      Dec(FLoops);
      Next;
      Result.A := ParseCond;
      if Result.A.Typ.Kind <> tyBool then
        Err(T, 'the until condition must be Boolean, but %s found', [Result.A.Typ.Title]);
      Exit;
    end;
    if IsKw('for') then
      Exit(ParseFor);
    if IsKw('case') then
      Exit(ParseCase);
    if IsKw('var') or IsKw('const') then
      Exit(ParseInlineVar);
    if IsKw('try') then
      Exit(ParseTry);
    if IsKw('raise') then
      Exit(ParseRaise);
    if IsKw('with') then
      Exit(ParseWith);
    if AcceptKw('goto') then
    begin
      Result := NewStmt(stGoto, T);
      if (FCur.Labels = nil) or not FCur.Labels.TryGetValue(Tok.Key, Result.Lab) then
        Err(Tok, 'label "%s" is not declared in this function', [Tok.Text]);
      Next;
      Exit;
    end;
    if IsKw('asm') then
      Err(T, 'assembler (asm) does not work in WASM.' + TIP);
    if IsKw('else') or IsKw('end') or IsKw('until') then
      Exit(nil); // boş deyim
  end;
  if IsSym(';') then
    Exit(nil);
  Result := LabelHere;
  if Result <> nil then
  begin
    // if ... then Etiket: deyim
    E := nil;
    Lab := Result;
    Result := NewStmt(stBlock, T);
    Result.Body := [Lab, ParseStmt];
    Exit;
  end;

  S := ResultTarget;
  if S <> nil then
  begin
    Next;
    E := VarExpr(S, T);
  end
  else
  begin
    if T.Kind = tkIdent then
    begin
      S := nil;
      if (T.Key = 'system') and (PeekKey = '.') and FBuiltins.ContainsKey(PeekKey(2)) and
         (Lookup('system') = nil) then
      begin
        Next;
        Next;
        T := Tok;
        S := FBuiltins[T.Key];
      end;
      if S = nil then
        S := Lookup(T.Key);
      if (S <> nil) and (S.Kind = skBuiltin) then
      begin
        if (S.Name = 'break') or (S.Name = 'continue') then
        begin
          Next;
          if FLoops = 0 then
            Err(T, '%s can only be used inside a loop', [T.Text]);
          if S.Name = 'break' then
            Exit(NewStmt(stBreak, T));
          Exit(NewStmt(stContinue, T));
        end;
        if S.Name = 'exit' then
        begin
          Next;
          Result := NewStmt(stExit, T);
          if AcceptSym('(') then
          begin
            if not IsSym(')') then
            begin
              if (FCur.ResultSym = nil) then
                Err(T, 'a procedure cannot exit with a value');
              Result.A := VarExpr(FCur.ResultSym, T);
              Result.B := Coerce(ParseExpr, FCur.ResultType);
            end;
            ExpectSym(')');
          end;
          Exit;
        end;
        if MatchStr(S.Name, ['new', 'dispose', 'initialize', 'finalize', 'setlength', 'insert', 'delete', 'move', 'fillchar', 'include', 'exclude', 'assert', 'varclear', 'varcopy', 'varcast', 'vararrayredim']) then
        begin
          Next;
          Exit(ParseBuiltinStmt(S.Name, T));
        end;
        if S.Name = 'str' then
        begin
          Next;
          Exit(ParseStr(T));
        end;
        if S.Name = 'val' then
        begin
          Next;
          Exit(ParseVal(T));
        end;
        if (S.Name = 'inc') or (S.Name = 'dec') then
        begin
          Next;
          Result := NewStmt(stInc, T);
          Result.Down := S.Name = 'dec';
          ExpectSym('(');
          Result.A := ParseExpr;
          CheckWritable(Result.A);
          if not Result.A.Typ.IsOrdinal and not ((Result.A.Typ.Kind = tyPointer) and (Result.A.Typ.Elem <> nil)) then
            Err(T, '%s needs an integer or ordinal variable, but %s found', [T.Text, Result.A.Typ.Title]);
          if AcceptSym(',') then
          begin
            Result.B := ParseExpr;
            if Result.B.Typ.Kind <> tyInt then
              Err(T, 'the increment must be an integer');
          end
          else
            Result.B := IntConst(1, T);
          if Result.A.Typ.Kind = tyPointer then
            Result.B := MkBin(opMul, Conv(Result.B, tInteger), IntConst(Result.A.Typ.Elem.Size, T), T);
          if Result.A.Typ.Is64 then
            Result.B := Conv(Result.B, tInt64)
          else
            Result.B := Conv(Result.B, tInteger);
          ExpectSym(')');
          Exit;
        end;
      end;
    end;
    E := ParsePrimary;
    if E = nil then
      Exit(nil); // atada karşılığı olmayan "inherited;"
  end;

  if IsSym(':=') then
  begin
    T := Tok;
    Next;
    if E.Kind = ekProp then
      Exit(PropStore(E, ParseExpr, T));
    CheckWritable(E);
    Result := NewStmt(stAssign, T);
    Result.A := E;
    Result.B := Coerce(ParseExpr, E.Typ);
    Exit;
  end;
  if E.Typ.IsProc and (E.Kind in [ekVar, ekField, ekIndex, ekDeref]) and not IsSym('=') then
    E := CallPtr(E, T);
  AutoCall(E); // eksik parametre hatası
  if not (E.Kind in [ekCall, ekCallPtr, ekNew, ekRecNew]) and not ((E.Kind = ekIntr) and (E.Intr = inRunError)) then
    if IsSym('=') then
      Err(Tok, 'assignment is written with ":="')
    else
      Err(T, 'statement expected');
  Result := NewStmt(stCall, T);
  Result.A := E;
end;

{ --- ana dosya --- }

/// Masaüstü programı: "in 'X.pas'" ile yazılmış birimlerinde [JSExport] varsa yalnızca
/// o birimler alınır. Formlar, öteki birimler ve programın begin..end'i WASM'a girmez.
function TParser.LoadExportUnits(U: TUnitFile): Boolean;
type
  TItem = record
    Tok: TToken;
    Name, Path: string;
  end;
var
  Items: TArray<TItem>;
  Item: TItem;
  Lexer: TLexer;
  Toks: TTokens;
  Start, I: Integer;
  FileName, Names: string;
  Hit, Gui: Boolean;
begin
  for I := 0 to FToks.Count - 1 do
    if IsJsAttr(FToks, I, True) then
      Exit(False); // dışa açılan, programın kendi dosyasında
  Start := FPos;
  Items := [];
  Names := '';
  Gui := False;
  Next;
  while not IsSym(';') and (Tok.Kind <> tkEOF) do
  begin
    Item.Tok := Tok;
    Item.Name := '';
    while not (IsSym(',') or IsSym(';') or IsKw('in')) and (Tok.Kind <> tkEOF) do
    begin
      Item.Name := Item.Name + Tok.Text;
      Next;
    end;
    Gui := Gui or StartsText('Vcl.', Item.Name) or StartsText('FMX.', Item.Name) or SameText(Item.Name, 'Forms');
    if AcceptKw('in') then
    begin
      Item.Path := Tok.Text;
      Next;
      FileName := TPath.GetFullPath(TPath.Combine(TPath.GetDirectoryName(U.FileName), Item.Path));
      if TFile.Exists(FileName) then
      begin
        Hit := False;
        // Uyarılar burada değil, birim gerçekten yüklenirken verilir
        Lexer := TLexer.Create(FOpt.Defines, True, procedure(S: string) begin end);
        try
          try
            Toks := Lexer.Run(FileName);
            for I := 0 to Toks.Count - 1 do
              Hit := Hit or IsJsAttr(Toks, I, True);
          except
            on ECompile do
              // WASM için yazılmamış birim: alınmayacaksa hatası da önemsizdir
              Hit := TFile.ReadAllText(FileName).ToLower.Contains('[jsexport');
          end;
        finally
          Lexer.Free;
        end;
        if Hit then
        begin
          Items := Items + [Item];
          Names := Names + IfThen(Names <> '', ', ') + Item.Name;
        end;
      end;
    end;
    AcceptSym(',');
  end;
  Result := Items <> nil;
  if not Result then
  begin
    // Form kullanan program zaten derlenemez: her birimin hatası yerine asıl neden
    if Gui then
      Err(FToks.List[0], 'there is no unit to compile to WASM. Put [JSExport] before the functions to expose to JavaScript; ' +
        'they must be in a unit listed as "in ''Unit.pas''" in the uses clause of the program. ' +
        'If you do not want WASM, uncheck "Also build for WASM" in Project > WASM Settings');
    FPos := Start;
    Exit;
  end;
  FLog('Program: only units with [JSExport] are included: ' + Names);
  for Item in Items do
    U.UsesImpl.Add(LoadUnit(Item.Tok, Item.Name, Item.Path, U));
end;

procedure TParser.ParseMain(const FileName: string);
var
  Lexer: TLexer;
  U: TUnitFile;
  R: TRoutine;
  I, J: Integer;
  Empty: TToken;
  IsProgram: Boolean;
begin
  FMainFile := FileName;
  Empty := Default(TToken);
  U := TUnitFile.Create(TPath.GetFileNameWithoutExtension(FileName), FileName, False);
  FUserUnits.Add(U);
  try
    Lexer := TLexer.Create(FOpt.Defines, True, FLog);
    try
      U.Tokens := Lexer.Run(FileName);
    finally
      Lexer.Free;
    end;
    FUnit := U;
    FToks := U.Tokens;
    FPos := 0;
    if not IsKw('library') and not IsKw('program') then
      Err(Tok, 'the project file must start with "library" or "program"');
    IsProgram := IsKw('program');
    Next;
    ExpectIdent;
    ExpectSym(';');
    U.State := usImplementation;
    if not (IsProgram and IsKw('uses') and LoadExportUnits(U)) then
    begin
      if IsKw('uses') then
        ParseUses(U.UsesImpl);
      ParseSections(True);
      if IsKw('begin') then
      begin
        U.Init := TRoutine.Create(U.Name, U);
        U.Init.Tok := Tok;
        U.Init.Src := FToks;
        U.Init.BodyPos := FPos;
      end
      else if not IsKw('end') then
        Err(Tok, '"begin" or "end." expected but "%s" found', [Tok.Text]);
    end;
    U.State := usDone;

    // Liste büyüyebilir: implementation içindeki uses yeni birim ekler
    I := 0;
    while I < FUserUnits.Count do
    begin
      ParseImplementation(FUserUnits[I]);
      Inc(I);
    end;
    // Kullanıcının bütün gövdeleri denetlenir, her biri kendi hatasını verir
    for I := 0 to FUserUnits.Count - 1 do
    begin
      U := FUserUnits[I];
      J := -1;
      while J < U.Routines.Count do
      begin
        Inc(J);
        if J < U.Routines.Count then
          R := U.Routines[J]
        else
          R := U.Init;
        if (R = nil) or R.Abstract_ then
          Continue;
        try
          NeedBody(R, Empty);
        except
          on E: ECompile do
            Report(E);
        end;
      end;
    end;
  except
    on E: ECompile do
      Report(E);
  end;
end;

end.
