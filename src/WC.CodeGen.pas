unit WC.CodeGen;

{ Çözümlenmiş ağaçtan doğrudan .wasm dosyası üretir.

  Bellek düzeni: 0 .. STACK_SIZE arası aşağı doğru büyüyen yığın, sonrası
  global değişkenler. Yığın taşarsa adres eksiye düşer ve wasm hata verir.

  Yalın yerel değişkenler wasm değişkenidir. Kayıtlar, diziler ve adresi
  alınan değişkenler yığında durur. Single değerler işlemde hep f64'tür,
  yalnızca saklanırken f32'ye iner (Delphi Win64 gibi).

  string ve dinamik dizi değeri, sayaçlı bir bellek bloğunun adresidir; boş
  olan 0'dır. Bloklarla ilgili işler lib\System.pas içindeki "_" ile başlayan
  fonksiyonlardadır. Bir ifade bu değeri ya ödünç verir (Expr: sahibi başkası,
  deyim sonuna kadar yaşar) ya da devreder (ExprOwned: sayaçta payı vardır,
  alan bırakmalıdır). Ara sonuçlar deyim sonunda Done ile bırakılır; bunları
  tutan yerel değişkenler deyimler arasında hep 0'dır. }

interface

uses
  System.SysUtils, System.Classes, System.StrUtils, System.Math, System.Generics.Collections, System.Generics.Defaults,
  WC.Lexer, WC.Ast, WC.Parser, WC.Opt, WC.Async, WC.Web, WC.Debug, WC.DebugInfo, WC.Docs;

type
  /// Kütüphanenin JavaScript'ten beklediği bir fonksiyona ulaşıldı. İçe
  /// aktarılanlar baştan bilinmelidir: derleme bununla yeniden yapılır.
  ENeedImport = class(Exception);

  /// Dışına atlanırken arada çalışacak kodu olan bölüm: finally, except
  TTryCtx = class
    Depth, State: Integer;
    Jumps: TList<Integer>;  // dışarıdaki hedeflerin derinlikleri
  end;

  TBuf = class
  private
    FData: TBytes;
    FSize: Integer;
    FMarks: TArray<TMark>;
  public
    /// Bundan sonraki kod bu satırdan
    procedure Mark(const At: TToken);
    /// Satırlarıyla birlikte ekler
    procedure Add(B: TBuf);
    procedure U8(V: Byte); overload;
    procedure U8(const V: array of Byte); overload;
    procedure U32(V: Cardinal);
    procedure S64(V: Int64);
    procedure F64(const V: Double);
    procedure Str(const S: string);
    procedure Bytes(const B: TBytes);
    procedure Section(Id: Byte; B: TBuf);
    function ToBytes: TBytes;
    property Size: Integer read FSize;
  end;

  TFuncDebug = record
    At: TToken;             // begin
    Marks: TArray<TMark>;
    Locals: TArray<TPair<Integer, string>>;
    Routine: TRoutine;
    Vars: TArray<TVarPlace>;
  end;

  TCodeGen = class
  private
    FDebug: TDictionary<Integer, TFuncDebug>; // FBodies'teki sırasına göre
    FParser: TParser;
    FOpt: TOptimizer;
    FTypes: TList<string>;
    FImports: TList<TRoutine>;
    FQueue: TList<TRoutine>;
    FBodies: TList<TBytes>;
    FFuncTypes: TList<Integer>;
    FBlobs: TList<TPair<Integer, TBytes>>;   // adres, içerik
    FTexts: TDictionary<string, Integer>;
    FTypeInfos, FRtti: TDictionary<TType, Integer>;
    FDataEnd: Integer;
    FInitIndex: Integer;
    FWebTypes: TList<TType>;
    FWebText: TList<string>;
    FWebNames: TDictionary<string, TType>; // wasm.models ve wasm.enums içindeki adlar
    FWebWhy: TDictionary<TType, string>;   // JavaScript'ten oluşturulamayan sınıf: nedeni
    FWebInfo: string;
    FApi: TArray<string>;       // deneme sayfası için: fonksiyonların Pascal tanımı
    FWebProps: TDictionary<TType, TArray<TSym>>; // sınıfın JavaScript'e giden özellikleri
    FWebFor: TRoutine;          // türleri toplanan fonksiyon (hata yeri)
    // o anki fonksiyon
    FR: TRoutine;
    C: TBuf;
    FLocals: TList<Byte>;       // parametrelerden sonrakiler
    FParamCount: Integer;
    FFree: TObjectDictionary<Byte, TStack<Integer>>;
    FFrame, FFp, FLink, FDepth: Integer;
    FBreak, FContinue: TStack<Integer>;
    FHeld: TList<TPair<Integer, TType>>;     // deyim sonunda bırakılacaklar
    FHeldFree: TObjectDictionary<TType, TStack<Integer>>;
    FHeldUse, FMemUse: TList<TPair<Integer, TType>>;  // exception gelirse bakılacaklar
    FKeep: TList<TPair<Integer, TType>>;     // fonksiyon sonunda bırakılacak interface'ler
    FKeepMem: TList<TPair<Integer, TType>>;  // ve içinde interface olan geçici kayıtlar
    FTrys: TStack<TTryCtx>;
    FCaught: TStack<Integer>;                // işlenmekte olan exception nesnesi
    FHeap: Integer;                          // paylaşılan yerellerin bloğu (yerel no)
    FTable: TList<TRoutine>;
    FTableIndex: TDictionary<TRoutine, Integer>;
    FClasses: TList<TType>;
    FClassAddr: TDictionary<TType, Integer>;
    FSlots: TDictionary<TRoutine, Boolean>;  // çağrılan virtual metotlar
    FNewOf: TDictionary<string, TRoutine>;
    FHasTag, FIndirect: Boolean;
    FHeldMem: TList<TPair<Integer, TType>>;  // çerçevedeki geçici kayıtlar
    FZero: TList<TPair<Integer, Integer>>;   // girişte sıfırlanacak yerler
    // JavaScript'i bekleyen fonksiyonlar (bkz. WC.Async)
    FWait: TAsync;
    FResume: Integer;                        // dönülecek bekleme noktası, 0: yok (yerel no)
    FSp: Integer;                            // girişteki yığın göstergesi (yerel no)
    FExit: Integer;                          // Exit'in çıktığı bloğun derinliği
    FAwait: TExpr;                           // AwaitStmt'in çağırdığı
    FAsyncArg: TExpr;                        // JavaScript'e verilen fonksiyon: bekleyebilir
    FPrevs: TList<Integer>;                  // içinde bulunulan except bölümlerinin önceki nesneleri

    function TypeIndex(const Params, Results: string): Integer;
    function Signature(R: TRoutine): Integer;
    procedure EnsureBody(R: TRoutine; const At: TToken);
    function FuncIndex(R: TRoutine; const At: TToken): Integer;
    procedure Seq(const B: TArray<TStmt>);
    procedure Bind(S: TStmt);
    procedure CollectImports;
    function GlobalAddr(S: TSym): Integer;
    function AllocData(Size, Align: Integer): Integer;
    function TextAddr(const S: string; CP: Integer = 0): Integer;
    function TypeInfoAddr(T: TType): Integer;
    function RttiAddr(T: TType): Integer;

    function WT(T: TType): Byte;
    function NewLocal(V: Byte): Integer;
    function Temp(V: Byte): Integer;
    procedure Release(V: Byte; Index: Integer); overload;
    function FrameAlloc(Size, Align: Integer): Integer;

    procedure Get(L: Integer);
    procedure SetL(L: Integer);
    procedure Tee(L: Integer);
    procedure I32(V: Integer);
    procedure Op(B: Byte);
    procedure Open(Kind: Byte; Result: Byte = $40);
    procedure Close;
    function IsLogic(E: TExpr): Boolean;
    procedure Branch(E: TExpr; Target: Integer; OnTrue: Boolean);
    procedure Br(Target: Integer; Cond: Boolean = False);
    procedure AddOfs(O: Cardinal);
    procedure Compare(O: TOp; W: Byte; U: Boolean);
    procedure MemArg(T: TType; Ofs: Cardinal);
    procedure Load(T: TType; Ofs: Cardinal);
    procedure Store(T: TType; Ofs: Cardinal);
    procedure LoadPtr(Ofs: Cardinal);
    procedure StorePtr(Ofs: Cardinal);
    procedure CopyMem(Size: Integer);
    procedure Normalize(T: TType);

    function Addr(E: TExpr): Cardinal;
    function VarAddr(S: TSym): Cardinal;
    /// Değeri yığına koyar; string ve dinamik dizi ödünç verilir
    procedure Expr(E: TExpr);
    procedure ExprOwned(E: TExpr);
    /// Sonraki ifadeler çağrı içeriyorsa değeri deyim sonuna kadar korur
    procedure ExprSafe(E: TExpr; const Later: array of TExpr);
    procedure Raw(E: TExpr);
    function Owned(E: TExpr): Boolean;
    function HasCall(E: TExpr): Boolean;
    function Mentions(E: TExpr; S: TSym): Boolean;
    procedure Hold(T: TType);
    procedure Done;
    procedure Rtl(const Name: string);
    procedure AddRef(T: TType);
    procedure AssignPtr(T: TType);
    procedure CleanHeld(Mark, MemMark: Integer);
    function TableIndex(R: TRoutine): Integer;
    function ClassAddr(T: TType): Integer;
    function FinishClasses: Boolean;
    procedure WriteClasses;
    procedure UseSlot(R: TRoutine);
    function FieldsInfo(const Fields: TList<TSym>): Integer;
    function ProtoSig(T: TType): Integer;
    procedure CallIndirect(Sig: Integer);
    procedure NilCheck(L: Integer);
    procedure RunError(Code: Integer); overload;
    procedure RunError(Code: TExpr); overload;
    procedure Args(R: TRoutine; const A: TArray<TExpr>);
    function ResultArea(T: TType): Integer;
    procedure CallResult(T: TType; Ofs: Integer);
    procedure SlotIndex(R: TRoutine; L: Integer; ByClass: Boolean);
    procedure CallPtr(E: TExpr);
    procedure NewObj(E: TExpr);
    procedure NewRec(E: TExpr);
    procedure MethodRef(E: TExpr);
    procedure RefOf(E: TExpr);
    procedure VarRec(E: TExpr);
    function NewWrapper(R: TRoutine; Virt: Boolean): TRoutine;
    function ThunkFor(R: TRoutine): TRoutine;
    procedure EmitNew(R: TRoutine);
    procedure EmitThunk(R: TRoutine);
    function Implemented(R: TRoutine): TRoutine;
    procedure Catch(L, Mark, MemMark: Integer);
    procedure Throw(L: Integer);
    procedure Jump(Target: Integer);
    function OpenTry(Waits: Boolean = False): TTryCtx;
    procedure CloseTry(Ctx: TTryCtx; Exc, Mark, MemMark: Integer);
    procedure CloseJumps(Ctx: TTryCtx; Exc: Integer);
    procedure TryFinally(S: TStmt);
    procedure TryExcept(S: TStmt);
    procedure RaiseStmt(S: TStmt);
    function CanRaise(R: TRoutine): Boolean;
    function Raises(E: TExpr): Boolean;
    function StmtRaises(S: TStmt): Boolean;
    function IsSelf(E: TExpr): Boolean;
    procedure HeapFrame(R: TRoutine);
    procedure Release(T: TType); overload;
    procedure FrameAddr(Ofs: Integer);
    procedure LengthOf;
    procedure Concat(E: TExpr);
    procedure ConcatMore(const Parts: TArray<TExpr>; First: Integer; const Ready: TArray<Integer> = nil);
    procedure ArrayLit(E: TExpr);
    procedure InSet(E: TExpr);
    procedure OpenArray(A: TExpr);
    procedure LengthAfter;
    procedure Elements(E: TExpr; T: TType; Base: Integer; InFrame: Boolean);
    function Appends(Dest, Src: TExpr; out Parts: TArray<TExpr>): Boolean;
    procedure Modify(S: TStmt);
    procedure Value(E: TExpr);          // saklanacak biçimde (Single -> f32)
    procedure TruncTo32(E: TExpr);
    procedure Low32(E: TExpr);
    procedure ConvTo(E: TExpr);
    function FastFloat(E: TExpr): Boolean;
    procedure Binary(E: TExpr);
    procedure MixedCompare(E: TExpr);
    procedure Intrinsic(E: TExpr);
    function InlineMem(E: TExpr): Boolean;
    procedure Call(E: TExpr);
    procedure Assign(Dest, Src: TExpr);
    function IsLocalVar(E: TExpr): Boolean;
    function IsWasmLocal(E: TExpr): Boolean;

    procedure Block_(S: TStmt);
    procedure Stmt(S: TStmt);
    procedure ForStmt(S: TStmt);
    procedure CaseStmt(S: TStmt);
    procedure IncStmt(S: TStmt);
    procedure AwaitStmt(S: TStmt);
    function Within(S: TStmt): Boolean;
    procedure Resuming(const Body: TProc = nil; Fresh: Boolean = False);
    procedure UpTo(Point: Integer);

    procedure Prologue(R: TRoutine);
    procedure Epilogue(R: TRoutine);
    procedure Routine(R: TRoutine);
    procedure AsyncRoutine(R: TRoutine; Start, Body: TBuf);
    procedure EmitStart(R: TRoutine);
    function StarterOf(R: TRoutine): TRoutine;
    function AsyncTable(R: TRoutine): Integer;
    procedure CantWait(const At: TToken; const What: string);
    procedure BuildInit(const Inits: TArray<TRoutine>);
    procedure PadSmall;
    procedure WebFail(T: TType);
    procedure CheckMake(T: TType; Seen: TList<TType>);
    function WebObject(T: TType): string;
    function WebRecord(T: TType): string;
    function WebElem(T: TType): Integer;
    function WebType(T: TType): Integer;
    function WebName(T: TType): string;
    function ImportKey(R: TRoutine): string;
    function WebRoutine(R: TRoutine; AllowFn: Boolean = False): string;
    function WebDefault(P: TSym): string;
    function PasHead(R: TRoutine; const Name: string): string;
    function WebMethod(const Item: TExportItem; Index: Integer): string;
    procedure BuildWebInfo;
    procedure FindAsync;
    procedure MarkEnd(R: TRoutine);
    procedure AddBody(R: TRoutine; B: TBuf);
    procedure WriteNames(M: TBuf);
    function DebugName(R: TRoutine): string;
    function VarPlace(S: TSym; out V: TVarPlace): Boolean;
    procedure WriteSourceMap(M: TBuf; const Starts: TArray<Integer>; Base: Integer; const Code: TBytes);
  public
    /// Hata ayıklama bilgisi yazılsın (WC.Debug), kod yazıldığı gibi ilerlesin
    Debug: Boolean;
    /// Pascal kaynaklarının kopyası (bkz. WC.Debug)
    DebugFolder: string;
    constructor Create(AParser: TParser);
    function Build: TBytes;
    /// Dışa açılanların imzaları, JavaScript yazımıyla (bkz. WC.Web)
    property WebInfo: string read FWebInfo;
    /// Deneme sayfasına giden bilgi: birimler, Pascal tanımları ve /// açıklamaları
    function ApiInfo: string;
  end;

implementation

const
  T_I32 = $7F; T_I64 = $7E; T_F32 = $7D; T_F64 = $7C;
  STACK_SIZE = 1024 * 1024;
  BLOCK = $02; LOOP = $03; IF_ = $04; ELSE_ = $05; TRY_ = $06;

  // Sınıf tanımı (adresi sınıfın değeridir); lib\System.pas da kullanır:
  //   0 ata  4 ad  8 nesne boyu  12 alanların tanımı  16 interface tabloları
  //   20 GUID listesi  24 birimin adı  28.. virtual metotların tablo numaraları
  VMT_SLOTS = 32;

  // Bekleyen fonksiyonun bloğu; lib\System.pas (_AsyncNew) ve yükleyici de bilir
  AS_PARENT = 4; AS_DONE = 8; AS_EXC = 12; AS_STATE = 16; AS_RESULT = 24;

{ TBuf }

procedure TBuf.U8(V: Byte);
begin
  if FSize = Length(FData) then
    SetLength(FData, FSize * 2 + 64);
  FData[FSize] := V;
  Inc(FSize);
end;

procedure TBuf.U8(const V: array of Byte);
var
  B: Byte;
begin
  for B in V do
    U8(B);
end;

procedure TBuf.U32(V: Cardinal);
begin
  while V >= $80 do
  begin
    U8(Byte(V and $7F) or $80);
    V := V shr 7;
  end;
  U8(Byte(V));
end;

procedure TBuf.S64(V: Int64);
var
  B: Byte;
  Done: Boolean;
begin
  repeat
    B := Byte(V and $7F);
    // aritmetik kaydırma
    if V < 0 then V := not ((not V) shr 7) else V := V shr 7;
    Done := ((V = 0) and (B and $40 = 0)) or ((V = -1) and (B and $40 <> 0));
    if not Done then
      B := B or $80;
    U8(B);
  until Done;
end;

procedure TBuf.F64(const V: Double);
var
  B: TBytes;
begin
  SetLength(B, 8);
  Move(V, B[0], 8);
  Bytes(B);
end;

procedure TBuf.Str(const S: string);
var
  B: TBytes;
begin
  B := TEncoding.UTF8.GetBytes(S);
  U32(Length(B));
  Bytes(B);
end;

procedure TBuf.Bytes(const B: TBytes);
begin
  if Length(B) = 0 then
    Exit;
  if FSize + Length(B) > Length(FData) then
    SetLength(FData, (FSize + Length(B)) * 2);
  Move(B[0], FData[FSize], Length(B));
  Inc(FSize, Length(B));
end;

procedure TBuf.Mark(const At: TToken);
begin
  if (FMarks <> nil) and (FMarks[High(FMarks)].Ofs = FSize) then
    FMarks[High(FMarks)] := TMark.Create(FSize, At)
  else
    FMarks := FMarks + [TMark.Create(FSize, At)];
end;

procedure TBuf.Add(B: TBuf);
var
  M: TMark;
begin
  for M in B.FMarks do
  begin
    FMarks := FMarks + [M];
    Inc(FMarks[High(FMarks)].Ofs, FSize);
  end;
  Bytes(B.ToBytes);
end;

procedure TBuf.Section(Id: Byte; B: TBuf);
begin
  U8(Id);
  U32(B.Size);
  Bytes(B.ToBytes);
  B.Free;
end;

function TBuf.ToBytes: TBytes;
begin
  Result := Copy(FData, 0, FSize);
end;

{ TCodeGen }

constructor TCodeGen.Create(AParser: TParser);
begin
  inherited Create;
  FParser := AParser;
  FOpt := TOptimizer.Create(AParser, EnsureBody);
  FTypes := TList<string>.Create;
  FImports := TList<TRoutine>.Create;
  FQueue := TList<TRoutine>.Create;
  FBodies := TList<TBytes>.Create;
  FDebug := TDictionary<Integer, TFuncDebug>.Create;
  FFuncTypes := TList<Integer>.Create;
  FBlobs := TList<TPair<Integer, TBytes>>.Create;
  FTexts := TDictionary<string, Integer>.Create;
  FTypeInfos := TDictionary<TType, Integer>.Create;
  FRtti := TDictionary<TType, Integer>.Create;
  FWebTypes := TList<TType>.Create;
  FWebText := TList<string>.Create;
  FWebNames := TDictionary<string, TType>.Create;
  FWebWhy := TDictionary<TType, string>.Create;
  FWebProps := TDictionary<TType, TArray<TSym>>.Create;
  FHeld := TList<TPair<Integer, TType>>.Create;
  FHeldFree := TObjectDictionary<TType, TStack<Integer>>.Create([doOwnsValues]);
  FHeldUse := TList<TPair<Integer, TType>>.Create;
  FMemUse := TList<TPair<Integer, TType>>.Create;
  FKeep := TList<TPair<Integer, TType>>.Create;
  FKeepMem := TList<TPair<Integer, TType>>.Create;
  FTrys := TStack<TTryCtx>.Create;
  FCaught := TStack<Integer>.Create;
  FTable := TList<TRoutine>.Create;
  FTableIndex := TDictionary<TRoutine, Integer>.Create;
  FClasses := TList<TType>.Create;
  FClassAddr := TDictionary<TType, Integer>.Create;
  FSlots := TDictionary<TRoutine, Boolean>.Create;
  FNewOf := TDictionary<string, TRoutine>.Create;
  FHeldMem := TList<TPair<Integer, TType>>.Create;
  FZero := TList<TPair<Integer, Integer>>.Create;
  FPrevs := TList<Integer>.Create;
  FWait := TAsync.Create(AParser,
    procedure(R: TRoutine)
    begin
      EnsureBody(R, R.Tok);
    end);
  FLocals := TList<Byte>.Create;
  FFree := TObjectDictionary<Byte, TStack<Integer>>.Create([doOwnsValues]);
  FBreak := TStack<Integer>.Create;
  FContinue := TStack<Integer>.Create;
  FDataEnd := STACK_SIZE;
end;

/// İmzalar "parametreler>sonuçlar" biçiminde tutulur
function TCodeGen.TypeIndex(const Params, Results: string): Integer;
begin
  Result := FTypes.IndexOf(Params + '>' + Results);
  if Result < 0 then
    Result := FTypes.Add(Params + '>' + Results);
end;

function TCodeGen.WT(T: TType): Byte;
begin
  Result := T_I32;
  if T.Kind = tyFloat then
  begin
    if T.Size = 4 then Result := T_F32 else Result := T_F64;
  end
  else if T.Is64 then
    Result := T_I64;
end;

function TCodeGen.Signature(R: TRoutine): Integer;
var
  P: TSym;
  A, B: string;
begin
  if (R.ThunkOf <> nil) and R.ThunkOf.Abstract_ then
    Exit(Signature(R.ThunkOf));
  if R.ThunkOf <> nil then
    Exit(TypeIndex(Char(T_I32) + FTypes[Signature(R.ThunkOf)].Split(['>'])[0],
      FTypes[Signature(R.ThunkOf)].Split(['>'])[1]));
  if R.Async and not R.IsExternal then
    Exit(TypeIndex(Char(T_I32), ''));
  if R.StartOf <> nil then
    Exit(R.SaveOfs); // bkz. StarterOf
  if R.NewOf <> nil then
    Exit(TypeIndex(FTypes[Signature(R.NewOf)].Split(['>'])[0], Char(T_I32)));
  A := '';
  B := '';
  if R.Level > 0 then
    A := Char(T_I32);
  for P in R.Params do
    if P.IsRef then
      A := A + Char(T_I32)
    else
      A := A + Char(WT(P.Typ));
  if R.Async then
    A := A + Char(T_I32)
  else if R.ResultType <> nil then
    if R.ResultType.IsScalar then
      B := Char(WT(R.ResultType))
    else
      A := A + Char(T_I32);
  Result := TypeIndex(A, B);
end;

/// İlk istendiğinde numara verir ve üretim sırasına koyar; hiç çağrılmayan
/// fonksiyon dosyaya girmez.
/// Gövdeyi çözümler, ama fonksiyonu .wasm'a eklemez
procedure TCodeGen.EnsureBody(R: TRoutine; const At: TToken);
begin
  if R.Index >= 0 then
    Exit;
  R.Origin := At;
  if (FR <> nil) and FR.UnitFile.IsLib then
    R.Origin := FR.Origin;
  if R.IsExternal and R.UnitFile.IsLib then
    raise ENeedImport.Create(R.UnitFile.Name + '.' + R.Name);
  FParser.NeedBody(R, R.Origin);
end;

function TCodeGen.FuncIndex(R: TRoutine; const At: TToken): Integer;
begin
  if R.Index < 0 then
  begin
    EnsureBody(R, At);
    R.Index := FImports.Count + FQueue.Count;
    FQueue.Add(R);
    FFuncTypes.Add(Signature(R));
  end;
  Result := R.Index;
end;

procedure TCodeGen.CollectImports;
var
  U: TUnitFile;
  R: TRoutine;
begin
  for U in FParser.UserUnits do
    for R in U.Routines do
      if R.IsExternal then
        R.Index := FImports.Add(R);
  for R in FParser.LibImports do
    R.Index := FImports.Add(R);
end;

function TCodeGen.GlobalAddr(S: TSym): Integer;
var
  F: TFixup;
  A: Integer;
begin
  if S.Addr < 0 then
  begin
    S.Addr := AllocData(S.Typ.Size, S.Typ.Align);
    if Length(S.InitData) > 0 then
    begin
      for F in S.Fixups do
      begin
        if F.R <> nil then A := TableIndex(F.R)
        else if F.T <> nil then A := ClassAddr(F.T)
        else A := TextAddr(F.S, F.CP);
        Move(A, S.InitData[F.Ofs], 4);
      end;
      FBlobs.Add(TPair<Integer, TBytes>.Create(S.Addr, S.InitData));
    end;
  end;
  Result := S.Addr;
end;

function TCodeGen.AllocData(Size, Align: Integer): Integer;
begin
  if Align < 4 then
    Align := 4;
  Result := (FDataEnd + Align - 1) div Align * Align;
  FDataEnd := Result + Size;
end;

/// Metin sabiti: sayacı -1 olan, hiç bırakılmayan bir blok. Boş metin 0'dır.
function TCodeGen.TextAddr(const S: string; CP: Integer): Integer;
var
  B: TBytes;
  N, I: Integer;
  Key: string;
begin
  if S = '' then
    Exit(0);
  Key := S;
  if CP <> 0 then
    Key := #$FFFF + Char(CP) + S;
  if FTexts.TryGetValue(Key, Result) then
    Exit;
  N := Length(S);
  if CP <> 0 then
  begin
    // AnsiString: başlığında kod sayfası da durur (bkz. _AnsiNew)
    SetLength(B, 16 + N + 2);
    PWord(@B[2])^ := CP;
    PInteger(@B[8])^ := -1;
    PInteger(@B[12])^ := N;
    for I := 1 to N do
      B[15 + I] := Byte(S[I]);
    Result := AllocData(Length(B), 8) + 16;
    FBlobs.Add(TPair<Integer, TBytes>.Create(Result - 16, B));
    FTexts.Add(Key, Result);
    Exit;
  end;
  SetLength(B, 8 + (N + 1) * 2);
  PInteger(@B[0])^ := -1;
  PInteger(@B[4])^ := N;
  Move(S[1], B[8], N * 2);
  Result := AllocData(Length(B), 8) + 8;
  FBlobs.Add(TPair<Integer, TBytes>.Create(Result - 8, B));
  FTexts.Add(S, Result);
end;

/// Çalışma zamanının bir türü kopyalayıp bırakabilmesi için gereken tanım:
///   1                             string
///   2, eleman boyu, eleman        dinamik dizi (eleman tanımı 0 olabilir)
///   3, adet, boy, (konum, tanım)  kayıt
///   4, adet, eleman boyu, eleman  sabit boyutlu dizi
///   5                             interface
///   6                             reference to
function TCodeGen.TypeInfoAddr(T: TType): Integer;
var
  D: TArray<Integer>;
  B: TBytes;
  F: TSym;
begin
  if not T.IsManaged then
    Exit(0);
  if FTypeInfos.TryGetValue(T, Result) then
    Exit;
  if T.Vari <> 0 then
    D := [7, TableIndex(FParser.VarRoutine('_VarDrop')), TableIndex(FParser.VarRoutine('_VarKeep'))]
  else
  case T.Kind of
    tyString, tyAnsi: D := [1];
    tyIntf: D := [5];
    tyRef: D := [6];
    // Tür kendi dizisini içerebilir; adres önce kaydedilir
    tyDynArray: D := [2, T.Elem.Size, 0];
    tyArray: D := [4, Integer(T.Index.Hi - T.Index.Lo + 1), T.Elem.Size, 0];
  else
    D := [3, 0, T.Size];
    for F in T.Fields do
      if F.Typ.IsManaged then
      begin
        Inc(D[1]);
        D := D + [F.Ofs, 0];
      end;
  end;
  Result := AllocData(Length(D) * 4, 4);
  FTypeInfos.Add(T, Result);
  if T.Kind in [tyDynArray, tyArray] then
    D[High(D)] := TypeInfoAddr(T.Elem)
  else if (T.Kind = tyRecord) and (T.Vari = 0) then
  begin
    D[1] := 0;
    for F in T.Fields do
      if F.Typ.IsManaged then
      begin
        Inc(D[1]);
        D[2 + D[1] * 2] := TypeInfoAddr(F.Typ);
      end;
  end;
  SetLength(B, Length(D) * 4);
  Move(D[0], B[0], Length(B));
  FBlobs.Add(TPair<Integer, TBytes>.Create(Result, B));
end;

/// TypeInfo(T): Delphi'nin 32 bit TTypeInfo/TTypeData düzeni, System.TypInfo
/// bunu olduğu gibi okur. Önünde üç sayı durur:
///   -12 değerin boyu, -8 kendi tür tanımımız (bkz. TypeInfoAddr), -4 PPTypeInfo
function TCodeGen.RttiAddr(T: TType): Integer;
const
  NONE = Low(Integer);
var
  B: TBytes;
  Refs: TArray<TPair<Integer, TType>>;

  procedure N(V: Int64; Size: Integer);
  var
    I: Integer;
  begin
    for I := 1 to Size do
    begin
      B := B + [Byte(V)];
      V := V shr 8;
    end;
  end;

  procedure Str(const S: string);
  var
    U: TBytes;
  begin
    U := TEncoding.UTF8.GetBytes(S);
    if Length(U) > 255 then
      SetLength(U, 255);
    N(Length(U), 1);
    B := B + U;
  end;

  procedure Ref(X: TType);
  begin
    if (X <> nil) and FParser.HasRtti(X) then
      Refs := Refs + [TPair<Integer, TType>.Create(Length(B), X)];
    N(0, 4);
  end;

  procedure Unit_;
  begin
    if T.UnitFile <> nil then
      Str(T.UnitFile.Name)
    else
      Str('System');
  end;

  function OrdKind(X: TType): Integer;
  begin
    Result := Ord(X.Lo >= 0);
    if X.Kind = tyBool then
      Result := Ord(not X.Signed);
    case X.Size of
      2: Inc(Result, 2);
      4: Inc(Result, 4);
    end;
  end;

  /// DynArray'in OLE tür numarası
  function VarKind(X: TType): Integer;
  begin
    Result := -1;
    if X.Vari <> 0 then
      Exit(12);
    case X.Kind of
      tyInt:
        if (X.C = FParser.CompType) or (X.C <> X.Root) then Exit
        else if X.Size = 8 then Result := 20
        else if X.Size = 4 then Result := 3
        else if X.Size = 2 then Result := IfThen(X.Signed, 2, 18)
        else Result := IfThen(X.Signed, 16, 17);
      tyFloat:
        if X.Name = 'TDateTime' then Result := 7
        else if X.Name = 'Extended' then Result := -1
        else Result := IfThen(X.Size = 4, 4, 5);
      tyCurrency: Result := 6;
      tyBool: if X.Size = 2 then Result := 11;
      tyString: Result := IfThen(X.Name = 'WideString', 8, 74);
      tyAnsi: Result := 72;
      tyIntf, tyRef: Result := 13;
      tyDynArray: Result := VarKind(X.Elem);
    end;
  end;

  function Offset(S: TSym; const Path: TArray<TSym>): Integer;
  var
    F: TSym;
  begin
    Result := S.Ofs;
    for F in Path do
      Inc(Result, F.Ofs);
  end;

  /// Alan: $FF, virtual metot: $FE, sade metot: tablo numarası
  function Access(P, S: TSym; const Path: TArray<TSym>; Args: Integer): Integer;
  var
    R, X: TRoutine;
  begin
    if S = nil then
      Exit(0);
    if S.Kind = skField then
      Exit(Integer($FF000000) or Offset(S, Path));
    R := nil;
    for X in S.Routines do
      if Length(X.Visible) = Args + Ord(P.PropIndex <> nil) then
        R := X;
    if R = nil then
      FParser.Fail(S.Routines[0].Tok, 'accessor of published property not found: ' + S.Name);
    if R.Slot >= 0 then
    begin
      UseSlot(R);
      Exit(Integer($FE000000) or (VMT_SLOTS + R.Slot * 4));
    end;
    Result := TableIndex(Implemented(R));
  end;

  procedure Props(T: TType);
  var
    P, Q: TSym;
    I, St, First: Integer;
    Names: TStringList;
    X: TType;

    /// Atalardan başlayarak bütün adlar
    procedure Collect(X: TType);
    var
      P: TSym;
    begin
      if X = nil then
        Exit;
      Collect(X.Parent);
      if X.Pub <> nil then
        for P in X.Pub do
          if Names.IndexOf(P.Name) < 0 then
            Names.Add(P.Name);
    end;

  begin
    Names := TStringList.Create;
    Collect(T);
    N(Names.Count, 2);
    Unit_;
    if T.Pub = nil then
    begin
      N(0, 2);
      Names.Free;
      Exit;
    end;
    N(T.Pub.Count, 2);
    for P in T.Pub do
    begin
      Ref(P.Typ);
      N(Access(P, P.Getter, P.GetPath, 0), 4);
      N(Access(P, P.Setter, P.SetPath, 1), 4);
      if P.Stored <> nil then
      begin
        St := Access(P, P.Stored, P.StoredPath, 0);
        // Küçük tablo numarası True/False sanılmasın (bkz. System.TypInfo.wasm.pas)
        if St and Integer($FF000000) = 0 then
          St := St or $01000000;
      end
      else
        St := Ord(not P.NotStored);
      N(St, 4);
      if P.PropIndex <> nil then
        N(P.PropIndex.Val.I, 4)
      else
        N(NONE, 4);
      N(P.DefVal, 4);
      N(Names.IndexOf(P.Name), 2);
      Str(P.Name);
    end;
    Names.Free;
  end;

  procedure Params(R: TRoutine);
  var
    V: TArray<TSym>;
    P: TSym;
    F: Integer;
    X: TType;
  begin
    V := R.Visible;
    N(Ord(R.ResultType <> nil), 1);
    N(Length(V), 1);
    for P in V do
    begin
      F := 0;
      case P.Mode of
        pmConst: F := 2;
        pmVar: F := 1;
        pmOut: F := 32;
      end;
      X := P.Typ;
      if X.Kind = tyOpenArray then
      begin
        F := F or 20;
        X := X.Elem;
      end
      else if X.Kind in [tyClass, tyIntf, tyRef] then F := F or 8
      else if X.Short or P.ConstRef then F := F or 16;
      N(F, 1);
      Str(P.Name);
      if X.Kind = tyUntyped then Str('') else Str(RttiName(X));
    end;
    if R.ResultType <> nil then
    begin
      Str(RttiName(R.ResultType));
      Ref(R.ResultType);
    end;
    N(0, 1);
    for P in V do
      if P.Typ.Kind = tyOpenArray then Ref(nil) else Ref(P.Typ);
    N(0, 4);
  end;

var
  X: TType;
  F: TSym;
  I, Count, Base: Integer;
  G: TGUID;
  P: TPair<Integer, TType>;
begin
  if FRtti.TryGetValue(T, Result) then
    Exit;
  B := [];
  Refs := [];
  N(T.Size, 4);
  N(0, 8);
  N(FParser.KindOf(T), 1);
  Str(RttiName(T));
  case T.Kind of
    tyInt, tyChar:
      if T.C = FParser.CompType then
        N(3, 1)
      else if T.Size = 8 then
      begin
        if T.IsUInt64 then begin N(0, 8); N(-1, 8) end
        else begin N(T.Lo, 8); N(T.Hi, 8) end;
      end
      else
      begin
        N(OrdKind(T), 1);
        N(T.Lo, 4);
        N(T.Hi, 4);
      end;
    tyBool:
      begin
        N(OrdKind(T), 1);
        N(IfThen(T.Signed, Low(Integer), 0), 4);
        N(IfThen(T.Signed, MaxInt, 1), 4);
        Ref(T);
        Str('False');
        Str('True');
        Str('System');
      end;
    tyEnum:
      begin
        N(OrdKind(T), 1);
        N(T.Lo, 4);
        N(T.Hi, 4);
        Ref(T.Root);
        if T.Root = T then
          for F in T.Fields do
            Str(F.Name);
        Unit_;
      end;
    tySet:
      begin
        case T.Size of
          1: N(1, 1);
          2: N(3, 1);
          4: N(5, 1);
        else
          N($80 or T.Size, 1);
        end;
        Ref(T.Elem);
        N(2, 2);
        N(T.Base div 8, 1);
        N(T.Size, 1);
      end;
    tyFloat: N(IfThen(T.Size = 4, 0, 1), 1);
    tyCurrency: N(4, 1);
    tyAnsi: N(IfThen(T = FParser.AnsiType, 0, T.Base), 2);
    tyClass:
      begin
        N(ClassAddr(T), 4);
        Ref(T.Parent);
        Props(T);
        N(0, 2);
        N(2, 2);
        N(0, 2);
      end;
    tyMethod: Params(T.Proto);
    tyProc: N(0, 4);
    tyIntf, tyRef:
      begin
        X := T.Parent;
        if (X = nil) and (T <> FParser.IIntf) then
          X := FParser.IIntf;
        Ref(X);
        G := TGUID.Empty;
        if T.Guid <> '' then
          G := StringToGUID(T.Guid);
        N(IfThen(T.Kind = tyRef, 64, Ord(T.Guid <> '')), 1);
        SetLength(B, Length(B) + 16);
        Move(G, B[Length(B) - 16], 16);
        Unit_;
        N(0, 2);
        N($FFFF, 2);
      end;
    tyDynArray:
      begin
        N(T.Elem.Size, 4);
        if T.Elem.IsManaged then Ref(T.Elem) else Ref(nil);
        N(VarKind(T.Elem), 4);
        X := T.Elem;
        while X.Kind = tyDynArray do
          X := X.Elem;
        Ref(X);
        Unit_;
        Ref(T.Elem);
      end;
    tyRecord:
      begin
        N(T.Size, 4);
        Count := 0;
        for F in T.Fields do
          if F.Typ.IsManaged then
            Inc(Count);
        N(Count, 4);
        for F in T.Fields do
          if F.Typ.IsManaged then
          begin
            Ref(F.Typ);
            N(F.Ofs, 4);
          end;
        N(0, 1);
        N(0, 4);
        N(2, 2);
        N(0, 2);
      end;
    tyArray:
      if T.Short then
        N(T.Index.Hi, 1)
      else
      begin
        N(T.Size, 4);
        Count := 1;
        I := 0;
        X := T;
        while (X.Kind = tyArray) and not X.Short do
        begin
          Count := Count * (X.Index.Hi - X.Index.Lo + 1);
          Inc(I);
          X := X.Elem;
        end;
        N(Count, 4);
        Ref(X);
        N(I, 1);
        X := T;
        while (X.Kind = tyArray) and not X.Short do
        begin
          if X.Index.Name = '' then Ref(nil) else Ref(X.Index);
          X := X.Elem;
        end;
      end;
    tyClassRef, tyPointer: Ref(T.Elem);
  end;
  N(2, 2); // TAttrData: öznitelik yok
  Base := AllocData(Length(B), 4);
  Result := Base + 12;
  FRtti.Add(T, Result);
  PInteger(@B[4])^ := TypeInfoAddr(T);
  PInteger(@B[8])^ := Result;
  for P in Refs do
    PInteger(@B[P.Key])^ := RttiAddr(P.Value) - 4;
  FBlobs.Add(TPair<Integer, TBytes>.Create(Base, B));
end;

{ --- yerel değişkenler --- }

function TCodeGen.NewLocal(V: Byte): Integer;
begin
  Result := FParamCount + FLocals.Add(V);
end;

function TCodeGen.Temp(V: Byte): Integer;
var
  S: TStack<Integer>;
begin
  if FFree.TryGetValue(V, S) and (S.Count > 0) then
    Exit(S.Pop);
  Result := NewLocal(V);
end;

procedure TCodeGen.Release(V: Byte; Index: Integer);
var
  S: TStack<Integer>;
begin
  if not FFree.TryGetValue(V, S) then
  begin
    S := TStack<Integer>.Create;
    FFree.Add(V, S);
  end;
  S.Push(Index);
end;

function TCodeGen.FrameAlloc(Size, Align: Integer): Integer;
begin
  Result := (FFrame + Align - 1) div Align * Align;
  FFrame := Result + Size;
end;

{ --- komut yardımcıları --- }

procedure TCodeGen.Op(B: Byte);
begin
  C.U8(B);
end;

procedure TCodeGen.Get(L: Integer);
begin
  C.U8($20);
  C.U32(L);
end;

procedure TCodeGen.SetL(L: Integer);
begin
  C.U8($21);
  C.U32(L);
end;

procedure TCodeGen.Tee(L: Integer);
begin
  C.U8($22);
  C.U32(L);
end;

procedure TCodeGen.I32(V: Integer);
begin
  C.U8($41);
  C.S64(V);
end;

procedure TCodeGen.Open(Kind: Byte; Result: Byte);
begin
  C.U8(Kind);
  C.U8(Result);
  Inc(FDepth);
end;

procedure TCodeGen.Close;
begin
  C.U8($0B);
  Dec(FDepth);
end;

/// Target: bloğun açıldığı andaki derinlik (blok dahil)
function TCodeGen.IsLogic(E: TExpr): Boolean;
begin
  Result := (E.Kind = ekBin) and (E.Typ.Kind = tyBool) and (E.Op in [opAnd, opOr]);
end;

/// Koşul OnTrue ise Target bloğundan çıkar. "and" ile "or"un ara sonucu
/// üretilmez: tarayıcılar o biçimi döngüde iki kat yavaş çalıştırıyor
procedure TCodeGen.Branch(E: TExpr; Target: Integer; OnTrue: Boolean);
begin
  if E.Kind = ekSeq then
  begin
    Seq(E.Body);
    Branch(E.A, Target, OnTrue);
  end
  else if not IsLogic(E) then
  begin
    Expr(E);
    Done;
    if not OnTrue then
      Op($45);
    Br(Target, True);
  end
  else if (E.Op = opOr) = OnTrue then
  begin
    Branch(E.A, Target, OnTrue);
    Branch(E.B, Target, OnTrue);
  end
  else
  begin
    Open(BLOCK);
    Branch(E.A, FDepth, not OnTrue);
    Branch(E.B, Target, OnTrue);
    Close;
  end;
end;

procedure TCodeGen.Br(Target: Integer; Cond: Boolean);
begin
  if Cond then C.U8($0D) else C.U8($0C);
  C.U32(FDepth - Target);
end;

procedure TCodeGen.AddOfs(O: Cardinal);
begin
  if O = 0 then
    Exit;
  I32(Integer(O));
  Op($6A);
end;

/// Yığındaki iki değeri karşılaştırır
procedure TCodeGen.Compare(O: TOp; W: Byte; U: Boolean);
var
  B: Byte;
begin
  if W = T_F64 then
  begin
    case O of
      opEQ: B := $61;
      opNE: B := $62;
      opLT: B := $63;
      opGT: B := $64;
      opLE: B := $65;
    else
      B := $66;
    end;
    Op(B);
    Exit;
  end;
  case O of
    opEQ: B := $46;
    opNE: B := $47;
    opLT: B := $48 + Ord(U);
    opGT: B := $4A + Ord(U);
    opLE: B := $4C + Ord(U);
  else
    B := $4E + Ord(U);
  end;
  if W = T_I64 then
    Inc(B, $51 - $46);
  Op(B);
end;

procedure TCodeGen.MemArg(T: TType; Ofs: Cardinal);
begin
  // Hizalama yalnızca ipucudur; packed kayıtlar için en küçüğü verilir
  C.U32(0);
  C.U32(Ofs);
end;

procedure TCodeGen.Load(T: TType; Ofs: Cardinal);
begin
  if T.Kind = tyFloat then
  begin
    if T.Size = 4 then Op($2A) else Op($2B);
  end
  else
    case T.Size of
      1: if T.Signed then Op($2C) else Op($2D);
      2: if T.Signed then Op($2E) else Op($2F);
      4: Op($28);
      8: Op($29);
    end;
  MemArg(T, Ofs);
  if WT(T) = T_F32 then
    Op($BB); // f64.promote_f32
  if (T.Kind = tyBool) and T.Signed then
    C.U8([$45, $45]);
end;

/// Yığında adres ve saklama biçiminde değer bulunur
procedure TCodeGen.Store(T: TType; Ofs: Cardinal);
begin
  if (T.Kind = tyBool) and T.Signed then
    C.U8([$41, $7F, $6C]); // True bellekte -1'dir: i32.const -1, i32.mul
  if T.Kind = tyFloat then
  begin
    if T.Size = 4 then Op($38) else Op($39);
  end
  else
    case T.Size of
      1: Op($3A);
      2: Op($3B);
      4: Op($36);
      8: Op($37);
    end;
  MemArg(T, Ofs);
end;

procedure TCodeGen.LoadPtr(Ofs: Cardinal);
begin
  C.U8([$28, 2]);
  C.U32(Ofs);
end;

procedure TCodeGen.StorePtr(Ofs: Cardinal);
begin
  C.U8([$36, 2]);
  C.U32(Ofs);
end;

/// Yığında hedef ve kaynak adresi bulunur
procedure TCodeGen.CopyMem(Size: Integer);
begin
  I32(Size);
  C.U8([$FC, 10, 0, 0]);
end;

/// i32 değeri dar türün sınırlarına indirir
procedure TCodeGen.Normalize(T: TType);
begin
  if T.Kind = tyFloat then
    Exit;
  case T.Size of
    1: if T.Signed then Op($C0) else begin I32($FF); Op($71); end;
    2: if T.Signed then Op($C1) else begin I32($FFFF); Op($71); end;
  end;
end;

{ --- sayaçlı bloklar --- }

/// lib\System.pas içindeki çalışma zamanı fonksiyonunu çağırır
procedure TCodeGen.Rtl(const Name: string);
begin
  Op($10);
  C.U32(FuncIndex(FParser.RtlRoutine(Name), FR.Tok));
end;

/// Yığındaki bloğun sayacını düşürür
procedure TCodeGen.Release(T: TType);
begin
  if T.IsStr then
    Rtl('_StrRelease')
  else if T.Kind = tyIntf then
    Rtl('_IntfRelease')
  else if T.Kind = tyRef then
    Rtl('_RefRelease')
  else
  begin
    I32(TypeInfoAddr(T));
    Rtl('_ArrRelease');
  end;
end;

/// Yığındaki bloğun sayacını artırır, değeri bırakır
procedure TCodeGen.AddRef(T: TType);
begin
  if T.Kind = tyIntf then Rtl('_IntfAddRef') else Rtl('_AddRef');
end;

/// Yığında hedef adres ve devralınmış değer
procedure TCodeGen.AssignPtr(T: TType);
begin
  case T.Kind of
    tyString, tyAnsi: Rtl('_StrAssign');
    tyIntf: Rtl('_IntfAssign');
    tyRef: Rtl('_RefAssign');
  else
    I32(TypeInfoAddr(T));
    Rtl('_ArrAssign');
  end;
end;

procedure TCodeGen.FrameAddr(Ofs: Integer);
begin
  Get(FFp);
  AddOfs(Ofs);
end;

/// Yığındaki devralınmış değeri deyim sonuna kadar saklar, yığında bırakır
procedure TCodeGen.Hold(T: TType);
var
  L, X: Integer;
  St: TStack<Integer>;
begin
  if T.Kind in [tyIntf, tyRef] then
  begin
    // Delphi bunları fonksiyonun sonuna kadar tutar
    L := NewLocal(T_I32);
    FKeep.Add(TPair<Integer, TType>.Create(L, T));
    X := Temp(T_I32);
    SetL(X);
    Get(L);
    Release(T);
    Get(X);
    Tee(L);
    Release(T_I32, X);
    Exit;
  end;
  // Havuzdakiler hep 0'dır: değer hiç hesaplanmazsa bırakılacak şey de yoktur
  if FHeldFree.TryGetValue(T, St) and (St.Count > 0) then
    L := St.Pop
  else
    L := NewLocal(T_I32);
  Tee(L);
  FHeld.Add(TPair<Integer, TType>.Create(L, T));
  FHeldUse.Add(TPair<Integer, TType>.Create(L, T));
end;

/// Exception yakalandı: yarım kalan deyimin ara sonuçları bırakılır
procedure TCodeGen.CleanHeld(Mark, MemMark: Integer);
var
  I: Integer;
  Seen: TList<Integer>;
begin
  Seen := TList<Integer>.Create;
  for I := Mark to FHeldUse.Count - 1 do
    if not Seen.Contains(FHeldUse[I].Key) then
    begin
      Seen.Add(FHeldUse[I].Key);
      Get(FHeldUse[I].Key);
      Release(FHeldUse[I].Value);
      I32(0);
      SetL(FHeldUse[I].Key);
    end;
  for I := MemMark to FMemUse.Count - 1 do
  begin
    FrameAddr(FMemUse[I].Key);
    I32(TypeInfoAddr(FMemUse[I].Value));
    Rtl('_Finalize');
  end;
  Seen.Free;
end;

/// Deyim bitti: ara sonuçlar bırakılır. Yığındaki değerlere dokunmaz.
procedure TCodeGen.Done;
var
  H: TPair<Integer, TType>;
  St: TStack<Integer>;
begin
  for H in FHeld do
  begin
    Get(H.Key);
    Release(H.Value);
    I32(0);
    SetL(H.Key);
    if not FHeldFree.TryGetValue(H.Value, St) then
    begin
      St := TStack<Integer>.Create;
      FHeldFree.Add(H.Value, St);
    end;
    St.Push(H.Key);
  end;
  FHeld.Clear;
  for H in FHeldMem do
  begin
    FrameAddr(H.Key);
    I32(TypeInfoAddr(H.Value));
    Rtl('_Finalize');
  end;
  FHeldMem.Clear;
end;

/// Raw bu ifade için sayaçta payı olan bir değer mi üretir
function TCodeGen.Owned(E: TExpr): Boolean;
begin
  case E.Kind of
    ekCall, ekCallPtr, ekArrayLit, ekRefOf: Result := E.Typ.IsHandle;
    ekBin: Result := E.Typ.Kind = tyString;
    ekSeq: Result := E.Typ.IsHandle and (E.Own or Owned(E.A));
  else
    Result := False;
  end;
end;

/// Kullanıcı fonksiyonu çağırabilir mi (değişkenleri değiştirebilir)
function TCodeGen.HasCall(E: TExpr): Boolean;
var
  A: TExpr;
begin
  if E = nil then
    Exit(False);
  case E.Kind of
    ekCallPtr, ekNew, ekRecNew: Exit(True);
    ekSeq: Exit(not E.Calm or HasCall(E.A));
    ekCall:
      if not FParser.IsRtl(E.Routine) or (E.Routine.Cls <> nil) or (E.Typ.Kind = tyIntf) or
         (E.Routine.Name = '_DestroyObj') then
        Exit(True);
  end;
  for A in E.Args do
    if HasCall(A) then
      Exit(True);
  Result := HasCall(E.A) or HasCall(E.B);
end;

function TCodeGen.Mentions(E: TExpr; S: TSym): Boolean;
var
  A: TExpr;
begin
  if E = nil then
    Exit(False);
  if (E.Kind = ekVar) and (E.Sym = S) or (E.Kind = ekSeq) then
    Exit(True);
  for A in E.Args do
    if Mentions(A, S) then
      Exit(True);
  Result := Mentions(E.A, S) or Mentions(E.B, S);
end;

procedure TCodeGen.Expr(E: TExpr);
begin
  Raw(E);
  if E.Typ.IsHandle and Owned(E) then
    Hold(E.Typ);
end;

procedure TCodeGen.ExprOwned(E: TExpr);
begin
  Raw(E);
  if not Owned(E) and not (E.Kind in [ekConst, ekZero]) then
    AddRef(E.Typ);
end;

procedure TCodeGen.ExprSafe(E: TExpr; const Later: array of TExpr);
var
  X: TExpr;
begin
  if E.Typ.IsHandle and not Owned(E) and not (E.Kind in [ekConst, ekZero]) then
    for X in Later do
      if HasCall(X) then
      begin
        ExprOwned(E);
        Hold(E.Typ);
        Exit;
      end;
  Value(E);
end;

/// Yığındaki string veya dinamik dizinin uzunluğu
procedure TCodeGen.LengthOf;
var
  L: Integer;
begin
  L := Temp(T_I32);
  Tee(L);
  Open(IF_, T_I32);
  Get(L);
  I32(4);
  Op($6B);
  LoadPtr(0);
  Op(ELSE_);
  I32(0);
  Close;
  Release(T_I32, L);
end;

/// Yığında devralınmış bir metin varken Parts[First..] sonuna eklenir
/// Ready: önceden hesaplanmış parçaların yerelleri (yoksa -1)
procedure TCodeGen.ConcatMore(const Parts: TArray<TExpr>; First: Integer; const Ready: TArray<Integer>);
var
  I: Integer;
begin
  for I := First to High(Parts) do
  begin
    if (Ready <> nil) and (Ready[I] >= 0) then
      Get(Ready[I])
    else
      Expr(Parts[I]);
    if Parts[I].Typ.Kind = tyChar then
      Rtl('_StrCatChar')
    else
      Rtl('_StrCat');
  end;
end;

function ConcatParts(E: TExpr): TArray<TExpr>;
begin
  if (E.Kind = ekBin) and (E.Typ.Kind = tyString) then
    Result := ConcatParts(E.A) + ConcatParts(E.B)
  else
    Result := [E];
end;

procedure TCodeGen.Concat(E: TExpr);
var
  P: TArray<TExpr>;
  Ready: TArray<Integer>;
  First, I: Integer;
  Early: Boolean;

  procedure Part(N: Integer);
  begin
    if (Ready <> nil) and (Ready[N] >= 0) then
      Get(Ready[N])
    else
      Expr(P[N]);
  end;

begin
  P := ConcatParts(E);
  // Delphi önce fonksiyonları çağırır, değişkenleri sonra okur
  Early := False;
  for I := 0 to High(P) do
    Early := Early or HasCall(P[I]);
  if Early then
  begin
    SetLength(Ready, Length(P));
    for I := 0 to High(P) do
    begin
      Ready[I] := -1;
      if P[I].Kind in [ekConst, ekVar] then
        Continue;
      if P[I].Typ.Kind = tyString then
        ExprSafe(P[I], Copy(P, I + 1))
      else
        Expr(P[I]);
      Ready[I] := Temp(T_I32);
      SetL(Ready[I]);
    end;
  end;
  First := 1;
  if P[0].Typ.Kind = tyChar then
  begin
    Part(0);
    Rtl('_StrFromChar');
  end
  else if Owned(P[0]) and not Early then
    Raw(P[0])
  else
  begin
    // Yeni bloğun boyu baştan bilinsin diye ilk iki parça birlikte alınır
    Part(0);
    Part(1);
    if P[1].Typ.Kind = tyChar then
      Rtl('_StrJoinChar')
    else
      Rtl('_StrJoin');
    First := 2;
  end;
  ConcatMore(P, First, Ready);
  for I in Ready do
    if I >= 0 then
      Release(T_I32, I);
end;

/// S := S + x + y yazımında S'nin bloğu yerinde büyütülebilir mi
function TCodeGen.Appends(Dest, Src: TExpr; out Parts: TArray<TExpr>): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (Dest.Kind <> ekVar) or (Src.Kind <> ekBin) or (Src.Typ.Kind <> tyString) then
    Exit;
  Parts := ConcatParts(Src);
  if (Parts[0].Kind <> ekVar) or (Parts[0].Sym <> Dest.Sym) then
    Exit;
  for I := 1 to High(Parts) do
  begin
    if Mentions(Parts[I], Dest.Sym) then
      Exit;
    // Başkasının da erişebildiği değişken: parçalar ona dolaylı ulaşmamalı
    if not IsWasmLocal(Dest) and not (Parts[I].Kind in [ekConst]) and
       not ((Parts[I].Kind = ekVar) and IsWasmLocal(Parts[I])) then
      Exit;
  end;
  Result := True;
end;

/// Yığında Base yerelindeki adrese (veya çerçeveye) elemanları yazar
procedure TCodeGen.Elements(E: TExpr; T: TType; Base: Integer; InFrame: Boolean);
var
  I, O: Integer;
  X: TExpr;
begin
  for I := 0 to Length(E.Args) div 2 - 1 do
  begin
    X := E.Args[I * 2];
    if InFrame then
    begin
      Get(FFp);
      O := Base + I * T.Size;
    end
    else
    begin
      Get(Base);
      O := I * T.Size;
    end;
    if T.IsHandle then
    begin
      // Çerçevedekiler yalnızca bu çağrı için ödünçtür
      if InFrame then ExprSafe(X, E.Args) else ExprOwned(X);
      Store(T, O);
    end
    else if T.IsScalar then
    begin
      Value(X);
      Store(T, O);
    end
    else
    begin
      AddOfs(O);
      Expr(X);
      if T.IsManaged and not InFrame then
      begin
        I32(TypeInfoAddr(T));
        Rtl('_CopyManaged');
      end
      else
        CopyMem(T.Size);
    end;
  end;
end;

procedure TCodeGen.ArrayLit(E: TExpr);
var
  L: Integer;
begin
  if Length(E.Args) = 0 then
  begin
    I32(0);
    Exit;
  end;
  // İç içe dizilerde her düzey kendi yerelini kullanır
  L := Temp(T_I32);
  I32(TypeInfoAddr(E.Typ));
  I32(E.Typ.Elem.Size);
  I32(Length(E.Args) div 2);
  Rtl('_ArrNew');
  SetL(L);
  Elements(E, E.Typ.Elem, L, False);
  Get(L);
  Release(T_I32, L);
end;

/// Açık dizi parametresi: adres ve üst sınır
procedure TCodeGen.OpenArray(A: TExpr);
var
  O: Integer;
begin
  if A.Kind = ekArrayLit then
  begin
    O := FrameAlloc(Length(A.Args) div 2 * A.Typ.Elem.Size, 8);
    Elements(A, A.Typ.Elem, O, True);
    FrameAddr(O);
    I32(Length(A.Args) div 2 - 1);
    Exit;
  end;
  case A.Typ.Kind of
    tyArray:
      begin
        AddOfs(Addr(A));
        I32(Integer(A.Typ.Index.Hi - A.Typ.Index.Lo));
      end;
    tyOpenArray:
      begin
        AddOfs(Addr(A));
        Expr(A.B);
      end;
  else
    Expr(A);
    LengthAfter;
  end;
end;

/// Yığındaki dinamik dizinin ardına üst sınırını koyar
procedure TCodeGen.LengthAfter;
var
  L: Integer;
begin
  L := Temp(T_I32);
  Tee(L);
  Get(L);
  LengthOf;
  I32(1);
  Op($6B);
  Release(T_I32, L);
end;

/// x in küme
procedure TCodeGen.InSet(E: TExpr);
var
  L, I: Integer;
  W: Byte;
  U: Boolean;
begin
  W := WT(E.A.Typ);
  U := not E.A.Typ.Signed;
  if E.B <> nil then
  begin
    // Kümenin içindeyse ilgili bite bakılır
    L := Temp(T_I32);
    Expr(E.A);
    if W = T_I64 then
      Op($A7); // Delphi de alt 32 bite bakar
    if E.B.Typ.Base <> 0 then
    begin
      I32(E.B.Typ.Base);
      Op($6B);
    end;
    SetL(L);
    Get(L);
    I32(E.B.Typ.Size * 8);
    Op($49);
    Open(IF_, T_I32);
    Expr(E.B);
    Get(L);
    if not E.B.Typ.IsScalar then
    begin
      C.U8([$41, 3, $76, $6A, $2D, 0, 0]); // (adres + x shr 3)^
      Get(L);
      C.U8([$41, 7, $71]);
    end;
    C.U8([$76, $41, 1, $71]);
    Op(ELSE_);
    I32(0);
    Close;
    Release(T_I32, L);
    Exit;
  end
  else
  begin
    L := Temp(W);
    Expr(E.A);
    SetL(L);
    I32(0);
    for I := 0 to Length(E.Args) div 2 - 1 do
    begin
      Get(L);
      Expr(E.Args[I * 2]);
      if E.Args[I * 2 + 1] = nil then
        Compare(opEQ, W, U)
      else
      begin
        Compare(opGE, W, U);
        Get(L);
        Expr(E.Args[I * 2 + 1]);
        Compare(opLE, W, U);
        Op($71);
      end;
      Op($72);
    end;
  end;
  Release(W, L);
end;

{ --- adresler --- }

/// Değişkenin adresini yığına koyar, eklenecek sabit uzaklığı döndürür
function TCodeGen.VarAddr(S: TSym): Cardinal;
var
  R: TRoutine;
  Anon: Boolean;
begin
  if S.Owner = nil then
  begin
    I32(GlobalAddr(S));
    Exit(0);
  end;
  if S.Owner = FR then
  begin
    if S.Captured then
    begin
      Get(FHeap);
      Exit(S.Ofs);
    end;
    if S.IsRef and not S.InMemory then
    begin
      Get(S.Local);
      Exit(0);
    end;
    Get(FFp);
  end
  else
  begin
    // Dıştaki fonksiyonun çerçevesine zincirden çıkılır. Anonim fonksiyon
    // dıştakinin çerçevesini değil, paylaşılan yerellerinin bloğunu görür.
    Get(FLink);
    Anon := FR.Anon;
    R := FR.Parent;
    while R <> S.Owner do
    begin
      LoadPtr(0);
      Anon := R.Anon;
      R := R.Parent;
    end;
    if S.Captured and not Anon then
      LoadPtr(R.HeapOfs);
    if S.Captured then
      Exit(S.Ofs);
    if Anon then
      FParser.Fail(S.UnitFile.Tokens[0], 'internal error: "' + S.Name + '" is not visible from the anonymous function');
  end;
  if S.IsRef then
  begin
    LoadPtr(S.Ofs);
    Exit(0);
  end;
  Result := S.Ofs;
end;

function TCodeGen.Addr(E: TExpr): Cardinal;
var
  T: TType;
  L: Integer;
begin
  case E.Kind of
    ekVar:
      Result := VarAddr(E.Sym);
    ekField:
      if E.A.Typ.Kind = tyClass then
      begin
        Expr(E.A);
        if not IsSelf(E.A) and not FParser.IsRtl(FR) then
        begin
          L := Temp(T_I32);
          Tee(L);
          NilCheck(L);
          Release(T_I32, L);
        end;
        Result := E.Sym.Ofs;
      end
      else
        Result := Addr(E.A) + Cardinal(E.Sym.Ofs);
    ekDeref:
      begin
        Expr(E.A);
        Result := 0;
      end;
    ekIndex:
      begin
        T := E.A.Typ;
        if T.Kind in [tyString, tyAnsi, tyDynArray, tyPointer, tyOpenArray] then
        begin
          if E.Unique then
            if IsWasmLocal(E.A) then
            begin
              Get(E.A.Sym.Local);
              Rtl(IfThen(T.Kind = tyAnsi, '_AnsiUnique', '_StrUnique'));
              Tee(E.A.Sym.Local);
            end
            else
            begin
              AddOfs(Addr(E.A));
              Rtl(IfThen(T.Kind = tyAnsi, '_AnsiUniqueAt', '_StrUniqueAt'));
            end
          else if T.Kind = tyOpenArray then
            AddOfs(Addr(E.A))
          else
            ExprSafe(E.A, [E.B]);
          if (E.B.Kind = ekConst) and (E.B.Val.I > 0) and (E.B.Val.I < $1000000) then
            Exit(Cardinal((E.B.Val.I - Ord(T.IsStr)) * E.Typ.Size));
          Expr(E.B);
          if E.Typ.Size <> 1 then
          begin
            I32(E.Typ.Size);
            Op($6C);
          end;
          Op($6A);
          if T.IsStr then
            AddOfs(Cardinal(-E.Typ.Size));
          Exit(0);
        end;
        Result := Addr(E.A);
        if E.B.Kind = ekConst then
        begin
          Inc(Result, Cardinal((E.B.Val.I - T.Index.Lo) * T.Elem.Size));
          Exit;
        end;
        Expr(E.B);
        if T.Index.Lo <> 0 then
        begin
          I32(Integer(T.Index.Lo));
          Op($6B);
        end;
        if T.Elem.Size <> 1 then
        begin
          I32(T.Elem.Size);
          Op($6C);
        end;
        Op($6A);
      end;
  else
    if E.Typ.IsScalar then
    begin
      if (E.Kind = ekConv) and (E.A.Kind in [ekVar, ekField, ekIndex, ekDeref, ekConv]) then
        Exit(Addr(E.A));
      // Değerin geçici kopyası
      if E.Kind = ekTemp then
        E := E.A;
      L := FrameAlloc(8, 8);
      FrameAddr(L);
      Value(E);
      Store(E.Typ, 0);
      FrameAddr(L);
    end
    else
      Expr(E); // kayıt döndüren çağrı: değeri zaten adresidir
    Result := 0;
  end;
end;

function TCodeGen.IsLocalVar(E: TExpr): Boolean;
begin
  Result := (E.Kind = ekVar) and (E.Sym.Owner = FR) and not E.Sym.IsRef and not E.Sym.Captured;
end;

function TCodeGen.IsWasmLocal(E: TExpr): Boolean;
begin
  Result := (E.Kind = ekVar) and (E.Sym.Owner = FR) and not E.Sym.InMemory and
    not E.Sym.IsRef and E.Sym.Typ.IsScalar;
end;

{ --- ifadeler --- }

procedure TCodeGen.Value(E: TExpr);
begin
  Expr(E);
  if WT(E.Typ) = T_F32 then
    Op($B6);
end;

procedure TCodeGen.Raw(E: TExpr);
var
  O: Cardinal;
  L, I: Integer;
begin
  if E.Scaled <> 0 then
    FParser.Fail(E.Tok, 'internal error: Currency scale not removed');
  case E.Kind of
    ekTypeInfo:
      if E.Val.I = 1 then I32(RttiAddr(E.Sym.Typ)) else I32(TypeInfoAddr(E.Sym.Typ));
    ekArrayLit:
      ArrayLit(E);
    ekIn:
      InSet(E);
    ekConst:
      if not E.Typ.IsScalar then
        I32(TextAddr(E.Val.S) + E.Typ.Base div 8)
      else if E.Typ.IsStr then
        I32(TextAddr(E.Val.S, E.Val.CP))
      else if E.Val.IsText then
        // PChar sabiti: boş metin de #0 ile biten bir yeri göstermeli
        if E.Val.S = '' then I32(TextAddr(#0, E.Val.CP)) else I32(TextAddr(E.Val.S, E.Val.CP))
      else
      case WT(E.Typ) of
        T_I32: I32(Integer(Cardinal(E.Val.I and $FFFFFFFF)));
        T_I64:
          begin
            Op($42);
            C.S64(E.Val.I);
          end;
      else
        Op($44);
        C.F64(E.Val.F);
      end;
    ekVar, ekField, ekIndex, ekDeref:
      if IsWasmLocal(E) then
      begin
        Get(E.Sym.Local);
        // Öne alınan Single çağrının sonucu Double değişkendedir (TOptimizer.First)
        if WT(E.Sym.Typ) = T_F32 then
          Op($BB);
      end
      else
      begin
        O := Addr(E);
        if (E.Kind = ekVar) and (WT(E.Typ) = T_F32) and (WT(E.Sym.Typ) = T_F64) then
          Load(E.Sym.Typ, O)
        else if E.Typ.IsScalar then
          Load(E.Typ, O)
        else
          AddOfs(O);
      end;
    ekAddr:
      AddOfs(Addr(E.A));
    ekZero:
      if E.Typ.IsScalar then
        case WT(E.Typ) of
          T_I32: I32(0);
          T_I64: C.U8([$42, 0]);
        else
          Op($44);
          C.F64(0);
        end
      else
      begin
        O := FrameAlloc(E.Typ.Size, 8);
        FrameAddr(O);
        I32(0);
        I32(E.Typ.Size);
        C.U8([$FC, 11, 0]); // memory.fill
        Get(FFp);
        AddOfs(O);
      end;
    ekNeg:
      case WT(E.Typ) of
        T_I32: begin I32(0); Expr(E.A); Op($6B); end;
        T_I64: begin C.U8([$42, 0]); Expr(E.A); Op($7D); end;
      else
        Expr(E.A);
        Op($9A);
      end;
    ekNot:
      begin
        Expr(E.A);
        if E.Typ.Kind = tyBool then
          Op($45)
        else if E.Typ.Is64 then
          C.U8([$42, $7F, $85])
        else
        begin
          C.U8([$41, $7F, $73]);
          Normalize(E.Typ); // not Byte yine Byte'tır
        end;
      end;
    ekConv: ConvTo(E);
    ekBin: Binary(E);
    ekIntr: Intrinsic(E);
    ekCall: Call(E);
    ekTemp: Expr(E.A);
    ekSeq:
      begin
        Seq(E.Body);
        if E.Own then ExprOwned(E.A) else if E.A <> nil then Raw(E.A);
      end;
    ekSetOp:
      begin
        O := FrameAlloc(E.Typ.Size, 8);
        FrameAddr(O);
        Expr(E.A);
        Expr(E.B);
        I32(E.Typ.Size);
        case E.Op of
          opAdd: Rtl('_SetUnion');
          opMul: Rtl('_SetCommon');
        else
          Rtl('_SetMinus');
        end;
        FrameAddr(O);
      end;
    ekSetLit:
      begin
        O := FrameAlloc(E.Typ.Size, 8);
        FrameAddr(O);
        Expr(E.A);
        CopyMem(E.Typ.Size);
        for I := 0 to High(E.Args) div 2 do
        begin
          FrameAddr(O);
          Expr(E.Args[I * 2]);
          if E.Args[I * 2 + 1] <> nil then
            Expr(E.Args[I * 2 + 1]);
          I32(E.Typ.Size);
          Rtl(IfThen(E.Args[I * 2 + 1] = nil, '_SetAdd', '_SetAddRange'));
        end;
        FrameAddr(O);
      end;
    ekClassRef: I32(ClassAddr(E.Sym.Typ));
    ekVmtOf:
      begin
        Expr(E.A);
        if not IsSelf(E.A) then
        begin
          L := Temp(T_I32);
          Tee(L);
          NilCheck(L);
          Release(T_I32, L);
        end;
        LoadPtr(0);
      end;
    ekNew: NewObj(E);
    ekRecNew: NewRec(E);
    ekCallPtr: CallPtr(E);
    ekFuncRef:
      if (E = FAsyncArg) and E.Routine.Async then
        I32(-AsyncTable(E.Routine))
      else
      begin
        if E.Routine.Async then
          CantWait(E.Tok, E.Routine.Name);
        I32(TableIndex(E.Routine));
      end;
    ekMethodRef: MethodRef(E);
    ekRefOf: RefOf(E);
    ekVarRec: VarRec(E);
    ekIntfOf:
      begin
        L := Temp(T_I32);
        Expr(E.A);
        Tee(L);
        Open(IF_, T_I32);
        Get(L);
        AddOfs(E.Val.I);
        Op(ELSE_);
        I32(0);
        Close;
        Release(T_I32, L);
      end;
    ekProp, ekFuncName:
      FParser.Fail(E.Tok, 'internal error: unresolved member');
  end;
end;

/// Integer(Trunc(x)): değer 32 bite sığıyorsa kısa yol. Sığmıyorsa Delphi gibi
/// 64 bitlik sonucun alt yarısı alınır; NaN ve 64 bite de sığmayan orada hata verir.
procedure TCodeGen.TruncTo32(E: TExpr);
var
  L: Integer;
begin
  Expr(E.A);
  if E.Intr = inRound then
    Op($9E);
  L := Temp(T_F64);
  Tee(L);
  C.U8([$99, $44]);
  C.F64(2147483648.0);
  Op($63);
  Open(IF_, T_I32);
  Get(L);
  C.U8([$FC, 2]);
  Op(ELSE_);
  Get(L);
  C.U8([$B0, $A7]);
  Close;
  Release(T_F64, L);
end;

/// 64 bitlik tam sayının alt 32 biti. Toplama, çarpma gibi işlemlerde alt yarı
/// yalnızca işlenenlerin alt yarısına bağlıdır: hesap baştan 32 bit yapılır
procedure TCodeGen.Low32(E: TExpr);
begin
  if E.Kind = ekSeq then
  begin
    Seq(E.Body);
    Low32(E.A);
  end
  else if (E.Kind = ekIntr) and (E.Intr in [inTrunc, inRound]) then
    TruncTo32(E)
  else if (E.Kind = ekConst) and not E.Val.IsText then
    I32(Integer(Cardinal(E.Val.I and $FFFFFFFF)))
  else if (E.Kind = ekConv) and (E.A.Typ.Kind = tyInt) then
    if E.A.Typ.Is64 then Low32(E.A) else Expr(E.A)
  else if E.Kind = ekNeg then
  begin
    I32(0);
    Low32(E.A);
    Op($6B);
  end
  else if (E.Kind = ekBin) and (E.Op in [opAdd, opSub, opMul, opAnd, opOr, opXor]) then
  begin
    Low32(E.A);
    Low32(E.B);
    case E.Op of
      opAdd: Op($6A);
      opSub: Op($6B);
      opMul: Op($6C);
      opAnd: Op($71);
      opOr: Op($72);
      opXor: Op($73);
    end;
  end
  else
  begin
    Expr(E);
    Op($A7);
  end;
end;

procedure TCodeGen.ConvTo(E: TExpr);
var
  S, D: TType;
begin
  S := E.A.Typ;
  D := E.Typ;
  if (S.Kind = tyInt) and S.Is64 and (D.Kind = tyInt) and (D.Size <= 4) then
  begin
    Low32(E.A);
    if D.Size < 4 then
      Normalize(D);
    Exit;
  end;
  Expr(E.A);
  if S.Kind = tyMethod then
  begin
    LoadPtr(0); // metodun numarası
    Exit;
  end;
  if D.Kind = tyFloat then
  begin
    if S.Kind = tyFloat then
    begin
      if (D.Size = 4) and (S.Size = 8) then
        C.U8([$B6, $BB]); // Single'a yuvarla
      Exit;
    end;
    if S.Is64 then Op($BA - Ord(S.Signed))
    else if S.IsCardinal then Op($B8)
    else Op($B7);
    if D.Size = 4 then
      C.U8([$B6, $BB]);
    Exit;
  end;
  if D.Is64 then
  begin
    if (S.Kind = tyBool) and S.Signed then
      C.U8([$41, $7F, $6C]);
    if not S.Is64 then
      if S.Signed then Op($AC) else Op($AD);
    Exit;
  end;
  if D.Kind = tyBool then
  begin
    if S.Is64 then C.U8([$50, $45]) // eqz, eqz
    else if S.Kind <> tyBool then C.U8([$45, $45]);
    Exit;
  end;
  if S.Is64 then
    Op($A7);
  if (S.Kind = tyBool) and S.Signed then
    C.U8([$41, $7F, $6C]);
  // Kaynağın bütün değerleri hedefe sığıyorsa kırpmaya gerek yok
  if (D.Size < 4) and not ((S.Size < D.Size) and (D.Signed or not S.Signed) or
     (S.Size = D.Size) and (S.Signed = D.Signed)) then
    Normalize(D);
end;

/// Sonucu bit bit aynı olan daha hızlı işlem: x * 2 -> x + x, x / 2^n -> x * 2^-n
function TCodeGen.FastFloat(E: TExpr): Boolean;

  function IsFloat(X: TExpr): Boolean;
  begin
    Result := (X.Scaled = 0) and (WT(X.Typ) in [T_F32, T_F64]);
  end;

var
  X, K: TExpr;
  M: Extended;
  P: Integer;
begin
  Result := False;
  if not (E.Op in [opMul, opDivF]) or not IsFloat(E.A) or not IsFloat(E.B) then
    Exit;
  X := E.A;
  K := E.B;
  if (E.Op = opMul) and (X.Kind = ekConst) then
  begin
    X := E.B;
    K := E.A;
  end;
  if (K.Kind <> ekConst) or (X.Kind = ekConst) then
    Exit;
  if E.Op = opMul then
  begin
    // Değeri değiştirmeyen dönüşümler (Single -> Double gibi) atlanır
    while (X.Kind = ekConv) and (X.Scaled = 0) and (X.Typ.Kind = tyFloat) and (X.A.Typ.Kind = tyFloat) and
          (X.Typ.Size >= X.A.Typ.Size) do
      X := X.A;
    // Yalnızca yerel değişkende: geçici değişken açmak bazı tarayıcılarda
    // döngüyü çarpmanın kendisinden çok yavaşlatıyor
    if (K.Val.F <> 2) or not IsWasmLocal(X) then
      Exit;
    Expr(X);
    Expr(X);
    Op($A0);
  end
  else
  begin
    if IsNan(K.Val.F) or IsInfinite(K.Val.F) or (K.Val.F = 0) then
      Exit;
    Frexp(K.Val.F, M, P);
    // Yalnızca ikinin kuvvetlerinin tersi tam yazılabilir
    if (Abs(M) <> 0.5) or (Abs(P) > 1000) then
      Exit;
    Expr(X);
    Op($44);
    C.F64(1 / K.Val.F);
    Op($A2);
  end;
  if E.ToSingle then
    C.U8([$B6, $BB]);
  Result := True;
end;

procedure TCodeGen.Binary(E: TExpr);
var
  L: Integer;
  T: TType;
  W, B: Byte;
  U: Boolean;
begin
  T := E.A.Typ;
  if E.Typ.Kind = tyString then
  begin
    Concat(E);
    Exit;
  end;
  // Kısa devre
  if (T.Kind = tyBool) and (E.Op in [opAnd, opOr]) then
  begin
    Expr(E.A);
    Open(IF_, T_I32);
    if E.Op = opAnd then Expr(E.B) else I32(1);
    Op(ELSE_);
    if E.Op = opAnd then I32(0) else Expr(E.B);
    Close;
    Exit;
  end;

  if E.Mixed then
  begin
    MixedCompare(E);
    Exit;
  end;
  if FastFloat(E) then
    Exit;
  Expr(E.A);
  Expr(E.B);
  W := WT(T);
  if W = T_F32 then
    W := T_F64;
  if (E.Op in [opDivI, opMod]) and (E.B.Kind <> ekConst) and not FParser.IsRtl(FR) then
  begin
    L := Temp(W);
    Tee(L);
    Get(L);
    if W = T_I64 then Op($50) else Op($45);
    Open(IF_);
    RunError(1);
    Close;
    Release(W, L);
  end;
  U := (T.Kind in [tyPointer, tySet]) or ((T.Kind = tyInt) and not T.Signed and (T.Size >= 4));
  if E.Op in [opEQ .. opGE] then
  begin
    Compare(E.Op, W, U);
    Exit;
  end;
  if W = T_F64 then
  begin
    case E.Op of
      opAdd: Op($A0);
      opSub: Op($A1);
      opMul: Op($A2);
      opDivF: Op($A3);
    end;
    if E.ToSingle then
      C.U8([$B6, $BB]);
    Exit;
  end;
  if (W = T_I64) and (E.Op in [opShl, opShr]) then
    Op($AD); // kaydırma miktarı Integer'dır
  B := 0;
  case E.Op of
    opAdd: B := $6A;
    opSub: B := $6B;
    opMul: B := $6C;
    opDivI: B := $6D + Ord(U);
    opMod: B := $6F + Ord(U);
    opAnd: B := $71;
    opOr: B := $72;
    opXor: B := $73;
    opShl: B := $74;
    opShr: B := $76;
  end;
  if W = T_I64 then
    Inc(B, $7C - $6A);
  Op(B);
end;

/// UInt64 ile Int64: eksi değer her zaman küçüktür, gerisi işaretsiz karşılaştırılır
procedure TCodeGen.MixedCompare(E: TExpr);
var
  A, B: Integer;
begin
  A := Temp(T_I64);
  B := Temp(T_I64);
  Expr(E.A);
  SetL(A);
  Expr(E.B);
  SetL(B);
  if E.A.Typ.Signed then Get(A) else Get(B);
  C.U8([$42, 0, $53]); // < 0
  Open(IF_, T_I32);
  if E.A.Typ.Signed then
    I32(Ord(E.Op in [opLT, opLE, opNE]))
  else
    I32(Ord(E.Op in [opGT, opGE, opNE]));
  Op(ELSE_);
  Get(A);
  Get(B);
  Compare(E.Op, T_I64, True);
  Close;
  Release(T_I64, B);
  Release(T_I64, A);
end;

procedure TCodeGen.Intrinsic(E: TExpr);
var
  L: Integer;
  W: Byte;
begin
  case E.Intr of
    inHeapBase:
      begin
        C.U8([$23, 1]);
        Exit;
      end;
    inMemSize:
      begin
        C.U8([$3F, 0]);
        Exit;
      end;
    inRunError:
      begin
        RunError(E.A);
        Exit;
      end;
    inMemGrow:
      begin
        Expr(E.A);
        C.U8([$40, 0]);
        Exit;
      end;
    inLength:
      begin
        Expr(E.A);
        LengthOf;
        Exit;
      end;
  end;
  Expr(E.A);
  W := WT(E.A.Typ);
  if W = T_F32 then
    W := T_F64;
  case E.Intr of
    inAbs:
      if W = T_F64 then
        Op($99)
      else if E.A.Typ.Signed then
      begin
        // (x xor (x sar 31)) - (x sar 31)
        L := Temp(W);
        Tee(L);
        Get(L);
        if W = T_I32 then
        begin
          C.U8([$41, 31, $75, $73]);
          Get(L);
          C.U8([$41, 31, $75, $6B]);
        end
        else
        begin
          C.U8([$42, 63, $87, $85]);
          Get(L);
          C.U8([$42, 63, $87, $7D]);
        end;
        Release(W, L);
      end;
    inSqr:
      begin
        L := Temp(W);
        Tee(L);
        Get(L);
        case W of
          T_I32: Op($6C);
          T_I64: Op($7E);
        else
          Op($A2);
        end;
        Release(W, L);
      end;
    inSqrt: Op($9F);
    inInt:
      begin
        // + 0.0: Delphi Int(-0.5) için -0 değil 0 verir
        C.U8([$9D, $44]);
        C.F64(0);
        Op($A0);
      end;
    inFrac:
      begin
        L := Temp(T_F64);
        Tee(L);
        Get(L);
        C.U8([$9D, $A1]);
        Release(T_F64, L);
      end;
    inTrunc: Op($B0);
    inRound: C.U8([$9E, $B0]);  // en yakına, yarımda çifte
    inOdd:
      begin
        if W = T_I64 then
          Op($A7);
        C.U8([$41, 1, $71]);
      end;
  end;
end;

/// Metodun kendi Self'i: nil olamaz
function TCodeGen.IsSelf(E: TExpr): Boolean;
begin
  Result := (E.Kind = ekVar) and (E.Sym.NonNil or (E.Sym.Owner <> nil) and (E.Sym.Owner.SelfSym = E.Sym) and
    not E.Sym.Owner.SelfTested);
end;

/// Çalışma hatası: SysUtils kullanılıyorsa exception, yoksa çalışma durur
///   1 sıfıra bölme   2 nil nesne
procedure TCodeGen.RunError(Code: Integer);
var
  E: TExpr;
begin
  E := TExpr.Create;
  E.Kind := ekConst;
  E.Typ := FParser.Builtin32;
  E.Val.I := Code;
  RunError(E);
end;

procedure TCodeGen.RunError(Code: TExpr);
var
  R: TRoutine;
begin
  R := FParser.SysUtilsRoutine('_RunError');
  if R = nil then
  begin
    Op(0);
    Exit;
  end;
  Expr(Code);
  Op($10);
  C.U32(FuncIndex(R, FR.Tok));
end;

procedure TCodeGen.NilCheck(L: Integer);
begin
  Get(L);
  Op($45);
  Open(IF_);
  RunError(2);
  Close;
end;

procedure TCodeGen.CallIndirect(Sig: Integer);
begin
  FIndirect := True;
  Op($11);
  C.U32(Sig);
  Op(0);
end;

/// Fonksiyonun tablodaki yeri; 0 boş demektir
function TCodeGen.TableIndex(R: TRoutine): Integer;
begin
  if FTableIndex.TryGetValue(R, Result) then
    Exit;
  if R.Async then
    CantWait(R.Tok, R.Name);
  FuncIndex(R, R.Tok);
  Result := FTable.Add(R) + 1;
  FTableIndex.Add(R, Result);
end;

function TCodeGen.ClassAddr(T: TType): Integer;
begin
  if FClassAddr.TryGetValue(T, Result) then
    Exit;
  if T.Vmt = nil then
    raise Exception.CreateFmt('the declaration of class "%s" is incomplete', [T.Title]);
  if T.Parent <> nil then
    ClassAddr(T.Parent);
  Result := AllocData(VMT_SLOTS + T.Vmt.Count * 4, 4);
  FClassAddr.Add(T, Result);
  FClasses.Add(T);
end;

procedure TCodeGen.UseSlot(R: TRoutine);
begin
  FSlots.AddOrSetValue(R.Root, True);
end;

/// Kullanılan sınıfların, çağrılan virtual metotları üretim sırasına girer.
/// Yeni fonksiyon eklendiyse True
function TCodeGen.FinishClasses: Boolean;
var
  Info: TRoutine;
  N, I: Integer;
  T: TType;
  R: TRoutine;
  Imp: TImpl;
begin
  N := FQueue.Count;
  I := 0;
  Info := FParser.ClassInfoRoutine;
  if (Info <> nil) and (Info.Index < 0) then
    Info := nil;
  while I < FClasses.Count do
  begin
    T := FClasses[I];
    Inc(I);
    if Info <> nil then
      RttiAddr(T); // ClassInfo herhangi bir sınıf için çağrılabilir
    for R in T.Vmt do
      if FSlots.ContainsKey(R.Root) then
        TableIndex(Implemented(R));
    for Imp in T.Impls do
      for R in Imp.Intf.Vmt do
        if FSlots.ContainsKey(R) then
          TableIndex(Implemented(FParser.IntfMethod(T, Imp.Intf, R)));
  end;
  Result := FQueue.Count > N;
end;

/// Alanların sayaçlı olanlarının tanımı; yoksa 0
function TCodeGen.FieldsInfo(const Fields: TList<TSym>): Integer;
var
  T: TType;
begin
  T := TType.Create(tyRecord, '', 0);
  T.Fields := Fields;
  Result := TypeInfoAddr(T);
end;

procedure TCodeGen.WriteClasses;
var
  T, X: TType;
  D: TArray<Integer>;
  R: TRoutine;
  Fields: TList<TSym>;
  Imp: TImpl;
  Tabs, Guids: TArray<Integer>;

  function Blob(const A: TArray<Integer>): Integer;
  var
    B: TBytes;
  begin
    Result := AllocData(Length(A) * 4, 4);
    SetLength(B, Length(A) * 4);
    Move(A[0], B[0], Length(B));
    FBlobs.Add(TPair<Integer, TBytes>.Create(Result, B));
  end;

  function Slot(M: TRoutine): Integer;
  begin
    if not FTableIndex.TryGetValue(M, Result) then
      Result := 0;
  end;

  function GuidAddr(const S: string): Integer;
  var
    G: TGUID;
    B: TBytes;
  begin
    G := StringToGUID(S);
    SetLength(B, 16);
    Move(G, B[0], 16);
    Result := AllocData(16, 4);
    FBlobs.Add(TPair<Integer, TBytes>.Create(Result, B));
  end;

var
  ITab: TArray<Integer>;
  B: TBytes;
begin
  for T in FClasses do
  begin
    Fields := TList<TSym>.Create;
    X := T;
    while X <> nil do
    begin
      Fields.AddRange(X.Fields);
      X := X.Parent;
    end;
    SetLength(D, VMT_SLOTS div 4);
    D[6] := TextAddr(T.UnitFile.Name);
    D[0] := 0;
    if T.Parent <> nil then
      D[0] := ClassAddr(T.Parent);
    D[1] := TextAddr(RttiName(T));
    D[7] := 0;
    if FRtti.ContainsKey(T) then
      D[7] := RttiAddr(T);
    D[2] := T.InstSize;
    D[3] := FieldsInfo(Fields);
    D[4] := 0;
    D[5] := 0;
    if T.Impls.Count > 0 then
    begin
      Tabs := [T.Impls.Count];
      Guids := [0];
      for Imp in T.Impls do
      begin
        ITab := [Imp.Ofs];
        for R in Imp.Intf.Vmt do
          if FSlots.ContainsKey(R) then
            ITab := ITab + [Slot(Implemented(FParser.IntfMethod(T, Imp.Intf, R)))]
          else
            ITab := ITab + [0];
        Tabs := Tabs + [Imp.Ofs, Blob(ITab)];
        if Imp.Intf.Guid <> '' then
        begin
          Inc(Guids[0]);
          Guids := Guids + [GuidAddr(Imp.Intf.Guid), Imp.Ofs];
        end;
      end;
      D[4] := Blob(Tabs);
      D[5] := Blob(Guids);
    end;
    for R in T.Vmt do
      if FSlots.ContainsKey(R.Root) then
        D := D + [Slot(Implemented(R))]
      else
        D := D + [0];
    SetLength(B, 0);
    SetLength(B, Length(D) * 4);
    Move(D[0], B[0], Length(B));
    FBlobs.Add(TPair<Integer, TBytes>.Create(ClassAddr(T), B));
  end;
end;

/// "of object" ve "reference to" çağrısının imzası: önce nesne/blok
function TCodeGen.ProtoSig(T: TType): Integer;
var
  P: TArray<string>;
begin
  Result := Signature(T.Proto);
  if T.Kind = tyProc then
    Exit;
  P := FTypes[Result].Split(['>']);
  Result := TypeIndex(Char(T_I32) + P[0], P[1]);
end;

/// Self dışındaki parametreler
procedure TCodeGen.Args(R: TRoutine; const A: TArray<TExpr>);
var
  I, L: Integer;
  S: TSym;
  Vis: TArray<TSym>;
begin
  Vis := R.Visible;
  for I := 0 to High(Vis) do
  begin
    S := Vis[I];
    if S.Typ.Kind = tyOpenArray then
    begin
      // Beklerken çağıranın dizisi değişebilir: payı alınır
      if R.Async and (A[I].Typ.Kind = tyDynArray) then
      begin
        ExprOwned(A[I]);
        Hold(A[I].Typ);
        LengthAfter;
      end
      else
        OpenArray(A[I]);
    end
    else if R.JsImport and (S.Typ.Kind in [tyProc, tyRef]) then
    begin
      FAsyncArg := A[I];
      ExprSafe(A[I], Copy(A, I + 1));
      FAsyncArg := nil;
    end
    else if S.IsRef and (S.Typ.IsScalar or (S.Typ.Kind = tyUntyped)) then
    begin
      AddOfs(Addr(A[I]));
      if (S.Mode = pmOut) and (S.Typ.Kind = tyUntyped) and A[I].Typ.IsManaged then
      begin
        // Türsüz out: eski değeri çağıran bırakır
        L := Temp(T_I32);
        Tee(L);
        I32(TypeInfoAddr(A[I].Typ));
        Rtl('_Finalize');
        Get(L);
        Release(T_I32, L);
      end;
    end
    else
      ExprSafe(A[I], Copy(A, I + 1)); // kayıtta adresi
  end;
end;

/// Kayıt sonucu için çerçevede yer; adresi yığına konur
function TCodeGen.ResultArea(T: TType): Integer;
begin
  Result := 0;
  if (T = nil) or T.IsScalar then
    Exit;
  Result := FrameAlloc(T.Size, 8);
  if T.HasIntf then
  begin
    // Delphi bunları fonksiyonun sonuna kadar tutar; döngüde önceki tur burada bırakılır
    FKeepMem.Add(TPair<Integer, TType>.Create(Result, T));
    FrameAddr(Result);
    I32(TypeInfoAddr(T));
    Rtl('_Finalize');
  end;
  FrameAddr(Result);
  if T.IsManaged then
  begin
    FZero.Add(TPair<Integer, Integer>.Create(Result, T.Size));
    if not T.HasIntf then
      FHeldMem.Add(TPair<Integer, TType>.Create(Result, T));
    FMemUse.Add(TPair<Integer, TType>.Create(Result, T));
  end;
end;

procedure TCodeGen.CallResult(T: TType; Ofs: Integer);
begin
  if T = nil then
    Exit;
  if not T.IsScalar then
    FrameAddr(Ofs)
  else if WT(T) = T_F32 then
    Op($BB);
end;

/// L: nesne (veya ByClass ise sınıf). Virtual metodun tablo numarasını okur
procedure TCodeGen.SlotIndex(R: TRoutine; L: Integer; ByClass: Boolean);
begin
  UseSlot(R);
  Get(L);
  if R.Cls.Kind = tyIntf then
  begin
    LoadPtr(0);
    LoadPtr(4 + R.Slot * 4);
    Exit;
  end;
  if not ByClass then
    LoadPtr(0);
  LoadPtr(VMT_SLOTS + R.Slot * 4);
end;

/// Küçük ve sayaçsız türde New ve Dispose'un sık geçilen yolunu çağrı yerine yazar.
/// Chrome bunları kendisi ancak çağıran fonksiyon yeterince büyükse gömer; küçük
/// fonksiyonlarda gömmeyince New ve Dispose yaklaşık iki kat yavaşlıyordu.
/// Boş blok zinciri bloktan okunan sınıfla değil sabitle seçilir: okunanla seçilince
/// işlemci sonraki New'da bu yazmanın adresini beklemek zorunda kalır.
function TCodeGen.InlineMem(E: TExpr): Boolean;
const
  // lib\System.pas ile aynı olmalı
  HEADER = 16;
  SMALL_MAX = 1024;
var
  New_: Boolean;
  Size, Cls, List, L: Integer;
begin
  New_ := E.Routine = FParser.RtlRoutine('_NewRaw');
  if not New_ and (E.Routine <> FParser.RtlRoutine('_DisposeRaw')) then
    Exit(False);
  if New_ then Size := E.Args[0].Val.I else Size := E.Args[1].Val.I;
  if (Size <= 0) or (Size > SMALL_MAX - HEADER) then
    Exit(False);
  Result := True;
  Cls := (Size + HEADER + 15) div 16; // SizeClass
  FuncIndex(E.Routine, E.Tok); // System'in uygulama bölümü okunmuş olsun
  List := GlobalAddr(FParser.RtlVar('FreeList')) + Cls * 4;
  if New_ then
  begin
    L := Temp(T_I32);
    I32(List);
    LoadPtr(0);
    Tee(L);
    Open($04, T_I32);
    I32(List);
    Get(L);
    LoadPtr(0);
    StorePtr(0);
    Get(L);
    Op($05);
    I32(Size);
    Rtl('_NewRaw');
    Close;
  end
  else
  begin
    Expr(E.Args[0]);
    L := Temp(T_I32);
    Tee(L);
    Open($04, $40);
    Get(L);
    I32(HEADER);
    Op($6B);
    C.U8([$2F, 0, 0]); // i32.load16_u: bloğun sınıfı
    I32(Cls);
    Op($46);
    Open($04, $40);
    Get(L);
    I32(List);
    LoadPtr(0);
    StorePtr(0);
    I32(List);
    Get(L);
    StorePtr(0);
    Op($05); // başka boyda GetMem ile alınmış
    Get(L);
    Rtl('_Free');
    Close;
    Close;
  end;
  Release(T_I32, L);
end;

procedure TCodeGen.Call(E: TExpr);
var
  R, P: TRoutine;
  Ofs, L: Integer;
begin
  if InlineMem(E) then
    Exit;
  R := E.Routine;
  if R.Async and ((E <> FAwait) or E.Virt) then
    CantWait(E.Tok, R.Name);
  L := -1;
  if R.Level > 0 then
    // Çağrılanın dışındaki fonksiyonun çerçevesi
    if R.Parent = FR then
      Get(FFp)
    else
    begin
      Get(FLink);
      P := FR;
      while P.Parent <> R.Parent do
      begin
        if P.Anon then
          Break;
        P := P.Parent;
        LoadPtr(0);
      end;
      if P.Anon then
        FParser.Fail(E.Tok, 'calling nested function ("' + R.Name +
          '") from inside an anonymous function is not supported yet');
    end;
  if R.SelfSym <> nil then
  begin
    if R.SelfSym.Mode = pmVar then
      if E.A.Typ.IsScalar then
        AddOfs(Addr(E.A))
      else
        Expr(E.A)
    else
    begin
      ExprSafe(E.A, E.Args);
      if not E.Virt and (R.Cls.Kind = tyClass) and not R.ClassMeth and not IsSelf(E.A) and
         not FParser.IsRtl(R) and not FParser.IsRtl(FR) then
      begin
        // Self'i denetlemeden kullanan metot nil ile çağrılamaz
        FuncIndex(R, E.Tok);
        if R.UsesSelf and not R.SelfTested then
        begin
          L := Temp(T_I32);
          Tee(L);
          NilCheck(L);
          Release(T_I32, L);
        end;
      end;
      if E.Virt then
      begin
        L := Temp(T_I32);
        Tee(L);
        if not IsSelf(E.A) and (E.A.Kind <> ekClassRef) and not FParser.IsRtl(FR) then
          NilCheck(L);
        if R.Cls.Kind = tyIntf then
        begin
          // Interface değeri nesnenin içini gösterir; metot nesneyi bekler
          Get(L);
          LoadPtr(0);
          LoadPtr(0);
          Op($6B);
        end;
      end;
    end;
  end;
  Args(R, E.Args);
  if R.Async then
  begin
    Op($10);
    C.U32(FuncIndex(StarterOf(R), E.Tok));
    Exit;
  end;
  Ofs := ResultArea(R.ResultType);
  if E.Virt then
  begin
    SlotIndex(R, L, R.ClassMeth);
    CallIndirect(Signature(R));
    Release(T_I32, L);
  end
  else
  begin
    Op($10);
    C.U32(FuncIndex(R, E.Tok));
  end;
  CallResult(R.ResultType, Ofs);
  if (R.ResultType <> nil) and R.IsExternal and not R.ResultType.IsHandle and R.ResultType.IsScalar then
    Normalize(R.ResultType);
end;

/// Fonksiyon değişkeninin çağrılması
procedure TCodeGen.CallPtr(E: TExpr);
var
  L, Ofs: Integer;
  T: TType;
begin
  T := E.A.Typ;
  ExprSafe(E.A, E.Args);
  L := Temp(T_I32);
  if T.Kind = tyProc then
    SetL(L)
  else
  begin
    if T.Kind = tyMethod then
    begin
      // Değişken çağrı sırasında değişebilir: ikisi de baştan okunur
      Ofs := Temp(T_I32);
      Tee(Ofs);
      LoadPtr(0);
      SetL(L);
      NilCheck(L);
      Get(Ofs);
      Release(T_I32, Ofs);
    end
    else
    begin
      Tee(L);
      NilCheck(L);
    end;
    LoadPtr(4);
  end;
  Args(E.Routine, E.Args);
  Ofs := ResultArea(E.Routine.ResultType);
  if T.Kind = tyProc then
    NilCheck(L);
  Get(L);
  if T.Kind = tyRef then
    LoadPtr(0);
  CallIndirect(ProtoSig(T));
  Release(T_I32, L);
  CallResult(E.Routine.ResultType, Ofs);
end;

/// Nesne oluşturan sarmalayıcı: (sınıf, kurucunun parametreleri) -> nesne
function TCodeGen.NewWrapper(R: TRoutine; Virt: Boolean): TRoutine;
var
  Key: string;
begin
  Key := IntToHex(NativeInt(R)) + IfThen(Virt, 'v');
  if FNewOf.TryGetValue(Key, Result) then
    Exit;
  Result := TRoutine.Create('new$' + R.Name, R.UnitFile);
  Result.Tok := R.Tok;
  Result.NewOf := R;
  Result.ClassMeth := Virt;
  Result.Parsed := True;
  FNewOf.Add(Key, Result);
end;

procedure TCodeGen.NewObj(E: TExpr);
begin
  Expr(E.A);
  Args(E.Routine, E.Args);
  Op($10);
  C.U32(FuncIndex(NewWrapper(E.Routine, E.Virt), E.Tok));
end;

procedure TCodeGen.EmitNew(R: TRoutine);
var
  Sig: string;
  I, Obj, Exc, Sp: Integer;
  Body, Full: TBuf;
begin
  Sig := FTypes[Signature(R.NewOf)].Split(['>'])[0];
  FParamCount := Length(Sig);
  FDepth := 0;
  FFrame := 0;
  Body := TBuf.Create;
  C := Body;
  Obj := NewLocal(T_I32);
  Exc := NewLocal(T_I32);
  Sp := NewLocal(T_I32);
  C.U8([$23, 0]);
  SetL(Sp);
  Get(0);
  Rtl('_NewObj');
  SetL(Obj);
  Open(TRY_);
  Get(Obj);
  for I := 1 to FParamCount - 1 do
    Get(I);
  if R.ClassMeth then
  begin
    SlotIndex(R.NewOf, 0, True);
    CallIndirect(Signature(R.NewOf));
  end
  else
  begin
    Op($10);
    C.U32(FuncIndex(R.NewOf, R.Origin));
  end;
  Get(Obj);
  Rtl('_AfterNew');
  C.U8([$07, 0]);
  FHasTag := True;
  SetL(Exc);
  Get(Sp);
  C.U8([$24, 0]);
  // Kurucusu yarım kalan nesne de yıkılır
  Get(Obj);
  Rtl('_DestroyObj');
  Throw(Exc);
  Close;
  Get(Obj);
  Op($0B);
  Full := TBuf.Create;
  Full.U32(FLocals.Count);
  for I := 0 to FLocals.Count - 1 do
    Full.U8([1, FLocals[I]]);
  Full.Bytes(Body.ToBytes);
  FBodies.Add(Full.ToBytes);
  Full.Free;
  Body.Free;
end;

/// Abstract kalmış metodun yerine hata veren fonksiyon
function TCodeGen.Implemented(R: TRoutine): TRoutine;
begin
  if R.Abstract_ then
    Result := ThunkFor(R)
  else
    Result := R;
end;

/// Sade fonksiyonun "reference to ile çağrılabilen hali: ilk parametreyi atar
function TCodeGen.ThunkFor(R: TRoutine): TRoutine;
begin
  if R.Wrapper = nil then
  begin
    R.Wrapper := TRoutine.Create('thunk$' + R.Name, R.UnitFile);
    R.Wrapper.Tok := R.Tok;
    R.Wrapper.ThunkOf := R;
    R.Wrapper.Parsed := True;
  end;
  Result := R.Wrapper;
end;

procedure TCodeGen.EmitThunk(R: TRoutine);
var
  I: Integer;
  B: TBuf;
begin
  B := TBuf.Create;
  C := B;
  if R.ThunkOf.Abstract_ then
  begin
    FParamCount := 0;
    FFrame := 0;
    C.U32(0);
    RunError(4);
    C.U8([0, $0B]);
    FBodies.Add(B.ToBytes);
    B.Free;
    Exit;
  end;
  C.U32(0);
  for I := 1 to Length(FTypes[Signature(R.ThunkOf)].Split(['>'])[0]) do
    Get(I);
  Op($10);
  C.U32(FuncIndex(R.ThunkOf, R.Origin));
  Op($0B);
  FBodies.Add(B.ToBytes);
  B.Free;
end;

/// Kayıt kurucusu: geçici kayıt üzerinde çalışır
procedure TCodeGen.NewRec(E: TExpr);
var
  O: Integer;
  T: TType;
begin
  T := E.Typ;
  O := FrameAlloc(T.Size, 8);
  if T.IsManaged then
  begin
    FZero.Add(TPair<Integer, Integer>.Create(O, T.Size));
    FHeldMem.Add(TPair<Integer, TType>.Create(O, T));
    FMemUse.Add(TPair<Integer, TType>.Create(O, T));
  end
  else
  begin
    FrameAddr(O);
    I32(0);
    I32(T.Size);
    C.U8([$FC, 11, 0]);
  end;
  FrameAddr(O);
  Args(E.Routine, E.Args);
  Op($10);
  C.U32(FuncIndex(E.Routine, E.Tok));
  FrameAddr(O);
end;

/// Nesne.Metot değeri: 0 tablo numarası, 4 nesne
procedure TCodeGen.MethodRef(E: TExpr);
var
  O, L: Integer;
begin
  O := FrameAlloc(8, 4);
  L := Temp(T_I32);
  Expr(E.A);
  SetL(L);
  FrameAddr(O);
  if E.Virt then
  begin
    NilCheck(L);
    SlotIndex(E.Routine, L, E.Routine.ClassMeth);
  end
  else
    I32(TableIndex(E.Routine));
  StorePtr(0);
  FrameAddr(O);
  Get(L);
  if E.Virt and (E.Routine.Cls.Kind = tyIntf) then
  begin
    Get(L);
    LoadPtr(0);
    LoadPtr(0);
    Op($6B);
  end;
  StorePtr(4);
  FrameAddr(O);
  Release(T_I32, L);
end;

/// "reference to" bloğu: 0 tablo numarası, 4 ilk parametre, 8 blok mu
procedure TCodeGen.RefOf(E: TExpr);
var
  L: Integer;
begin
  if E.B <> nil then
  begin
    L := Temp(T_I32);
    Expr(E.B);
    Tee(L);
    LoadPtr(0);
    Get(L);
    LoadPtr(4);
    I32(0);
    Release(T_I32, L);
  end
  else if E.Routine.Anon then
  begin
    if (E = FAsyncArg) and E.Routine.Async then
      I32(-AsyncTable(E.Routine))
    else
      I32(TableIndex(E.Routine));
    Get(FHeap);
    I32(1);
  end
  else if E.A <> nil then
  begin
    L := Temp(T_I32);
    Expr(E.A);
    SetL(L);
    if E.Virt then
    begin
      NilCheck(L);
      SlotIndex(E.Routine, L, E.Routine.ClassMeth);
    end
    else
      I32(TableIndex(E.Routine));
    Get(L);
    I32(0);
    Release(T_I32, L);
  end
  else
  begin
    if (E = FAsyncArg) and E.Routine.Async then
      I32(-TableIndex(ThunkFor(StarterOf(E.Routine))))
    else
    begin
      if E.Routine.Async then
        CantWait(E.Tok, E.Routine.Name);
      I32(TableIndex(ThunkFor(E.Routine)));
    end;
    I32(0);
    I32(0);
  end;
  Rtl('_MakeRef');
end;

/// array of const elemanı (TVarRec): 0 değer veya adresi, 4 tür numarası
procedure TCodeGen.VarRec(E: TExpr);
var
  O, V, K: Integer;
  T: TType;
begin
  O := FrameAlloc(8, 4);
  T := E.A.Typ;
  K := 0;
  V := -1;
  case T.Kind of
    tyInt: if T.Size = 8 then K := 16;
    tyBool: K := 1;
    tyChar: K := IfThen(T.Size = 1, 2, 9);
    tyFloat: K := 3;
    tyCurrency: K := 12;
    tyString: K := 17;
    tyAnsi: K := 11;
    tyPointer, tyNil, tyProc: 
      if (T.Elem = nil) or (T.Elem.Kind <> tyChar) then K := 5
      else if T.Elem.Size = 1 then K := 6
      else K := 10;
    tyClass: K := 7;
    tyClassRef: K := 8;
    tyIntf: K := 14;
    tyArray: K := 4;
  end;
  if E.Val.I <> 0 then
    K := E.Val.I;
  if K in [3, 12, 16] then
  begin
    // Sığmayan değer ayrı durur, kaydında adresi vardır
    V := FrameAlloc(8, 8);
    FrameAddr(V);
    Expr(E.A);
    if T.Kind = tyFloat then Op($39) else Op($37);
    C.U8([3, 0]);
    FrameAddr(O);
    FrameAddr(V);
  end
  else
  begin
    FrameAddr(O);
    ExprSafe(E.A, []);
  end;
  StorePtr(0);
  FrameAddr(O);
  I32(K);
  StorePtr(4);
  FrameAddr(O);
end;

/// Anonim fonksiyonun da kullandığı yereller ayrı bir blokta durur:
/// 0 dıştakinin bloğu, 4 alanların tanımı, 8.. değişkenler
procedure TCodeGen.HeapFrame(R: TRoutine);
var
  Fields: TList<TSym>;
  S, F: TSym;
  Ofs: Integer;
  All: TArray<TSym>;
begin
  Fields := TList<TSym>.Create;
  Ofs := 8;
  All := R.Params.ToArray + R.Locals.ToArray;
  for S in All do
    if S.Captured then
    begin
      S.InMemory := True;
      Ofs := (Ofs + 7) div 8 * 8;
      S.Ofs := Ofs;
      Inc(Ofs, S.Typ.Size);
      F := TSym.Create(skField, S.Name, S.Typ);
      F.Ofs := S.Ofs;
      Fields.Add(F);
    end;
  FHeap := NewLocal(T_I32);
  R.HeapOfs := FrameAlloc(4, 4);
  Get(FFp);
  I32(Ofs);
  I32(FieldsInfo(Fields));
  if R.Anon then Get(FLink) else I32(0);
  Rtl('_NewFrame');
  Tee(FHeap);
  StorePtr(R.HeapOfs);
end;

{ --- exception --- }

/// Yığına exception'ı koyup fırlatır
procedure TCodeGen.Throw(L: Integer);
begin
  FHasTag := True;
  Get(L);
  C.U8([$08, 0]);
end;

/// try bloğunun catch bölümü: nesne L'ye alınır, yığın ve ara sonuçlar toplanır
procedure TCodeGen.Catch(L, Mark, MemMark: Integer);
begin
  FHasTag := True;
  if FFrame = 0 then
    FrameAlloc(4, 4); // FFp geçerli olsun
  C.U8([$07, 0]);
  SetL(L);
  if FR.Async then Get(FSp) else Get(FFp);
  C.U8([$24, 0]);
  CleanHeld(Mark, MemMark);
end;

/// Target derinliğindeki bloğun sonuna atlar; arada finally varsa ona uğrar
procedure TCodeGen.Jump(Target: Integer);
var
  Ctx: TTryCtx;
  I: Integer;
begin
  if (FTrys.Count = 0) or (Target > FTrys.Peek.Depth) then
  begin
    Br(Target);
    Exit;
  end;
  Ctx := FTrys.Peek;
  I := Ctx.Jumps.IndexOf(Target);
  if I < 0 then
    I := Ctx.Jumps.Add(Target);
  I32(I + 1);
  SetL(Ctx.State);
  Br(Ctx.Depth);
end;

function TCodeGen.OpenTry(Waits: Boolean): TTryCtx;
begin
  Result := TTryCtx.Create;
  Result.Jumps := TList<Integer>.Create;
  Result.State := Temp(T_I32);
  if Waits then
  begin
    Get(FResume);
    Op($45);
    Open(IF_);
  end;
  I32(0);
  SetL(Result.State);
  if Waits then
    Close;
  Open(BLOCK);
  Result.Depth := FDepth;
  Open(TRY_);
  FTrys.Push(Result);
end;

procedure TCodeGen.CloseTry(Ctx: TTryCtx; Exc, Mark, MemMark: Integer);
begin
  FTrys.Pop;
  Catch(Exc, Mark, MemMark);
  Close;
  Close;
end;

/// finally bitti: exception varsa sürdürülür, yarım kalan Exit/Break tamamlanır
procedure TCodeGen.CloseJumps(Ctx: TTryCtx; Exc: Integer);
var
  I: Integer;
begin
  Get(Exc);
  Open(IF_);
  Throw(Exc);
  Close;
  for I := 0 to Ctx.Jumps.Count - 1 do
  begin
    Get(Ctx.State);
    I32(I + 1);
    Op($46);
    Open(IF_);
    Jump(Ctx.Jumps[I]);
    Close;
  end;
  Release(T_I32, Ctx.State);
  Ctx.Jumps.Free;
  Ctx.Free;
end;

procedure TCodeGen.TryFinally(S: TStmt);
var
  Ctx: TTryCtx;
  Exc, Mark, MemMark: Integer;
begin
  Exc := Temp(T_I32);
  Mark := FHeldUse.Count;
  MemMark := FMemUse.Count;
  if Within(S) then
  begin
    Resuming(
      procedure
      begin
        I32(0);
        SetL(Exc);
      end, True);
    Ctx := OpenTry(True);
    if Within(S.Body[1]) then
    begin
      // finally bölümünde beklenmişti: gövdeye girilmez
      Get(FResume);
      I32(FWait.Points(S.Body[1]).Lo);
      Op($4F); // i32.ge_u
      Br(Ctx.Depth, True);
    end;
  end
  else
  begin
    I32(0);
    SetL(Exc);
    Ctx := OpenTry;
  end;
  Stmt(S.Body[0]);
  CloseTry(Ctx, Exc, Mark, MemMark);
  Stmt(S.Body[1]);
  CloseJumps(Ctx, Exc);
  Release(T_I32, Exc);
end;

procedure TCodeGen.TryExcept(S: TStmt);
var
  Ctx: TTryCtx;
  Exc, Exc2, Prev, Mark, MemMark, Done_: Integer;
  H: THandler;
  P: TAwaits;
  Inside: Boolean; // except bölümünde bekleniyor
begin
  Inside := Within(S.Body[1]);
  for H in S.Handlers do
    Inside := Inside or Within(H.Body);
  Exc := Temp(T_I32);
  Exc2 := Temp(T_I32);
  Mark := FHeldUse.Count;
  MemMark := FMemUse.Count;
  Open(BLOCK);
  Done_ := FDepth;
  if Inside then
  begin
    Open(BLOCK);
    Get(FResume);
    if Within(S.Body[0]) then
      I32(FWait.Points(S.Body[0]).Hi)
    else
      I32(0);
    Op($4B); // i32.gt_u
    Br(FDepth, True);
  end;
  Open(TRY_);
  Stmt(S.Body[0]);
  Br(Done_);
  Catch(Exc, Mark, MemMark);
  Close;
  if Inside then
    Close;
  // except bölümü: bitince veya dışına çıkılınca nesne bırakılır
  I32(0);
  SetL(Exc2);
  Mark := FHeldUse.Count;
  MemMark := FMemUse.Count;
  Prev := Temp(T_I32);
  Get(Exc);
  Rtl('_EnterExcept');
  SetL(Prev);
  Ctx := OpenTry;
  FCaught.Push(Exc);
  FPrevs.Add(Prev);
  for H in S.Handlers do
  begin
    if Inside then
    begin
      Get(FResume);
      Open(IF_, T_I32);
      P := FWait.Points(H.Body);
      Get(FResume);
      I32(P.Lo);
      Op($4F);
      Get(FResume);
      I32(P.Hi);
      Op($4D);
      Op($71);
      Op(ELSE_);
    end;
    Get(Exc);
    I32(ClassAddr(H.Typ));
    Rtl('_IsClass');
    if Inside then
      Close;
    Open(IF_);
    if H.Sym <> nil then
      if H.Sym.InMemory then
      begin
        AddOfs(VarAddr(H.Sym));
        Get(Exc);
        StorePtr(0);
      end
      else
      begin
        Get(Exc);
        SetL(H.Sym.Local);
      end;
    Stmt(H.Body);
    Br(Ctx.Depth);
    Close;
  end;
  if S.Body[1] <> nil then
    Stmt(S.Body[1])
  else if S.Handlers <> nil then
  begin
    // Hiçbirine uymadı: olduğu gibi sürer
    Get(Exc);
    I32(0);
    SetL(Exc);
    C.U8([$08, 0]);
  end;
  FCaught.Pop;
  FPrevs.Delete(FPrevs.Count - 1);
  CloseTry(Ctx, Exc2, Mark, MemMark);
  Get(Exc);
  Get(Prev);
  Rtl('_LeaveExcept');
  CloseJumps(Ctx, Exc2);
  Close;
  Release(T_I32, Prev);
  Release(T_I32, Exc2);
  Release(T_I32, Exc);
end;

procedure TCodeGen.RaiseStmt(S: TStmt);
var
  R: TRoutine;
  L: Integer;
begin
  FHasTag := True;
  if S.A = nil then
  begin
    Get(FCaught.Peek);
    I32(0);
    SetL(FCaught.Peek);
    C.U8([$08, 0]);
    Exit;
  end;
  L := Temp(T_I32);
  Expr(S.A);
  SetL(L);
  NilCheck(L);
  Done;
  R := FParser.SysUtilsRoutine('_Raising');
  if R <> nil then
  begin
    Get(L);
    Op($10);
    C.U32(FuncIndex(R, S.Tok));
  end;
  Throw(L);
  Release(T_I32, L);
end;

/// Fonksiyondan exception çıkabilir mi (kuşkuda evet)
function TCodeGen.CanRaise(R: TRoutine): Boolean;
begin
  if R.Walked then
    Exit(R.Raises);
  R.Walked := True; // özyinelemede kuşku: evet
  if R.IsExternal then
    Exit(True);
  if FParser.IsRtl(R) and (R.Cls = nil) then
    R.Raises := MatchStr(R.Name, ['_DestroyObj', '_LeaveExcept', '_AsClass', '_ObjAsIntf', '_IntfAsIntf', '_IntfAsClass',
      '_AfterNew', '_NewObj', '_RangeChk'])
  else
  begin
    EnsureBody(R, FR.Tok); // gömülen fonksiyon .wasm'a girmeyebilir
    R.Raises := StmtRaises(R.Body);
  end;
  Result := R.Raises;
end;

function TCodeGen.Raises(E: TExpr): Boolean;
var
  A: TExpr;
begin
  if E = nil then
    Exit(False);
  Result := True;
  case E.Kind of
    ekNew, ekCallPtr, ekVmtOf: Exit;
    ekIntr:
      if E.Intr = inRunError then
        Exit;
    ekCall:
      if E.Virt or CanRaise(E.Routine) then
        Exit;
    ekRecNew:
      if CanRaise(E.Routine) then
        Exit;
    ekField:
      if (E.A.Typ.Kind = tyClass) and not IsSelf(E.A) then
        Exit;
    ekBin:
      if (E.Op in [opDivI, opMod]) and (E.B.Kind <> ekConst) then
        Exit;
    ekMethodRef, ekRefOf:
      if E.Virt then
        Exit;
  end;
  for A in E.Args do
    if Raises(A) then
      Exit;
  Result := Raises(E.A) or Raises(E.B);
end;

function TCodeGen.StmtRaises(S: TStmt): Boolean;
var
  X: TStmt;
  H: THandler;
begin
  if S = nil then
    Exit(False);
  Result := True;
  if S.Kind = stRaise then
    Exit;
  if Raises(S.A) or Raises(S.B) or Raises(S.C) then
    Exit;
  for X in S.Body do
    if StmtRaises(X) then
      Exit;
  for H in S.Handlers do
    if StmtRaises(H.Body) then
      Exit;
  Result := False;
end;

/// Hedefin yeri hesapla mı bulunuyor: değer ondan önce hesaplanmalı
function HasDynamic(E: TExpr): Boolean;
begin
  while E.Kind in [ekField, ekIndex] do
  begin
    if (E.Kind = ekIndex) and ((E.A.Typ.Kind in [tyDynArray, tyString, tyAnsi]) or (E.B.Kind <> ekConst)) or
       (E.Kind = ekField) and (E.A.Typ.Kind = tyClass) then
      Exit(True);
    E := E.A;
  end;
  Result := False;
end;

/// A'nın değeri ilk parametre olarak devredilir, dönen değer yerine konur
procedure TCodeGen.Modify(S: TStmt);
var
  I, L: Integer;
  Early: Boolean;
  T: TArray<Integer>;
begin
  // Parametre hesabı fonksiyon çağırıyorsa değişkeni o da değiştirebilir:
  // önce parametreler hesaplanır
  Early := False;
  for I := 1 to High(S.B.Args) do
    Early := Early or HasCall(S.B.Args[I]);
  if Early then
    for I := 1 to High(S.B.Args) do
    begin
      ExprSafe(S.B.Args[I], Copy(S.B.Args, I + 1));
      T := T + [Temp(T_I32)];
      SetL(T[I - 1]);
    end;
  L := 0;
  if IsWasmLocal(S.A) then
    Get(S.A.Sym.Local)
  else
  begin
    L := Temp(T_I32);
    AddOfs(Addr(S.A));
    Tee(L);
    Get(L);
    LoadPtr(0);
  end;
  for I := 1 to High(S.B.Args) do
    if Early then
    begin
      Get(T[I - 1]);
      Release(T_I32, T[I - 1]);
    end
    else
      Expr(S.B.Args[I]);
  Op($10);
  C.U32(FuncIndex(S.B.Routine, S.Tok));
  if IsWasmLocal(S.A) then
    SetL(S.A.Sym.Local)
  else
  begin
    StorePtr(0);
    Release(T_I32, L);
  end;
end;

procedure TCodeGen.Assign(Dest, Src: TExpr);
var
  O: Cardinal;
  L: Integer;
  T: TType;
  Parts: TArray<TExpr>;
begin
  T := Dest.Typ;
  // Delphi fonksiyondan dönen interface'i yalnızca yerel değişkene doğrudan yazar;
  // öbür hedeflerde sonuç gizli bir değişkende fonksiyon sonuna kadar yaşar
  if (T.Kind in [tyIntf, tyRef]) and Owned(Src) and (Src.Kind <> ekRefOf) and
     not ((Src.Routine <> nil) and Src.Routine.Name.StartsWith('_Var')) and // Variant'tan çeviri doğrudan yazar
     (not IsLocalVar(Dest) or (Src.Routine <> nil) and (Src.Routine.Name[1] = '_')) then
  begin
    Expr(Src);
    if IsWasmLocal(Dest) then
    begin
      AddRef(T);
      Get(Dest.Sym.Local);
      Release(T);
      SetL(Dest.Sym.Local);
      Exit;
    end;
    L := Temp(T_I32);
    SetL(L);
    AddOfs(Addr(Dest));
    Get(L);
    AddRef(T);
    AssignPtr(T);
    Release(T_I32, L);
    Exit;
  end;
  if T.IsHandle then
  begin
    if Appends(Dest, Src, Parts) then
    begin
      if IsWasmLocal(Dest) then
      begin
        Get(Dest.Sym.Local);
        ConcatMore(Parts, 1);
        SetL(Dest.Sym.Local);
      end
      else
      begin
        L := Temp(T_I32);
        AddOfs(Addr(Dest));
        Tee(L);
        Get(L);
        LoadPtr(0);
        ConcatMore(Parts, 1);
        StorePtr(0);
        Release(T_I32, L);
      end;
      Exit;
    end;
    if IsWasmLocal(Dest) then
    begin
      ExprOwned(Src);
      Get(Dest.Sym.Local);
      Release(T);
      SetL(Dest.Sym.Local);
      Exit;
    end;
    // Önce değer: hesaplarken hedefin bulunduğu dizi yer değiştirebilir
    L := Temp(T_I32);
    ExprOwned(Src);
    SetL(L);
    AddOfs(Addr(Dest));
    Get(L);
    AssignPtr(T);
    Release(T_I32, L);
    Exit;
  end;
  if IsWasmLocal(Dest) then
  begin
    Value(Src);
    SetL(Dest.Sym.Local);
    Exit;
  end;
  if T.IsManaged then
  begin
    L := Temp(T_I32);
    Expr(Src);
    SetL(L);
    AddOfs(Addr(Dest));
    Get(L);
    I32(TypeInfoAddr(T));
    // Fonksiyon sonucu geçici bir yerdedir: kopyalanmaz, taşınır. Yoksa içindeki
    // interface fonksiyonun sonuna kadar yaşardı
    if (Src.Kind in [ekCall, ekCallPtr]) and (not T.HasIntf or IsLocalVar(Dest) or
       (Src.Routine <> nil) and Src.Routine.Name.StartsWith('_Var')) then
      Rtl('_MoveManaged')
    else
      Rtl('_CopyManaged');
    Release(T_I32, L);
    Exit;
  end;
  if T.IsScalar and HasCall(Src) and HasDynamic(Dest) then
  begin
    L := Temp(WT(T));
    Value(Src);
    SetL(L);
    O := Addr(Dest);
    Get(L);
    Store(T, O);
    Release(WT(T), L);
    Exit;
  end;
  O := Addr(Dest);
  if Dest.Typ.IsScalar then
  begin
    Value(Src);
    Store(Dest.Typ, O);
    Exit;
  end;
  AddOfs(O);
  if Src.Kind = ekZero then
  begin
    I32(0);
    I32(T.Size);
    C.U8([$FC, 11, 0]);
    Exit;
  end;
  Expr(Src);
  CopyMem(Dest.Typ.Size);
end;

/// Gömülmüş çağrı. Gövdesindeki deyimler, çağıran deyimin tuttuğu ara sonuçları
/// bırakmamalıdır; parametreler ise o deyimin sonuna kadar yaşamalıdır
procedure TCodeGen.Seq(const B: TArray<TStmt>);
var
  S: TStmt;
  H, M: TArray<TPair<Integer, TType>>;
begin
  for S in B do
    if S.Kind = stBind then
      Bind(S)
    else
    begin
      H := FHeld.ToArray;
      M := FHeldMem.ToArray;
      FHeld.Clear;
      FHeldMem.Clear;
      Stmt(S);
      FHeld.Clear;
      FHeldMem.Clear;
      FHeld.AddRange(H);
      FHeldMem.AddRange(M);
    end;
end;

procedure TCodeGen.Bind(S: TStmt);
var
  V: TSym;
  L: Integer;
begin
  V := S.A.Sym;
  if V.IsRef then
  begin
    AddOfs(Addr(S.B));
    SetL(V.Local);
    Exit;
  end;
  if S.Hold and not Owned(S.B) and not (S.B.Kind in [ekConst, ekZero]) then
  begin
    ExprOwned(S.B);
    Hold(S.B.Typ);
  end
  else
    Value(S.B);
  if IsWasmLocal(S.A) then
  begin
    SetL(V.Local);
    if S.Check then
      NilCheck(V.Local);
    Exit;
  end;
  L := Temp(WT(V.Typ));
  SetL(L);
  if S.Check then
    NilCheck(L);
  AddOfs(VarAddr(V));
  Get(L);
  Store(V.Typ, 0);
  Release(WT(V.Typ), L);
end;

{ --- deyimler --- }

/// İçinde etiket varsa: loop { br_table durum } ; parçalar sırayla iç içe blokların
/// ardına dizilir, goto durumu yazıp döngünün başına döner
procedure TCodeGen.Block_(S: TStmt);
var
  X: TStmt;
  N, State, I, Base: Integer;
  W: TArray<TStmt>;
begin
  W := [];
  for X in S.Body do
    if Within(X) then
      W := W + [X];
  if W <> nil then
  begin
    // Dönülecek nokta hangi deyimdeyse ona atlanır
    for X in W do
      Open(BLOCK);
    Base := FDepth;
    Resuming(
      procedure
      var
        I: Integer;
      begin
        for I := 0 to High(W) do
        begin
          UpTo(FWait.Points(W[I]).Hi);
          Br(Base - I, True);
        end;
      end);
    I := 0;
    for X in S.Body do
    begin
      if (I < Length(W)) and (X = W[I]) then
      begin
        Close;
        Inc(I);
      end;
      Stmt(X);
    end;
    Exit;
  end;
  N := 0;
  for X in S.Body do
    if (X <> nil) and (X.Kind = stLabel) then
      Inc(N);
  if N = 0 then
  begin
    for X in S.Body do
      Stmt(X);
    Exit;
  end;
  State := Temp(T_I32);
  I32(0);
  SetL(State);
  Open(LOOP);
  I := 0;
  for X in S.Body do
    if (X <> nil) and (X.Kind = stLabel) then
    begin
      Inc(I);
      X.Lab.Loop := FDepth;
      X.Lab.State := State;
      X.Lab.Index := I;
    end;
  for I := 0 to N do
    Open(BLOCK);
  Get(State);
  C.U8($0E);
  C.U32(N);
  for I := 0 to N do
    C.U32(I);
  Close;
  for X in S.Body do
    if (X <> nil) and (X.Kind = stLabel) then
      Close
    else
      Stmt(X);
  Close;
  for X in S.Body do
    if (X <> nil) and (X.Kind = stLabel) then
      X.Lab.Loop := 0;
  Release(T_I32, State);
end;

procedure TCodeGen.Stmt(S: TStmt);
var
  D: Integer;
begin
  if S = nil then
    Exit;
  if FR.Async and FWait.IsAwait(S) then
  begin
    if Debug and (S.Tok.FileName <> '') then
      C.Mark(S.Tok);
    AwaitStmt(S);
    Exit;
  end;
  if Debug and not (S.Kind in [stBlock, stSeq, stBind, stScope, stLeave, stLabel, stTryFinally, stTryExcept]) and (S.Tok.FileName <> '') then
    C.Mark(S.Tok);
  case S.Kind of
    stSeq:
      begin
        Seq(S.Body);
        Done;
      end;
    stBind: Bind(S);
    stScope:
      if S.Lab = nil then
        Stmt(S.Body[0])
      else
      begin
        Open(BLOCK);
        S.Lab.Loop := FDepth;
        Stmt(S.Body[0]);
        Close;
      end;
    stLeave: Jump(S.Lab.Loop);
    stTryFinally: TryFinally(S);
    stTryExcept: TryExcept(S);
    stRaise: RaiseStmt(S);
    stBlock: Block_(S);
    stLabel: ;
    stGoto:
      begin
        if S.Lab.Loop = 0 then
          raise ECompile.CreateAt(S.Tok.FileName, S.Tok.Line, S.Tok.Col,
            Format(IfThen(S.Lab.Placed, 'label "%s" is inside another begin/end, loop or branch; goto cannot jump there',
              'label "%s" is declared but never placed'), [S.Lab.Name]));
        I32(S.Lab.Index);
        SetL(S.Lab.State);
        Jump(S.Lab.Loop);
      end;
    stAssign:
      begin
        Assign(S.A, S.B);
        Done;
      end;
    stModify:
      begin
        Modify(S);
        Done;
      end;
    stMove, stFill:
      begin
        if FParser.IsRtl(FR) then
        begin
          // Çalışma zamanının kendisi: doğrudan bellek komutu
          if S.Kind = stMove then
          begin
            Expr(S.B);
            Expr(S.A);
            Expr(S.C);
            C.U8([$FC, 10, 0, 0]);
          end
          else
          begin
            Expr(S.A);
            Expr(S.C);
            Expr(S.B);
            C.U8([$FC, 11, 0]);
          end;
        end
        else
        begin
          Expr(S.A);
          Expr(S.B);
          Expr(S.C);
          if S.Kind = stMove then Rtl('_Move') else Rtl('_FillChar');
        end;
        Done;
      end;
    stCall:
      begin
        Expr(S.A);
        if S.A.Typ.Kind <> tyVoid then
          Op($1A);
        Done;
      end;
    stIf:
      begin
        if IsLogic(S.A) and not Within(S) then
        begin
          Open(BLOCK);
          D := FDepth;
          if S.Body[1] <> nil then
            Open(BLOCK);
          Branch(S.A, FDepth, False);
          Stmt(S.Body[0]);
          if S.Body[1] <> nil then
          begin
            Br(D);
            Close;
            Stmt(S.Body[1]);
          end;
          Close;
          Exit;
        end;
        if Within(S) then
        begin
          // Dönüşte koşul yeniden hesaplanmaz
          Get(FResume);
          Open(IF_, T_I32);
          UpTo(FWait.Points(S.Body[0]).Hi);
          Op(ELSE_);
        end;
        Expr(S.A);
        Done;
        if Within(S) then
          Close;
        Open(IF_);
        Stmt(S.Body[0]);
        if S.Body[1] <> nil then
        begin
          Op(ELSE_);
          Stmt(S.Body[1]);
        end;
        Close;
      end;
    stWhile:
      begin
        Open(BLOCK);
        FBreak.Push(FDepth);
        Open(LOOP);
        FContinue.Push(FDepth);
        if Within(S) then
          Resuming(
            procedure
            begin
              Branch(S.A, FBreak.Peek, False);
            end, True)
        else
          Branch(S.A, FBreak.Peek, False);
        Stmt(S.Body[0]);
        Br(FContinue.Peek);
        Close;
        Close;
        FBreak.Pop;
        FContinue.Pop;
      end;
    stRepeat:
      begin
        Open(BLOCK);
        FBreak.Push(FDepth);
        Open(LOOP);
        D := FDepth;
        Open(BLOCK);
        FContinue.Push(FDepth);
        if Length(S.Body) > 1 then
          if Within(S.Body[0]) then
          begin
            Get(FResume);
            I32(FWait.Points(S.Body[0]).Hi);
            Op($4B);
            Br(FDepth, True);
          end
          else
          begin
            Get(FResume);
            Br(FDepth, True);
          end;
        Stmt(S.Body[0]);
        Close;
        if Length(S.Body) > 1 then
          Stmt(S.Body[1]); // koşulda beklenenler (WC.Async)
        if Debug then
          C.Mark(S.A.Tok);
        Branch(S.A, D, False);
        Close;
        Close;
        FBreak.Pop;
        FContinue.Pop;
      end;
    stFor: ForStmt(S);
    stCase: CaseStmt(S);
    stInc:
      begin
        IncStmt(S);
        Done;
      end;
    stTrap: Op(0);
    stBreak: Jump(FBreak.Peek);
    stContinue: Jump(FContinue.Peek);
    stExit:
      begin
        if S.A <> nil then
        begin
          Assign(S.A, S.B);
          Done;
        end;
        Jump(FExit);
      end;
  end;
end;

procedure TCodeGen.ForStmt(S: TStmt);
const
  PAST: array[Boolean] of TOp = (opGT, opLT);
var
  V: TExpr;
  W: Byte;
  Lim, L: Integer;
  O: Cardinal;
begin
  V := S.A;
  W := WT(V.Typ);
  Lim := -1;
  Open(BLOCK);
  FBreak.Push(FDepth);
  if Within(S) then
  begin
    // Dönüşte sınırlar yeniden hesaplanmaz
    Lim := Temp(W);
    Get(FResume);
    Op($45);
    Open(IF_);
  end;
  Assign(V, S.B);
  if Lim < 0 then
    Lim := Temp(W);
  Expr(S.C);
  Done;
  SetL(Lim);
  // başlangıç sınırı geçmişse hiç girilmez
  Expr(V);
  Get(Lim);
  Compare(PAST[S.Down], W, not V.Typ.Signed);
  Br(FBreak.Peek, True);
  if Within(S) then
    Close;
  Open(LOOP);
  L := FDepth;
  Open(BLOCK);
  FContinue.Push(FDepth);
  Stmt(S.Body[0]);
  Close;
  if Debug then
    C.Mark(S.Tok);
  // Önce sınır denetlenir ki en büyük değerde taşma olmasın
  Expr(V);
  Get(Lim);
  Compare(opEQ, W, False);
  // Delphi'deki gibi değişken çıkışta sınırın bir ötesindedir
  O := 0;
  if not IsWasmLocal(V) then
    O := Addr(V);
  Expr(V);
  if W = T_I64 then
    C.U8([$42, 1, $7C + Ord(S.Down)])
  else
    C.U8([$41, 1, $6A + Ord(S.Down)]);
  if IsWasmLocal(V) then
    SetL(V.Sym.Local)
  else
    Store(V.Typ, O);
  Br(FBreak.Peek, True);
  Br(L);
  Close;
  Close;
  FBreak.Pop;
  FContinue.Pop;
  Release(W, Lim);
end;

procedure TCodeGen.CaseStmt(S: TStmt);
var
  W: Byte;
  Sel, I, Branches, Base: Integer;
  R: TCaseRange;
  U: Boolean;

  procedure PushConst(V: Int64);
  begin
    if W = T_I64 then
    begin
      Op($42);
      C.S64(V);
    end
    else
      I32(Integer(Cardinal(V and $FFFFFFFF)));
  end;

begin
  W := WT(S.A.Typ);
  U := not S.A.Typ.Signed;
  Sel := Temp(W);
  if Within(S) then
    Resuming(
      procedure
      begin
        Expr(S.A);
        Done;
        SetL(Sel);
      end, True)
  else
  begin
    Expr(S.A);
    Done;
    SetL(Sel);
  end;
  Branches := Length(S.Body);
  // En dış blok case'in sonu; içteki her blok bir dalın başı
  Open(BLOCK);
  Base := FDepth;
  for I := 1 to Branches do
    Open(BLOCK);
  if Within(S) then
    Resuming(
      procedure
      var
        I: Integer;
      begin
        for I := 0 to Branches - 1 do
          if Within(S.Body[I]) then
          begin
            UpTo(FWait.Points(S.Body[I]).Hi);
            Br(Base + Branches - I, True);
          end;
      end);
  for R in S.Ranges do
  begin
    Get(Sel);
    PushConst(R.Lo);
    if R.Lo = R.Hi then
      Compare(opEQ, W, U)
    else
    begin
      Compare(opGE, W, U);
      Get(Sel);
      PushConst(R.Hi);
      Compare(opLE, W, U);
      Op($71);
    end;
    Br(Base + Branches - R.Branch, True);
  end;
  Br(Base + 1); // else dalı
  Release(W, Sel);
  for I := 0 to Branches - 1 do
  begin
    Close;
    Stmt(S.Body[I]);
    if I < Branches - 1 then
      Br(Base);
  end;
  Close;
end;

procedure TCodeGen.IncStmt(S: TStmt);
var
  T: TType;
  A, L: Integer;
  O: Cardinal;

  procedure Change;
  begin
    if L >= 0 then
    begin
      Get(L);
      Release(WT(S.B.Typ), L);
    end
    else
      Expr(S.B);
    if T.Is64 then
      Op($7C + Ord(S.Down))
    else
    begin
      Op($6A + Ord(S.Down));
      Normalize(T);
    end;
  end;

begin
  T := S.A.Typ;
  L := -1;
  if HasCall(S.B) then
  begin
    // Çağrılan fonksiyon değişkeni değiştirebilir: önce o (Delphi de böyle)
    Value(S.B);
    L := Temp(WT(S.B.Typ));
    SetL(L);
  end;
  if IsWasmLocal(S.A) then
  begin
    Expr(S.A);
    Change;
    SetL(S.A.Sym.Local);
    Exit;
  end;
  // Adres bir kez hesaplanır
  A := Temp(T_I32);
  O := Addr(S.A);
  Tee(A);
  Get(A);
  Load(T, O);
  Change;
  Store(T, O);
  Release(T_I32, A);
end;

{ --- fonksiyonlar --- }

/// Değişkenlere yer verir; parametreleri gerekiyorsa çerçeveye taşır.
procedure TCodeGen.Prologue(R: TRoutine);
var
  S: TSym;
begin
  // 0. konum iç içe fonksiyonlar için dış çerçevenin adresidir
  if (R.Level > 0) and R.HasNested then
  begin
    FrameAlloc(4, 4);
    Get(FFp);
    Get(FLink);
    StorePtr(0);
  end;
  if R.HeapFrame then
    HeapFrame(R);
  for S in R.Params do
    if S.IsRef then
    begin
      if S.InMemory then
      begin
        // İç fonksiyon da kullanıyor: adresin kendisi çerçevede durur
        S.Ofs := FrameAlloc(4, 4);
        Get(FFp);
        Get(S.Local);
        StorePtr(S.Ofs);
      end;
    end
    else if not S.Typ.IsScalar then
    begin
      // Değerle geçen kayıt: çağıranınki bozulmasın diye kopyalanır
      S.InMemory := True;
      if S.Captured then
        Get(FHeap)
      else
      begin
        S.Ofs := FrameAlloc(S.Typ.Size, 8);
        Get(FFp);
      end;
      AddOfs(S.Ofs);
      Get(S.Local);
      CopyMem(S.Typ.Size);
      if S.Typ.IsManaged then
      begin
        AddOfs(VarAddr(S));
        I32(TypeInfoAddr(S.Typ));
        Rtl('_AddRefAll');
      end;
    end
    else
    begin
      // Değeri sonradan değişse de çağıranınki yaşamalı. const ödünç alınır.
      if S.Typ.IsHandle and (S.Mode = pmValue) then
      begin
        Get(S.Local);
        AddRef(S.Typ);
        SetL(S.Local);
      end;
      if R.Exported and ((S.Typ.Kind = tyBool) or (S.Typ.IsOrdinal and (S.Typ.Size < 4))) then
      begin
        // JavaScript'ten gelen değer türün sınırlarına indirilir
        Get(S.Local);
        if S.Typ.Kind = tyBool then C.U8([$45, $45]) else Normalize(S.Typ);
        SetL(S.Local);
      end;
      if S.Captured then
      begin
        Get(FHeap);
        Get(S.Local);
        Store(S.Typ, S.Ofs);
      end
      else if S.InMemory then
      begin
        S.Ofs := FrameAlloc(S.Typ.Size, 8);
        Get(FFp);
        Get(S.Local);
        Store(S.Typ, S.Ofs);
      end;
    end;
  // out parametreler boş başlar. Değer parametreleri payını aldıktan sonra,
  // çünkü aynı değişken ikisine birden verilmiş olabilir
  for S in R.Params do
    if (S.Mode = pmOut) and S.Typ.IsManaged and (S.Typ.Kind <> tyOpenArray) then
    begin
      Get(S.Local);
      I32(TypeInfoAddr(S.Typ));
      Rtl('_Finalize');
    end;
  if R.ResultSym <> nil then
    if not R.ResultType.IsScalar then
    begin
      if R.Async then
      begin
        R.ResultSym.Local := NewLocal(T_I32);
        FrameAddr(AS_RESULT);
        SetL(R.ResultSym.Local);
      end;
      if R.ResultSym.InMemory then
      begin
        R.ResultSym.Ofs := FrameAlloc(4, 4);
        Get(FFp);
        Get(R.ResultSym.Local);
        StorePtr(R.ResultSym.Ofs);
      end;
    end
    else if R.ResultSym.InMemory then
    begin
      R.ResultSym.Ofs := FrameAlloc(R.ResultType.Size, 8);
      if R.ResultType.IsHandle then
        FZero.Add(TPair<Integer, Integer>.Create(R.ResultSym.Ofs, 4));
    end
    else
      R.ResultSym.Local := NewLocal(WT(R.ResultType));
  for S in R.Locals do
    if S.Captured then
      S.InMemory := True // paylaşılan blokta
    else if S.Split then
      Continue
    else if S.InMemory or not S.Typ.IsScalar then
    begin
      S.InMemory := True;
      S.Ofs := FrameAlloc(S.Typ.Size, 8);
      if S.Typ.IsManaged then
        FZero.Add(TPair<Integer, Integer>.Create(S.Ofs, S.Typ.Size));
    end
    else
      S.Local := NewLocal(WT(S.Typ));
  // Gömmenin yerelleri sayaçta pay tutmaz: çıkışta bırakılacak bir şeyleri yoktur
  for S in R.Extra do
    if S.Split then
      Continue
    else if S.IsRef then
      S.Local := NewLocal(T_I32)
    else if S.InMemory or not S.Typ.IsScalar then
    begin
      S.InMemory := True;
      S.Ofs := FrameAlloc(S.Typ.Size, 8);
    end
    else
      S.Local := NewLocal(WT(S.Typ));
end;

/// Çıkışta yerel değişkenlerin ve değer parametrelerinin payları bırakılır
procedure TCodeGen.Epilogue(R: TRoutine);

  procedure Drop(S: TSym);
  begin
    if not S.Typ.IsManaged or S.Captured then
      Exit;
    if not S.Typ.IsHandle then
    begin
      FrameAddr(S.Ofs);
      I32(TypeInfoAddr(S.Typ));
      Rtl('_Finalize');
      Exit;
    end;
    if S.InMemory then
    begin
      Get(FFp);
      LoadPtr(S.Ofs);
    end
    else
      Get(S.Local);
    Release(S.Typ);
  end;

var
  S: TSym;
  I: Integer;
begin
  // Delphi'deki sıra: ara sonuçlar ve yereller sondan başa, sonra parametreler
  for I := FKeepMem.Count - 1 downto 0 do
  begin
    FrameAddr(FKeepMem[I].Key);
    I32(TypeInfoAddr(FKeepMem[I].Value));
    Rtl('_Finalize');
  end;
  for I := FKeep.Count - 1 downto 0 do
  begin
    Get(FKeep[I].Key);
    Release(FKeep[I].Value);
  end;
  for I := R.Locals.Count - 1 downto 0 do
    Drop(R.Locals[I]);
  for S in R.Params do
    if not S.IsRef and (S.Mode = pmValue) then
      Drop(S);
  if R.HeapFrame then
  begin
    Get(FHeap);
    Rtl('_FrameRelease');
  end;
end;

/// Fonksiyonun sonu: kullanıcı orada Result'a bakabilsin
procedure TCodeGen.MarkEnd(R: TRoutine);
var
  T: TToken;
begin
  if not Debug or (R.Body = nil) or (R.Body.EndLine = 0) then
    Exit;
  T := R.Body.Tok;
  T.Line := R.Body.EndLine;
  T.Col := R.Body.EndCol;
  C.Mark(T);
  Op($01); // nop: end satırında durulabilsin
end;

/// Değişkenin hata ayıklayıcıya bildirilen yeri; VarAddr ile aynı kurallar
function TCodeGen.VarPlace(S: TSym; out V: TVarPlace): Boolean;
var
  R: TRoutine;
  Anon: Boolean;
begin
  V := Default(TVarPlace);
  V.Sym := S;
  V.High := -1;
  if S.Split or (S.Typ = nil) or S.Name.Contains('$') or (S.Name = '') then
    Exit(False);
  if S.Owner = FR then
  begin
    if S.Captured then
    begin
      V.Local := FHeap;
      V.Path := [S.Ofs];
    end
    else if S.InMemory then
    begin
      V.Local := FFp;
      V.Path := [S.Ofs];
      if S.IsRef or (S = FR.ResultSym) and not S.Typ.IsScalar then
        V.Path := V.Path + [0];
    end
    else
    begin
      V.Local := S.Local;
      if S.IsRef or not S.Typ.IsScalar then
        V.Path := [0];
    end;
    if (S.Typ.Kind = tyOpenArray) and (S.HighSym <> nil) then
    begin
      if S.HighSym.InMemory or S.HighSym.Captured then
        Exit(False);
      V.High := S.HighSym.Local;
    end;
    Exit(True);
  end;
  // Dıştaki fonksiyonun değişkeni: yalnızca içtekinin de ulaşabildikleri
  if (S.Typ.Kind = tyOpenArray) or not (S.Captured or S.InMemory) then
    Exit(False);
  V.Local := FLink;
  Anon := FR.Anon;
  R := FR.Parent;
  while (R <> nil) and (R <> S.Owner) do
  begin
    V.Path := V.Path + [0];
    Inc(V.Level);
    Anon := R.Anon;
    R := R.Parent;
  end;
  Inc(V.Level);
  if (R = nil) or Anon and not S.Captured then
    Exit(False);
  if S.Captured and not Anon then
    V.Path := V.Path + [R.HeapOfs];
  V.Path := V.Path + [S.Ofs];
  if not S.Captured and (S.IsRef or (S = R.ResultSym) and not S.Typ.IsScalar) then
    V.Path := V.Path + [0];
  Result := True;
end;

procedure TCodeGen.AddBody(R: TRoutine; B: TBuf);
var
  D: TFuncDebug;
  S: TSym;
  Outer: TRoutine;

  procedure Place(S: TSym);
  var
    V: TVarPlace;
  begin
    if (S <> nil) and VarPlace(S, V) then
      D.Vars := D.Vars + [V];
  end;

  procedure Name(S: TSym);
  var
    X: TPair<Integer, string>;
  begin
    if S.InMemory or S.Split or S.Name.StartsWith('$') then
      Exit;
    for X in D.Locals do
      if X.Key = S.Local then
        Exit;
    D.Locals := D.Locals + [TPair<Integer, string>.Create(S.Local, S.Name)];
  end;

begin
  if Debug then
  begin
    D := Default(TFuncDebug);
    D.Marks := B.FMarks;
    D.At := R.Tok;
    if R.Body <> nil then
      D.At := R.Body.Tok;
    for S in R.Params do
      Name(S);
    if R.ResultSym <> nil then
      Name(R.ResultSym);
    for S in R.Locals do
      Name(S);
    if (R = FR) and (R.Body <> nil) then
    begin
      D.Routine := R;
      Outer := R;
      while Outer <> nil do
      begin
        for S in Outer.Params do
          Place(S);
        Place(Outer.ResultSym);
        for S in Outer.Locals do
          Place(S);
        Outer := Outer.Parent;
      end;
    end;
    FDebug.Add(FBodies.Count, D);
  end;
  FBodies.Add(B.ToBytes);
end;

/// Ad bölümü: hata ayıklarken fonksiyonlar ve yalın değişkenler adıyla görünür
function TCodeGen.DebugName(R: TRoutine): string;
begin
  Result := R.Name;
  if R.Cls <> nil then
    Result := R.Cls.Title + '.' + Result;
end;

procedure TCodeGen.WriteNames(M: TBuf);
var
  S, P: TBuf;
  I, N: Integer;
  D: TFuncDebug;
  X: TPair<Integer, string>;
  Keys: TArray<Integer>;
  R: TRoutine;
begin
  S := TBuf.Create;
  S.Str('name');
  P := TBuf.Create;
  P.U32(FImports.Count + FQueue.Count);
  for I := 0 to FImports.Count + FQueue.Count - 1 do
  begin
    if I < FImports.Count then
      R := FImports[I]
    else
      R := FQueue[I - FImports.Count];
    P.U32(I);
    P.Str(DebugName(R));
  end;
  S.Section(1, P);
  P := TBuf.Create;
  Keys := FDebug.Keys.ToArray;
  TArray.Sort<Integer>(Keys);
  P.U32(Length(Keys));
  for I in Keys do
  begin
    D := FDebug[I];
    TArray.Sort<TPair<Integer, string>>(D.Locals, TComparer<TPair<Integer, string>>.Construct(
      function(const A, B: TPair<Integer, string>): Integer
      begin
        Result := A.Key - B.Key;
      end));
    P.U32(FImports.Count + I);
    N := Length(D.Locals);
    P.U32(N);
    for X in D.Locals do
    begin
      P.U32(X.Key);
      P.Str(X.Value);
    end;
  end;
  S.Section(2, P);
  M.Section(0, S);
end;

/// Starts: gövdelerin dosyadaki yerleri; Code: dosyanın kod bölümünün sonuna kadarı
procedure TCodeGen.WriteSourceMap(M: TBuf; const Starts: TArray<Integer>; Base: Integer; const Code: TBytes);
var
  Info: TDebugInfo;
  U: TUnitFile;
  Ready: Integer;
  Name: string;
  Map: TSourceMap;
  I: Integer;
  D: TFuncDebug;
  X: TMark;
  S: TBuf;
begin
  Map := TSourceMap.Create(FParser.MainFile, DebugFolder, [FParser.Options.LibDir] + FParser.Options.DelphiSource);
  Info := TDebugInfo.Create(FClassAddr, FParser.UnitSym);
  try
    for U in FParser.UserUnits do
      Info.AddUnit(U);
    for I := 0 to High(Starts) do
    begin
      Name := '(start)';
      if I < FQueue.Count then
        Name := DebugName(FQueue[I]);
      if not FDebug.TryGetValue(I, D) or not Map.IsUser(D.At.FileName) then
      begin
        Map.Mark(Starts[I], '', 1, 1);
        Info.AddLib(Name, Starts[I], Starts[I] + Length(FBodies[I]));
      end
      else
      begin
        Map.Mark(Starts[I], D.At.FileName, D.At.Line, D.At.Col);
        for X in D.Marks do
          Map.Mark(Starts[I] + X.Ofs, X.FileName, X.Line, X.Col);
        if D.Routine <> nil then
        begin
          // İlk deyimden önce çerçeve henüz kurulmamıştır
          Ready := Length(FBodies[I]);
          if D.Marks <> nil then
            Ready := D.Marks[0].Ofs;
          Info.AddFunc(D.Routine, Name, Starts[I], Starts[I] + Length(FBodies[I]), Starts[I] + Ready, D.Vars);
        end
        else
          Info.AddLib(Name, Starts[I], Starts[I] + Length(FBodies[I]));
      end;
    end;
    Map.Info := Info.Json(Base, Code);
    S := TBuf.Create;
    S.Str('sourceMappingURL');
    S.Str(Map.Url);
    M.Section(0, S);
  finally
    Info.Free;
    Map.Free;
  end;
end;

procedure TCodeGen.Routine(R: TRoutine);
var
  S: TSym;
  N, I, Exc: Integer;
  Body, Full, Start, Final: TBuf;
  Z: TPair<Integer, Integer>;
  Guard: Boolean;
begin
  FR := R;
  FLocals.Clear;
  FFree.Clear;
  FHeld.Clear;
  FHeldFree.Clear;
  FHeldMem.Clear;
  FZero.Clear;
  FHeldUse.Clear;
  FMemUse.Clear;
  FKeep.Clear;
  FKeepMem.Clear;
  if R.NewOf <> nil then
  begin
    EmitNew(R);
    Exit;
  end;
  if R.ThunkOf <> nil then
  begin
    EmitThunk(R);
    Exit;
  end;
  if R.StartOf <> nil then
  begin
    EmitStart(R);
    Exit;
  end;
  FFrame := 0;
  FDepth := 0;
  FLink := 0;
  FExit := 1;
  FPrevs.Clear;
  if R.Async then
  begin
    // 0. parametre blok; kendi parametreleri de saklanan yerellerdir
    FParamCount := 1;
    if R.Level > 0 then
      FLink := NewLocal(T_I32);
    for S in R.Params do
      if S.IsRef then
        S.Local := NewLocal(T_I32)
      else
        S.Local := NewLocal(WT(S.Typ));
    FFp := 0;
    FResume := NewLocal(T_I32);
    FSp := NewLocal(T_I32);
    FFrame := AS_RESULT;
    if R.ResultType <> nil then
      FrameAlloc(R.ResultType.Size, 8);
    FWait.Lower(R);
    FOpt.Run(R);
    FWait.Number(R.Opt);
    Start := TBuf.Create;
    C := Start;
    Prologue(R);
    Body := TBuf.Create;
    C := Body;
    FDepth := 2; // beklemeye çıkış bloğu ve try (AsyncRoutine)
    Open(BLOCK);
    FExit := FDepth;
    Stmt(R.Opt);
    Close;
    MarkEnd(R);
    AsyncRoutine(R, Start, Body);
    Start.Free;
    Body.Free;
    Exit;
  end;
  N := Ord(R.Level > 0);
  for S in R.Params do
  begin
    S.Local := N;
    Inc(N);
  end;
  if (R.ResultType <> nil) and not R.ResultType.IsScalar then
  begin
    R.ResultSym.Local := N;
    Inc(N);
  end;
  FParamCount := N;
  FFp := NewLocal(T_I32);

  FOpt.Run(R);
  Start := TBuf.Create;
  C := Start;
  Prologue(R);
  Body := TBuf.Create;
  C := Body;
  Open(BLOCK); // Exit buraya çıkar
  Stmt(R.Opt);
  Close;
  MarkEnd(R);
  // Exception gelirse de yereller bırakılmalı: gövde try içine alınır
  Guard := (FHeldUse.Count > 0) or (FMemUse.Count > 0) or (FKeep.Count > 0) or R.HeapFrame or
    (R.ResultType <> nil) and R.ResultType.IsHandle;
  for S in R.Params do
    Guard := Guard or not S.IsRef and (S.Mode = pmValue) and S.Typ.IsManaged;
  for S in R.Locals do
    Guard := Guard or S.Typ.IsManaged;
  Guard := Guard and CanRaise(R);
  Exc := 0;
  Final := TBuf.Create;
  C := Final;
  if Guard then
  begin
    Exc := NewLocal(T_I32);
    Inc(FDepth);
    Catch(Exc, 0, 0);
    Close;
  end;
  Epilogue(R);

  Full := TBuf.Create;
  C := Full;
  C.U32(FLocals.Count);
  for I := 0 to FLocals.Count - 1 do
    C.U8([1, FLocals[I]]);
  FFrame := (FFrame + 15) div 16 * 16;
  if FFrame > 0 then
  begin
    C.U8([$23, 0]);
    I32(FFrame);
    Op($6B);
    Tee(FFp);
    C.U8([$24, 0]);
  end;
  for Z in FZero do
  begin
    FrameAddr(Z.Key);
    I32(0);
    if Z.Value = 4 then
      StorePtr(0)
    else
    begin
      I32(Z.Value);
      C.U8([$FC, 11, 0]);
    end;
  end;
  C.Add(Start);
  if Guard then
    C.U8([TRY_, $40]);
  C.Add(Body);
  C.Add(Final);
  Start.Free;
  Final.Free;
  if FFrame > 0 then
  begin
    Get(FFp);
    I32(FFrame);
    Op($6A);
    C.U8([$24, 0]);
  end;
  if Guard then
  begin
    Get(Exc);
    Open(IF_);
    if (R.ResultType <> nil) and R.ResultType.IsHandle then
    begin
      if R.ResultSym.InMemory then
      begin
        Get(FFp);
        LoadPtr(R.ResultSym.Ofs);
      end
      else
        Get(R.ResultSym.Local);
      Release(R.ResultType);
    end;
    Throw(Exc);
    Close;
  end;
  if (R.ResultType <> nil) and R.ResultType.IsScalar then
    if R.ResultSym.InMemory then
    begin
      // Yığın geri verildi ama içeriği henüz değişmedi
      Get(FFp);
      Load(R.ResultType, R.ResultSym.Ofs);
      if WT(R.ResultType) = T_F32 then
        Op($B6);
    end
    else
      Get(R.ResultSym.Local);
  Op($0B);
  AddBody(R, Full);
  Full.Free;
  Body.Free;
end;

{ --- JavaScript'i bekleyen fonksiyonlar --- }

procedure TCodeGen.CantWait(const At: TToken; const What: string);
begin
  FParser.Fail(At, Format('%s waits for JavaScript (Wasm.Method.Async) and cannot be used here. %s. A function that ' +
    'waits can be exported, called directly, or given directly to a [JSImport] function',
    [IfThen(What.Contains('$'), 'This anonymous method', '"' + What + '"'), ASYNC_HELP]));
end;

/// Deyimin içinde bekleniyor mu
function TCodeGen.Within(S: TStmt): Boolean;
begin
  Result := FR.Async and (FWait.Points(S).Hi >= FWait.Points(S).Lo);
end;

/// Body yalnızca dönüşte (Fresh: yalnızca ilk geçişte) çalışır
procedure TCodeGen.Resuming(const Body: TProc; Fresh: Boolean);
begin
  Get(FResume);
  if Fresh then
    Op($45);
  Open(IF_);
  Body();
  Close;
end;

/// Dönülecek nokta en çok Point mi
procedure TCodeGen.UpTo(Point: Integer);
begin
  Get(FResume);
  I32(Point);
  Op($4D); // i32.le_u
end;

/// Çağrı bloğunu döndürür. Bitmemişse durum yazılıp fonksiyondan çıkılır; bitince
/// _AsyncResume gövdeyi yeniden çağırır ve deyimler FResume'a bakarak buraya gelir
procedure TCodeGen.AwaitStmt(S: TStmt);
var
  E, V: TExpr;
  T, P: TType;
  Aw, X, D: Integer;
begin
  if S.Kind = stCall then E := S.A else E := S.B;
  T := E.Routine.ResultType;
  Aw := Temp(T_I32);
  Open(BLOCK);
  D := FDepth;
  Get(FResume);
  Br(D, True);
  FAwait := E;
  Call(E);
  FAwait := nil;
  SetL(Aw);
  Get(Aw);
  LoadPtr(AS_DONE);
  Br(D, True);
  Get(Aw);
  Get(FFp);
  StorePtr(AS_PARENT);
  Get(FFp);
  I32(FWait.Points(S).Lo);
  StorePtr(AS_STATE);
  if FPrevs.Count > 0 then
  begin
    // Beklerken başka kod çalışır: ExceptObject eski haline döner
    I32(0);
    Get(FPrevs[0]);
    Rtl('_LeaveExcept');
  end;
  Br(1);
  Close;
  I32(0);
  SetL(FResume);
  X := Temp(T_I32);
  Get(Aw);
  LoadPtr(AS_EXC);
  Tee(X);
  Open(IF_);
  Get(Aw);
  Rtl('_Free');
  Throw(X);
  Close;
  if T <> nil then
  begin
    Get(Aw);
    AddOfs(AS_RESULT);
    SetL(X);
    if S.Kind = stAssign then
    begin
      P := TType.Create(tyPointer, '', 4);
      P.Elem := T;
      V := TExpr.Create;
      V.Kind := ekVar;
      V.Typ := P;
      V.Tok := S.Tok;
      V.Sym := TSym.Create(skVar, '$result', P);
      V.Sym.Owner := FR;
      V.Sym.Local := X;
      E := TExpr.Create;
      E.Kind := ekDeref;
      E.Typ := T;
      E.Tok := S.Tok;
      E.A := V;
      Assign(S.A, E);
    end;
    if T.IsManaged then
    begin
      Get(X);
      I32(TypeInfoAddr(T));
      Rtl('_Finalize');
    end;
  end;
  Get(Aw);
  Rtl('_Free');
  Release(T_I32, X);
  Release(T_I32, Aw);
  Done;
end;

/// Gövde: yerelleri bloktan alır, kaldığı yere gider; beklerken hepsini bloğa yazar
procedure TCodeGen.AsyncRoutine(R: TRoutine; Start, Body: TBuf);
var
  Final, Full: TBuf;
  I, Exc: Integer;

  procedure Local(I: Integer; Save: Boolean);
  const
    LOADS: array[T_F64 .. T_I32] of Byte = ($2B, $2A, $29, $28);
    STORES: array[T_F64 .. T_I32] of Byte = ($39, $38, $37, $36);
  var
    V: Byte;
  begin
    V := FLocals[I - FParamCount];
    Get(FFp);
    if Save then
    begin
      Get(I);
      Op(STORES[V]);
    end
    else
      Op(LOADS[V]);
    C.U32(0);
    C.U32(R.SaveOfs + I * 8);
    if not Save then
      SetL(I);
  end;

begin
  Final := TBuf.Create;
  C := Final;
  FDepth := 2;
  Exc := NewLocal(T_I32);
  Catch(Exc, 0, 0);
  Close;
  Epilogue(R);
  Get(Exc);
  Open(IF_);
  if R.ResultType <> nil then
    if not R.ResultType.IsScalar then
    begin
      if R.ResultType.IsManaged then
      begin
        FrameAddr(AS_RESULT);
        I32(TypeInfoAddr(R.ResultType));
        Rtl('_Finalize');
      end;
    end
    else if R.ResultType.IsHandle then
    begin
      if R.ResultSym.InMemory then
      begin
        Get(FFp);
        LoadPtr(R.ResultSym.Ofs);
      end
      else
        Get(R.ResultSym.Local);
      Release(R.ResultType);
    end;
  if (R.ResultType <> nil) and R.ResultType.IsScalar then
  begin
    Op(ELSE_);
    Get(FFp);
    if R.ResultSym.InMemory then
    begin
      Get(FFp);
      Load(R.ResultType, R.ResultSym.Ofs);
      if WT(R.ResultType) = T_F32 then
        Op($B6);
    end
    else
      Get(R.ResultSym.Local);
    Store(R.ResultType, AS_RESULT);
  end;
  Close;
  Get(FFp);
  Get(Exc);
  StorePtr(AS_EXC);
  Get(FFp);
  I32(1);
  StorePtr(AS_DONE);
  Op($0F);
  Close;

  R.SaveOfs := (FFrame + 7) div 8 * 8 - 8; // 0. yerel saklanmaz
  R.FrameSize := R.SaveOfs + (FParamCount + FLocals.Count) * 8;
  Full := TBuf.Create;
  C := Full;
  C.U32(FLocals.Count);
  for I := 0 to FLocals.Count - 1 do
    C.U8([1, FLocals[I]]);
  for I := FParamCount to FParamCount + FLocals.Count - 1 do
    Local(I, False);
  C.U8([$23, 0]);
  SetL(FSp);
  Get(FFp);
  LoadPtr(AS_STATE);
  Tee(FResume);
  Op($45);
  C.U8([IF_, $40]);
  C.Add(Start);
  Op($0B);
  C.U8([BLOCK, $40, TRY_, $40]);
  C.Add(Body);
  C.Add(Final);
  if Debug then
    C.Mark(Default(TToken)); // beklemeye çıkış: adımlarken görünmez
  for I := FParamCount to FParamCount + FLocals.Count - 1 do
    Local(I, True);
  Op($0B);
  AddBody(R, Full);
  Full.Free;
  Final.Free;
end;

/// Fonksiyonun çağrılan yanı. Gövde sıraya önce girer: boyu burada bilinmelidir
function TCodeGen.StarterOf(R: TRoutine): TRoutine;
var
  A: string;
  P: TSym;
begin
  if R.Starter = nil then
  begin
    FuncIndex(R, R.Tok);
    A := '';
    if R.Level > 0 then
      A := Char(T_I32);
    for P in R.Params do
      if P.IsRef then
        A := A + Char(T_I32)
      else
        A := A + Char(WT(P.Typ));
    R.Starter := TRoutine.Create('start$' + R.Name, R.UnitFile);
    R.Starter.Tok := R.Tok;
    R.Starter.StartOf := R;
    R.Starter.Parsed := True;
    R.Starter.SaveOfs := TypeIndex(A, Char(T_I32));
  end;
  Result := R.Starter;
end;

/// JavaScript'e verilen bekleyen fonksiyonun tablo numarası
function TCodeGen.AsyncTable(R: TRoutine): Integer;
begin
  Result := TableIndex(StarterOf(R));
end;

procedure TCodeGen.EmitStart(R: TRoutine);
const
  STORES: array[T_F64 .. T_I32] of Byte = ($39, $38, $37, $36);
var
  Sig: string;
  I, F, Size, Code: Integer;
  Body, Full: TBuf;
  B: TRoutine;
begin
  B := R.StartOf;
  Sig := FTypes[Signature(R)].Split(['>'])[0];
  FParamCount := Length(Sig);
  FFrame := 0;
  FDepth := 0;
  Body := TBuf.Create;
  C := Body;
  F := NewLocal(T_I32);
  if B.IsExternal then
  begin
    Code := 0;
    Size := AS_RESULT;
    if B.ResultType <> nil then
      Inc(Size, B.ResultType.Size);
  end
  else
  begin
    if not FTableIndex.TryGetValue(B, Code) then
    begin
      Code := FTable.Add(B) + 1;
      FTableIndex.Add(B, Code);
    end;
    FIndirect := True;
    Size := B.FrameSize;
  end;
  I32(Size);
  I32(Code);
  Rtl('_AsyncNew');
  SetL(F);
  for I := 0 to FParamCount - 1 do
    if B.IsExternal then
      Get(I)
    else
    begin
      Get(F);
      Get(I);
      Op(STORES[Ord(Sig[I + 1])]);
      C.U32(0);
      C.U32(B.SaveOfs + (I + 1) * 8);
    end;
  Get(F);
  Op($10);
  C.U32(B.Index);
  Get(F);
  Op($0B);
  Full := TBuf.Create;
  Full.U8([1, 1, T_I32]);
  Full.Bytes(Body.ToBytes);
  FBodies.Add(Full.ToBytes);
  Full.Free;
  Body.Free;
end;

procedure TCodeGen.BuildInit(const Inits: TArray<TRoutine>);
var
  R: TRoutine;
  B: TBuf;
begin
  FInitIndex := FImports.Count + FQueue.Count;
  B := TBuf.Create;
  B.U32(0);
  for R in Inits do
  begin
    B.U8($10);
    B.U32(R.Index);
  end;
  B.U8($0B);
  FBodies.Add(B.ToBytes);
  FFuncTypes.Add(TypeIndex('', ''));
  B.Free;
end;

/// Chrome, çalışırken kendi yaptığı gömmenin bütçesini dosyadaki küçük (50 bayttan
/// kısa) fonksiyonların oranına göre seçer: yarısından azı küçükse dosya zaten
/// elden geçmiş sayılır ve bütçe kısılır. Küçükleri biz gömdüğümüz için (WC.Opt) bu
/// hep başımıza gelirdi; kodu değişmeyen fonksiyonlar bile 1,5 kat yavaşlıyordu.
/// Oran, hiç çağrılmayan boş fonksiyonlarla yarıya tamamlanır (tanesi 4 bayt).
procedure TCodeGen.PadSmall;
const
  SMALL = 50;
var
  B: TBytes;
  N, T: Integer;
begin
  N := FBodies.Count;
  for B in FBodies do
    if Length(B) < SMALL then
      Dec(N, 2);
  if N <= 0 then
    Exit;
  T := TypeIndex('', '');
  B := [0, $0B];
  for N := N downto 1 do
  begin
    FFuncTypes.Add(T);
    FBodies.Add(B);
  end;
end;

const
  // JavaScript yükleyicisinin kullandığı çalışma zamanı fonksiyonları. İlk ikisi
  // hata iletisi için de gerekir (Build), sıraları değişmemeli
  WEB_RTL: array[0..6] of array[0..1] of string = (('$strRelease', '_StrRelease'), ('$strNew', '_StrNew'),
    ('$alloc', '_Alloc'), ('$free', '_Free'), ('$arrNew', '_ArrNew'),
    ('$arrRelease', '_ArrRelease'), ('$finalize', '_Finalize'));

/// Pascal fonksiyonunu JavaScript'e verirken gerekenler (Build)
const
  FN_RTL: array[0..1] of array[0..1] of string = (('$refAdd', '_AddRef'), ('$refRelease', '_RefRelease'));
  // Sınıf ve interface kopyalarken gerekenler
  OBJ_RTL: array[0..3] of array[0..1] of string = (('$serial', '_NextSerial'), ('$destroy', '_DestroyObj'),
    ('$intfAddRef', '_IntfAddRef'), ('$intfRelease', '_IntfRelease'));

procedure TCodeGen.WebFail(T: TType);
var
  Hint: string;
begin
  case T.Kind of
    tyAnsi: Hint := 'use string';
    tyOpenArray: Hint := Format('use TArray<%s>', [T.Elem.Title]);
    tyMethod: Hint := 'use a "reference to" type or TProc';
    tyClass, tyIntf: Hint := 'use a class or interface of your own units, TList<T>, TObjectList<T>, TStringList or TStream';
    tyProc, tyRef: Hint := 'a function can only be passed as a parameter to a function imported from JavaScript';
  else
    Hint := 'use a number, string, Boolean, enum, record or TArray';
  end;
  FParser.Fail(FWebFor.Tok, Format('"%s" cannot be exposed to JavaScript: type %s cannot be converted; %s',
    [FWebFor.Name, T.Title, Hint]));
end;

/// Fonksiyona JavaScript'ten gelen nesne oluşturulabilmeli
procedure TCodeGen.CheckMake(T: TType; Seen: TList<TType>);
var
  Why: string;
  F: TSym;
  Props: TArray<TSym>;
begin
  if Seen.Contains(T) then
    Exit;
  Seen.Add(T);
  case T.Kind of
    tyDynArray, tyArray: CheckMake(T.Elem, Seen);
    tyRecord:
      if FWebProps.TryGetValue(T, Props) then
        for F in Props do
          CheckMake(F.Typ, Seen)
      else
        for F in T.Fields do
          CheckMake(F.Typ, Seen);
    tyClass, tyIntf:
      if FWebWhy.TryGetValue(T, Why) then
        FParser.Fail(FWebFor.Tok, Format('"%s" cannot be exposed to JavaScript: an object of type %s must be created ' +
          'from the JavaScript value, but %s', [FWebFor.Name, T.Title, Why]));
  end;
end;

/// Sınıf veya interface: kopyalayan Pascal fonksiyonlarının tablo numaraları
function TCodeGen.WebObject(T: TType): string;
var
  W: TWebClass;
  S: TSym;
  Names, Writes: TArray<string>;

  function Index(R: TRoutine): Integer;
  begin
    Result := 0;
    if R <> nil then
      Result := TableIndex(R);
  end;

begin
  if not FParser.CanWeb(T) then
    WebFail(T);
  W := FParser.WebClass(T);
  if W.Maker = nil then
    FWebWhy.AddOrSetValue(T, W.Why);
  FWebProps.AddOrSetValue(T, W.Props);
  for S in W.Props do
  begin
    Names := Names + [JsonText(S.Name)];
    Writes := Writes + [IfThen((S.Kind = skField) or (S.Setter <> nil) or W.IsList, '1', '0')];
  end;
  if W.IsStream then
    Exit(Format('k: "cls", n: %s, stream: true, get: %d, set: %d, make: %d, why: %s',
      [JsonText(T.Title), Index(W.Getter), Index(W.Setter), Index(W.Maker), JsonText(W.Why)]));
  Result := Format('k: "cls", n: %s, intf: %s, list: %s, rec: %d, get: %d, set: %d, make: %d, why: %s, names: [%s], w: [%s]',
    [JsonText(IfThen(W.IsList, T.Title, WebName(T))), IfThen(T.Kind = tyIntf, 'true', 'false'),
     IfThen(W.IsList, 'true', 'false'), WebType(W.Rec), Index(W.Getter), Index(W.Setter), Index(W.Maker),
     JsonText(W.Why), string.Join(', ', Names), string.Join(', ', Writes)]);
end;

/// Özellikli kayıt (TParser.PropRecord): sınıf gibi, görünen özellikleri ara kayıt (rec)
/// üzerinden okunur ve yazılır; getter ve setter böylece çalışır. Gizli alanlar gitmez.
function TCodeGen.WebRecord(T: TType): string;
var
  W: TWebClass;
  S: TSym;
  Names, Writes: TArray<string>;

  function Index(R: TRoutine): Integer;
  begin
    Result := 0;
    if R <> nil then
      Result := TableIndex(R);
  end;

begin
  W := FParser.WebClass(T);
  FWebProps.AddOrSetValue(T, W.Props);
  for S in W.Props do
  begin
    Names := Names + [JsonText(S.Name)];
    Writes := Writes + [IfThen((S.Kind = skField) or (S.Setter <> nil), '1', '0')];
  end;
  Result := Format('k: "rec", n: %s, b: %d, i: %d, rec: %d, get: %d, set: %d, names: [%s], w: [%s]',
    [JsonText(WebName(T)), T.Size, TypeInfoAddr(T), WebType(W.Rec), Index(W.Getter), Index(W.Setter),
     string.Join(', ', Names), string.Join(', ', Writes)]);
end;

/// Dizi elemanı ve kayıt alanı fonksiyon olamaz
function TCodeGen.WebElem(T: TType): Integer;
begin
  if T.Kind in [tyProc, tyRef] then
    WebFail(T);
  Result := WebType(T);
end;

/// wasm içe aktarma adı. Aynı JavaScript fonksiyonu farklı parametrelerle (overload)
/// birkaç kez alınabilir; her birinin imzası ayrı olduğundan adı da ayrı olmalı.
function TCodeGen.ImportKey(R: TRoutine): string;
var
  X: TRoutine;
  N: Integer;
begin
  // Kütüphane birimleri yükleyicinin aynı fonksiyonunu (now gibi) ayrı ayrı alabilir;
  // numara yalnızca kullanıcının overload'ları içindir
  if R.UnitFile.IsLib then
    Exit(R.ExtName);
  N := 0;
  for X in FImports do
  begin
    if X = R then
      Break;
    if (X.ExtModule = R.ExtModule) and (X.ExtName = R.ExtName) then
      Inc(N);
  end;
  Result := R.ExtName;
  if N > 0 then
    Result := Result + '#' + N.ToString;
end;

/// wasm.models ve wasm.enums içindeki ad. İki birimde aynı adlı tür varsa ikincisi
/// birim adıyla yazılır: wasm.models["Birim.TTur"]. Adsız türün adı boştur.
function TCodeGen.WebName(T: TType): string;
var
  Old: TType;
begin
  Result := T.Name;
  if Result = '' then
    Exit;
  if FWebNames.TryGetValue(Result, Old) and (Old <> T) and (T.UnitFile <> nil) then
    Result := T.UnitFile.Name + '.' + Result;
  FWebNames.AddOrSetValue(Result, T);
end;

/// Türün JavaScript tarafındaki tanımının sırası
function TCodeGen.WebType(T: TType): Integer;
var
  S: string;
  F: TSym;
  Names, Values: TArray<string>;
  I: Integer;
begin
  Result := FWebTypes.IndexOf(T);
  if Result >= 0 then
    Exit;
  Result := FWebTypes.Add(T); // tür kendi dizisini içerebilir
  FWebText.Add('');
  S := '';
  case T.Kind of
    tyFloat:
      if T.DateKind <> '' then
        S := Format('k: "%s"', [T.DateKind])
      else
        S := Format('k: "num", w: "f%d"', [T.Size * 8]);
    tyInt, tyPointer, tySet:
    begin
      if (T.Kind = tySet) and not T.IsScalar then
        WebFail(T);
      if T.Size = 8 then
        S := IfThen(T.Signed, 'k: "i64"', 'k: "u64"')
      else
        S := Format('k: "num", w: "%s%d"', [IfThen(T.Signed, 'i', 'u'), T.Size * 8]);
      // Küme sayı olarak gider; bitlerin adları wasm.enums'tadır
      if (T.Kind = tySet) and (T.Elem.Root.Kind = tyEnum) then
        WebType(T.Elem.Root);
    end;
    tyBool: S := Format('k: "bool", s: %d', [T.Size]);
    tyChar: S := Format('k: "char", s: %d', [T.Size]);
    tyCurrency: S := 'k: "cur"';
    tyString: S := 'k: "str"';
    tyClass, tyIntf: S := WebObject(T);
    tyUntyped: ; // türsüz parametre: adresi
    tyProc, tyRef:
      S := Format('k: "fn", ref: %s, %s', [IfThen(T.Kind = tyRef, 'true', 'false'), WebRoutine(T.Proto)]);
    tyEnum:
      if T.Root.Hi > 255 then
        S := Format('k: "num", w: "u%d"', [T.Size * 8])
      else
      begin
        SetLength(Names, T.Root.Hi + 1);
        for I := 0 to High(Names) do
          Names[I] := JsonText(I.ToString);
        for F in T.Root.Fields do
        begin
          Names[F.Val.I] := JsonText(F.Name);
          Values := Values + [Names[F.Val.I] + ': ' + IntToStr(F.Val.I)];
        end;
        S := Format('k: "enum", n: %s, s: %d, lo: %d, hi: %d, names: [%s], v: { %s }', [JsonText(WebName(T.Root)),
          T.Size, T.Lo, T.Hi, string.Join(', ', Names), string.Join(', ', Values)]);
      end;
    tyDynArray:
      S := Format('k: "dyn", e: %d, s: %d, i: %d', [WebElem(T.Elem), T.Elem.Size, TypeInfoAddr(T)]);
    tyArray:
      S := Format('k: "arr", e: %d, s: %d, c: %d, b: %d, i: %d', [WebElem(T.Elem), T.Elem.Size,
        T.Index.Hi - T.Index.Lo + 1, T.Size, TypeInfoAddr(T)]);
    tyRecord:
      begin
        if T.Vari <> 0 then
          WebFail(T);
        if FParser.PropRecord(T) then
          S := WebRecord(T)
        else
        begin
          for F in T.Fields do
            Names := Names + [Format('[%s, %d, %d]', [JsonText(F.Name), F.Ofs, WebElem(F.Typ)])];
          S := Format('k: "rec", n: %s, b: %d, i: %d, f: [%s]', [JsonText(WebName(T)), T.Size,
            TypeInfoAddr(T), string.Join(', ', Names)]);
        end;
      end;
  else
    WebFail(T);
  end;
  FWebText[Result] := '{ ' + S + ' }';
end;

/// Parametrenin varsayılan değeri, JavaScript yazımıyla; yoksa ''
function TCodeGen.WebDefault(P: TSym): string;
var
  E: TExpr;
begin
  E := P.Default;
  Result := '';
  if (E <> nil) and (E.Kind = ekConst) then
    case P.Typ.Kind of
      tyInt, tyEnum: Result := IfThen(P.Typ.IsUInt64, UIntToStr(UInt64(E.Val.I)), IntToStr(E.Val.I)) +
        IfThen(P.Typ.Is64, 'n');
      tySet:
        if P.Typ.Size = 8 then
          Result := UIntToStr(UInt64(E.Val.I)) + 'n'
        else if P.Typ.IsScalar then
          Result := IntToStr(E.Val.I and (Int64(1) shl (P.Typ.Size * 8) - 1));
      tyBool: Result := IfThen(E.Val.I <> 0, 'true', 'false');
      tyChar: Result := JsonText(Char(E.Val.I));
      tyFloat: Result := FloatToStr(E.Val.F, TFormatSettings.Invariant);
      tyCurrency: Result := CurrToStr(PCurrency(@E.Val.I)^, TFormatSettings.Invariant);
      tyString: Result := JsonText(E.Val.S);
    end;
end;

function TCodeGen.WebRoutine(R: TRoutine; AllowFn: Boolean): string;
var
  P: TSym;
  S, D: string;
  L: TArray<string>;
  Seen: TList<TType>;
begin
  Seen := TList<TType>.Create;
  L := [];
  for P in R.Visible do
  begin
    if (P.Typ.Kind in [tyProc, tyRef]) and not AllowFn or (P.Typ.Kind = tyOpenArray) then
      WebFail(P.Typ);
    if R.JsImport and (P.Mode in [pmVar, pmOut]) then
      FParser.Fail(R.Tok, Format('"%s" cannot be imported from JavaScript: parameter "%s" is var/out. ' +
        'Return the value as the result', [R.Name, P.Name]));
    S := Format('n: %s, t: %d', [JsonText(P.Name), WebType(P.Typ)]);
    if not AllowFn then
      CheckMake(P.Typ, Seen);
    if P.Mode in [pmVar, pmOut] then
      S := S + ', ref: true';
    D := WebDefault(P);
    if D <> '' then
      S := S + ', d: ' + D;
    L := L + ['{ ' + S + ' }'];
  end;
  Result := 'p: [' + string.Join(', ', L) + ']';
  if R.ResultType <> nil then
  begin
    Result := Result + ', r: ' + WebElem(R.ResultType).ToString;
    if AllowFn then
      CheckMake(R.ResultType, Seen);
  end;
end;

/// Fonksiyonun Pascal'daki tanımı, verilen adla
function TCodeGen.PasHead(R: TRoutine; const Name: string): string;
const
  MODES: array[TParamMode] of string = ('', 'const ', 'var ', 'out ');
var
  P, F: TSym;
  Def: string;

  /// Sabit küme, Pascal yazımıyla: [Monday, Friday]
  function SetText(E: TExpr): string;
  var
    I: Integer;
    M: TSym;
    L: TArray<string>;
    Name: string;
  begin
    L := [];
    for I in FParser.SetBits(E) do
    begin
      Name := I.ToString;
      if E.Typ.Elem.Root.Kind = tyEnum then
        for M in E.Typ.Elem.Root.Fields do
          if M.Val.I = I then
            Name := M.Name;
      if E.Typ.Elem.Root.Kind = tyChar then
        Name := '#' + Name;
      L := L + [Name];
    end;
    Result := '[' + string.Join(', ', L) + ']';
  end;

begin
  Result := '';
  for P in R.Visible do
  begin
    Def := WebDefault(P);
    if Def <> '' then
    begin
      if P.Typ.DateKind <> '' then
        // günler, sayı olarak
      else if P.Typ.Kind = tyEnum then
      begin
        for F in P.Typ.Root.Fields do
          if F.Val.I = P.Default.Val.I then
            Def := F.Name;
      end
      else if P.Typ.Kind = tySet then
        Def := SetText(P.Default)
      else if P.Typ.Kind = tyBool then
        Def := IfThen(Def = 'true', 'True', 'False')
      else if P.Typ.Is64 and (P.Typ.Kind = tyInt) then
        Def := Def.TrimRight(['n'])
      else if (P.Typ.Kind = tyString) and (Def = '"' + P.Default.Val.S + '"') then
        Def := QuotedStr(P.Default.Val.S);
      Def := ' = ' + Def;
    end;
    Result := Result + IfThen(Result <> '', '; ') + MODES[P.Mode] + P.Name + ': ' + P.Typ.Title + Def;
  end;
  if Result <> '' then
    Result := '(' + Result + ')';
  Result := Name + Result;
  if R.ResultType <> nil then
    Result := 'function ' + Result + ': ' + R.ResultType.Title
  else
    Result := 'procedure ' + Result;
end;

/// wasm.methods içindeki fonksiyon. Tarayıcının konsolu fonksiyonun metnini gösterir;
/// parametreler ve Pascal'daki tanım orada görünsün diye her biri ayrı yazılır.
/// "$" Pascal adında geçemez, $call parametre adıyla karışmaz
function TCodeGen.WebMethod(const Item: TExportItem; Index: Integer): string;
const
  RESERVED: array of string = ['arguments', 'await', 'break', 'case', 'catch', 'class', 'const', 'continue',
    'debugger', 'default', 'delete', 'do', 'else', 'enum', 'eval', 'export', 'extends', 'false', 'finally', 'for',
    'function', 'if', 'implements', 'import', 'in', 'instanceof', 'interface', 'let', 'new', 'null', 'package',
    'private', 'protected', 'public', 'return', 'static', 'super', 'switch', 'this', 'throw', 'true', 'try',
    'typeof', 'var', 'void', 'while', 'with', 'yield'];
var
  R: TRoutine;
  P: TSym;
  Js, Pas, Name, Def, Call: string;
  Numbers: Boolean;

  function IsNumber(T: TType): Boolean;
  begin
    Result := FWebText[WebElem(T)].StartsWith('{ k: "num"');
  end;

begin
  R := Item.Routine;
  Js := '';
  Call := '';
  Numbers := not R.Async and ((R.ResultType = nil) or IsNumber(R.ResultType));
  for P in R.Visible do
  begin
    Numbers := Numbers and not (P.Mode in [pmVar, pmOut]) and IsNumber(P.Typ);
    Name := P.Name;
    if MatchStr(Name, RESERVED) then
      Name := Name + '_';
    Call := Call + IfThen(Call <> '', ', ') + Name;
    Def := WebDefault(P);
    if Def <> '' then
    begin
      if P.Typ.DateKind <> '' then
        Def := IfThen(P.Typ.DateKind = 'time', 'undefined', IfThen(Def = '0', 'null', 'undefined'));
      Name := Name + ' = ' + Def;
    end;
    Js := Js + IfThen(Js <> '', ', ') + Name;
  end;
  Pas := PasHead(R, Item.Name);
  FApi := FApi + [JsonText(Pas + ';')];
  if R.Async then
    Pas := Pas + sLineBreak + '      // Waits for JavaScript: returns a Promise';
  // Bir ve iki sayıda hız için parametre sayısına bakılmaz (bkz. wrapNumbers)
  if Numbers and (Length(R.Visible) in [1, 2]) then
    Call := Format('$call[%d](%s)', [Index, Call])
  else
    Call := Format('$call[%d].apply(null, arguments)', [Index]);
  Name := Item.Name;
  if not IsValidIdent(Name) then
    Name := JsonText(Name);
  Result := Format('%s(%s) {' + sLineBreak + '      // %s' + sLineBreak + '      return %s;' + sLineBreak + '    }',
    [Name, Js, Pas, Call]);
end;

function TCodeGen.ApiInfo: string;
var
  Docs: TDocs;
  Methods, Imports, Types, Parts: TArray<string>;
  R: TRoutine;
  T, D: TType;
  S: TSym;
  Members: TArray<TSym>;
  I, Line: Integer;
  FileName, Text, Owner: string;
begin
  Methods := [];
  Imports := [];
  Types := [];
  Docs := TDocs.Create;
  try
    for I := 0 to High(FApi) do
    begin
      R := FParser.ExportList[I].Routine;
      Methods := Methods + [Format('{ unit: %s, pas: %s, doc: %s }', [JsonText(R.UnitFile.Name), FApi[I],
        JsonText(Docs.Comment(R.Tok.FileName, R.Tok.Line))])];
    end;
    // info.imports ile aynı sırada
    for R in FImports do
      if not R.UnitFile.IsLib then
        Imports := Imports + [Format('{ unit: %s, pas: %s, doc: %s }', [JsonText(R.UnitFile.Name),
          JsonText(PasHead(R, R.Name) + ';'), JsonText(Docs.Comment(R.Tok.FileName, R.Tok.Line))])];
    // info.types ile aynı sırada
    for T in FWebTypes do
    begin
      D := T;
      if T.Kind = tyEnum then
        D := T.Root;
      Members := [];
      Text := '';
      FileName := '';
      Line := 0;
      Owner := '';
      if D.UnitFile <> nil then
        Owner := D.UnitFile.Name;
      if (D.UnitFile <> nil) and not D.UnitFile.IsLib then
      begin
        FileName := D.DeclFile;
        Line := D.DeclLine;
        if Line = 0 then
        begin
          FileName := D.Tok.FileName; // generic türün açılımı
          Line := D.Tok.Line;
        end;
        Text := Docs.Comment(FileName, Line);
        if not FWebProps.TryGetValue(T, Members) and (D.Kind in [tyRecord, tyEnum]) and (D.Fields <> nil) then
          Members := D.Fields.ToArray;
      end;
      Parts := [];
      for S in Members do
        // Türün adıyla aynı satırdaysa üstteki açıklama türündür
        if (S.DeclLine > 0) and ((S.DeclLine <> Line) or (S.DeclFile <> FileName)) then
          if Docs.Comment(S.DeclFile, S.DeclLine) <> '' then
            Parts := Parts + [JsonText(S.Name) + ': ' + JsonText(Docs.Comment(S.DeclFile, S.DeclLine))];
      Types := Types + [Format('{ unit: %s, pas: %s, doc: %s, docs: {%s} }', [
        JsonText(Owner), JsonText(T.Title), JsonText(Text), string.Join(', ', Parts)])];
    end;
  finally
    Docs.Free;
  end;
  Result := '{ methods: [' + string.Join(', ', Methods) + '],' + sLineBreak + '  imports: [' +
    string.Join(', ', Imports) + '],' + sLineBreak + '  types: [' +
    string.Join(',' + sLineBreak + '  ', Types) + '] }';
end;

procedure TCodeGen.BuildWebInfo;
var
  Item: TExportItem;
  R: TRoutine;
  Ex, Im, Methods: TArray<string>;

  function Lines(const A: TArray<string>): string;
  const
    SEP = sLineBreak + '    ';
  begin
    if A = nil then
      Exit('[]');
    Result := '[' + SEP + string.Join(',' + SEP, A) + ']';
  end;

begin
  Ex := [];
  Im := [];
  Methods := [];
  for Item in FParser.ExportList do
  begin
    FWebFor := Item.Routine;
    Ex := Ex + [Format('{ name: %s, %s%s }', [JsonText(Item.Name), IfThen(Item.Routine.KeepObjects, 'keep: true, ') + IfThen(Item.Routine.Async, 'async: true, '),
      WebRoutine(Item.Routine)])];
    Methods := Methods + [WebMethod(Item, High(Ex))];
  end;
  for R in FImports do
    if not R.UnitFile.IsLib then
    begin
      FWebFor := R;
      // external 'sayfa' name 'oku', [JSImport('sayfa.oku')] ile aynıdır
      Im := Im + [Format('{ m: %s, n: %s, w: %s, %s }', [JsonText(R.ExtModule),
        JsonText(IfThen(R.JsImport, '', R.ExtModule + '.') + R.ExtName),
        JsonText(ImportKey(R)), IfThen(R.Async, 'async: true, ') + WebRoutine(R, True)])];
    end;
  FWebInfo := '{' + sLineBreak + '    types: ' + Lines(FWebText.ToArray) + ',' + sLineBreak +
    '    exports: ' + Lines(Ex) + ',' + sLineBreak + '    imports: ' + Lines(Im) + ',' + sLineBreak +
    '    methods: $call => ({' + sLineBreak + '    ' + string.Join(',' + sLineBreak + '    ', Methods) + '})}';
end;

procedure TCodeGen.FindAsync;
var
  Roots: TArray<TRoutine>;
  Item: TExportItem;
  U: TUnitFile;
begin
  Roots := [];
  for Item in FParser.ExportList do
    Roots := Roots + [Item.Routine];
  for U in FParser.UserUnits do
  begin
    Roots := Roots + U.ClassInits.ToArray;
    if (U.Init <> nil) and (U.Init.Body <> nil) then
      Roots := Roots + [U.Init];
  end;
  FWait.Find(Roots);
end;

function TCodeGen.Build: TBytes;
var
  Base: Integer;
  Starts: TArray<Integer>;
  Inits: TArray<TRoutine>;
  Item: TExportItem;
  I, J, Last: Integer;
  M, S: TBuf;
  Parts: TArray<string>;
  Ch: Char;
  Full: TBuf;
  Blob: TPair<Integer, TBytes>;
  Count: Integer;
  Data, Code, DebugCode: TBytes;
  R: TRoutine;
  T: TType;
  Helpers: Integer;
  HasFn, HasRef, HasObj: Boolean;
  Err_, New_, Locale_: TRoutine;
  Lib: Integer;
  LibCode: TArray<TRoutine>;
begin
  FOpt.AsWritten := Debug;
  CollectImports;
  if FParser.HasAsync then
    FindAsync;
  for Item in FParser.ExportList do
    if Item.Routine.Async and not Item.Routine.IsExternal then
      FuncIndex(StarterOf(Item.Routine), Item.Routine.Tok)
    else
      FuncIndex(Item.Routine, Item.Routine.Tok);
  // Kullanılan birimler önce başlatılır
  BuildWebInfo;
  Helpers := 0;
  HasFn := False;
  HasRef := False;
  HasObj := False;
  for T in FWebTypes do
    if T.Kind in [tyProc, tyRef] then
    begin
      HasFn := True;
      HasRef := HasRef or (T.Kind = tyRef);
    end
    else if T.Kind in [tyClass, tyIntf] then
    begin
      HasFn := True;
      HasObj := True;
      Helpers := Length(WEB_RTL);
    end
    else if FParser.PropRecord(T) then
    begin
      HasFn := True; // _Get ve _Set tablodan çağrılır
      Helpers := Length(WEB_RTL);
    end
    else if (T.Kind <> tyUntyped) and (T.IsHandle or not T.IsScalar) then
      Helpers := Length(WEB_RTL);
  if FParser.HasAsync then
  begin
    Helpers := Length(WEB_RTL);
    FuncIndex(FParser.RtlRoutine('_AsyncResume'), Default(TToken));
  end;
  if HasFn then
    FIndirect := True; // tablo boş olsa da dışa açılır
  if HasRef then
    for I := 0 to High(FN_RTL) do
      FuncIndex(FParser.RtlRoutine(FN_RTL[I, 1]), Default(TToken));
  if HasObj then
    for I := 0 to High(OBJ_RTL) do
      FuncIndex(FParser.RtlRoutine(OBJ_RTL[I, 1]), Default(TToken));
  for I := 0 to Helpers - 1 do
    FuncIndex(FParser.RtlRoutine(WEB_RTL[I, 1]), Default(TToken));
  Inits := [];
  for I := FParser.UserUnits.Count - 1 downto 0 do
  begin
    for R in FParser.UserUnits[I].ClassInits do
    begin
      FuncIndex(R, R.Tok);
      Inits := Inits + [R];
    end;
    R := FParser.UserUnits[I].Init;
    if (R <> nil) and (R.Body <> nil) and (Length(R.Body.Body) > 0) then
    begin
      FuncIndex(R, R.Tok);
      Inits := Inits + [R];
    end;
  end;
  FParser.RegisterInits;
  Err_ := nil;
  New_ := nil;
  Locale_ := nil;
  if (FImports.Count > 0) and (FParser.SysUtilsRoutine('_NewError') <> nil) then
  begin
    New_ := FParser.SysUtilsRoutine('_NewError');
    FuncIndex(New_, Default(TToken));
    FHasTag := True;
  end;
  if FParser.SysUtilsRoutine('_ErrorText') <> nil then
  begin
    Err_ := FParser.SysUtilsRoutine('_ErrorText');
    FuncIndex(Err_, Default(TToken));
  end;
  // Yalnızca sayı alıp veren kütüphanede de hata iletisi metindir: yükleyici
  // $errorText'in sonucunu bırakır, $newError'a ileti verir
  if Helpers = 0 then
  begin
    if New_ <> nil then Helpers := 2
    else if Err_ <> nil then Helpers := 1;
    for I := 0 to Helpers - 1 do
      FuncIndex(FParser.RtlRoutine(WEB_RTL[I, 1]), Default(TToken));
  end;
  I := 0;
  repeat
    while I < FQueue.Count do
    begin
      Routine(FQueue[I]);
      Inc(I);
    end;
    FR := nil;
    // Kullanılan kütüphane değişkenlerini dolduran başlangıç kodu
    Lib := FParser.LibInits.Count;
    for J := 0 to Lib - 1 do
      if FParser.LibInits[J].Routine.Origin.FileName <> '' then
        FuncIndex(FParser.LibInits[J].Routine, FParser.LibInits[J].Routine.Origin)
      else
        FuncIndex(FParser.LibInits[J].Routine, FParser.LibInits[J].Routine.Tok);
    // Dile bağlı biçimler kullanılıyorsa yükleyici tarayıcının dilini verir
    if (Locale_ = nil) and (FParser.SysUtilsVarUsed('FormatSettings') or FParser.SysUtilsVarUsed('WasmLanguage')) then
    begin
      Locale_ := FParser.SysUtilsRoutine('_SetLocale');
      FuncIndex(Locale_, Default(TToken));
      Helpers := Max(Helpers, 2);
      for J := 0 to Helpers - 1 do
        FuncIndex(FParser.RtlRoutine(WEB_RTL[J, 1]), Default(TToken));
      FWebInfo := FWebInfo.Substring(0, FWebInfo.Length - 1) + ',' + sLineBreak + '    locale: ' +
        JsonText(LocaleName) + '}';
    end;
  until not FinishClasses and (I = FQueue.Count) and (FParser.LibInits.Count = Lib);
  LibCode := [];
  for J := 0 to FParser.LibInits.Count - 1 do
    LibCode := LibCode + [FParser.LibInits[J].Routine];
  Inits := LibCode + Inits;
  WriteClasses;
  if Length(Inits) > 0 then
    BuildInit(Inits);
  if not Debug then
    PadSmall;

  M := TBuf.Create;
  M.U8([0, $61, $73, $6D, 1, 0, 0, 0]);

  TypeIndex(Char(T_I32), '');
  // İçe aktarılanların imzaları da türler bölümünden önce eklenmeli
  for R in FImports do
    Signature(R);
  S := TBuf.Create;
  S.U32(FTypes.Count);
  for I := 0 to FTypes.Count - 1 do
  begin
    S.U8($60);
    Parts := FTypes[I].Split(['>']);
    for J := 0 to 1 do
    begin
      S.U32(Length(Parts[J]));
      for Ch in Parts[J] do
        S.U8(Ord(Ch));
    end;
  end;
  M.Section(1, S);

  if FImports.Count > 0 then
  begin
    S := TBuf.Create;
    S.U32(FImports.Count);
    for R in FImports do
    begin
      S.Str(R.ExtModule);
      S.Str(ImportKey(R));
      S.U8(0);
      S.U32(Signature(R));
    end;
    M.Section(2, S);
  end;

  S := TBuf.Create;
  S.U32(FFuncTypes.Count);
  for I in FFuncTypes do
    S.U32(I);
  M.Section(3, S);

  if FIndirect or (FTable.Count > 0) then
  begin
    S := TBuf.Create;
    S.U8([1, $70, 0]);
    S.U32(FTable.Count + 1); // 0: boş fonksiyon değişkeni
    M.Section(4, S);
  end;

  S := TBuf.Create;
  S.U8([1, 0]);
  S.U32((FDataEnd + 65535) div 65536);
  M.Section(5, S);

  if FHasTag then
  begin
    S := TBuf.Create;
    S.U8([1, 0]);
    S.U32(TypeIndex(Char(T_I32), ''));
    M.Section(13, S);
  end;

  S := TBuf.Create;
  S.U8([2, T_I32, 1, $41]);
  S.S64(STACK_SIZE);
  S.U8([$0B, T_I32, 0, $41]); // 1: serbest belleğin başladığı yer
  S.S64((FDataEnd + 15) div 16 * 16);
  S.U8($0B);
  M.Section(6, S);

  S := TBuf.Create;
  S.U32(FParser.ExportList.Count + 2 + Helpers + Ord(Length(Inits) > 0) + Ord(FHasTag) +
    Ord(Err_ <> nil) + Ord(New_ <> nil) + Ord(Locale_ <> nil) + Ord(HasObj) * Length(OBJ_RTL) + Ord(HasFn) + Ord(HasRef) * Length(FN_RTL) +
    Ord(FParser.HasAsync));
  S.Str('memory');
  S.U8([2, 0]);
  // Hatadan sonra yığın göstergesi eski yerine alınabilsin
  S.Str('$stack');
  S.U8([3, 0]);
  if FHasTag then
  begin
    S.Str('$exception');
    S.U8([4, 0]);
  end;
  if Err_ <> nil then
  begin
    S.Str('$errorText');
    S.U8(0);
    S.U32(Err_.Index);
  end;
  if New_ <> nil then
  begin
    S.Str('$newError');
    S.U8(0);
    S.U32(New_.Index);
  end;
  if Locale_ <> nil then
  begin
    S.Str('$setLocale');
    S.U8(0);
    S.U32(Locale_.Index);
  end;
  if FParser.HasAsync then
  begin
    S.Str('$asyncResume');
    S.U8(0);
    S.U32(FParser.RtlRoutine('_AsyncResume').Index);
  end;
  if HasFn then
  begin
    S.Str('$table');
    S.U8([1, 0]);
  end;
  if HasRef then
    for I := 0 to High(FN_RTL) do
    begin
      S.Str(FN_RTL[I, 0]);
      S.U8(0);
      S.U32(FParser.RtlRoutine(FN_RTL[I, 1]).Index);
    end;
  if HasObj then
    for I := 0 to High(OBJ_RTL) do
    begin
      S.Str(OBJ_RTL[I, 0]);
      S.U8(0);
      S.U32(FParser.RtlRoutine(OBJ_RTL[I, 1]).Index);
    end;
  for I := 0 to Helpers - 1 do
  begin
    S.Str(WEB_RTL[I, 0]);
    S.U8(0);
    S.U32(FParser.RtlRoutine(WEB_RTL[I, 1]).Index);
  end;
  if Length(Inits) > 0 then
  begin
    S.Str('_initialize');
    S.U8(0);
    S.U32(FInitIndex);
  end;
  for Item in FParser.ExportList do
  begin
    S.Str(Item.Name);
    S.U8(0);
    if Item.Routine.Starter <> nil then
      S.U32(Item.Routine.Starter.Index)
    else
      S.U32(Item.Routine.Index);
  end;
  M.Section(7, S);

  if FTable.Count > 0 then
  begin
    S := TBuf.Create;
    S.U8([1, 0, $41, 1, $0B]);
    S.U32(FTable.Count);
    for R in FTable do
      S.U32(R.Index);
    M.Section(9, S);
  end;

  S := TBuf.Create;
  S.U32(FBodies.Count);
  Starts := [];
  for Code in FBodies do
  begin
    S.U32(Length(Code));
    if Debug then
      Starts := Starts + [S.Size];
    S.Bytes(Code);
  end;
  I := S.Size;
  M.Section(10, S);
  Base := M.Size - I;
  for J := 0 to High(Starts) do
    Inc(Starts[J], Base);
  DebugCode := nil;
  if Debug then
    DebugCode := M.ToBytes;

  // Metin sabitleri, tür tanımları ve başlangıç değeri olan globaller.
  // Aradaki uzun sıfırlar dosyaya yazılmasın diye parçalara bölünür.
  SetLength(Data, FDataEnd - STACK_SIZE);
  for Blob in FBlobs do
    Move(Blob.Value[0], Data[Blob.Key - STACK_SIZE], Length(Blob.Value));
  S := TBuf.Create;
  Count := 0;
  I := 0;
  while I < Length(Data) do
  begin
    if Data[I] = 0 then
    begin
      Inc(I);
      Continue;
    end;
    Last := I;
    J := I + 1;
    while (J < Length(Data)) and (J - Last <= 16) do
    begin
      if Data[J] <> 0 then
        Last := J;
      Inc(J);
    end;
    S.U8([0, $41]);
    S.S64(STACK_SIZE + I);
    S.U8($0B);
    S.U32(Last - I + 1);
    S.Bytes(Copy(Data, I, Last - I + 1));
    Inc(Count);
    I := Last + 1;
  end;
  if Count > 0 then
  begin
    Full := TBuf.Create;
    Full.U32(Count);
    Full.Bytes(S.ToBytes);
    M.Section(11, Full);
  end;
  S.Free;
  if Debug then
  begin
    WriteNames(M);
    WriteSourceMap(M, Starts, Base, DebugCode);
  end;
  Result := M.ToBytes;
  M.Free;
end;

end.
