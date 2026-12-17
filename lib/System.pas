unit System;

{ WasmBuilder derleyicisinin temel birimi. Her birim bunu kendiliğinden kullanır.

  Adı "_" ile başlayanları derleyici kendisi çağırır. Bunlar string ve dinamik
  dizileri ham adres (Integer) olarak görür; sayaçları burada elle yönetilir.

  Bellek bloğu, veri adresi P'ye göre:
    P-16  boy sınıfı      P-12  veri için ayrılan bayt
    P-8   sayaç           P-4   uzunluk (eleman sayısı)
  Sayaç -1 ise blok dosyadaki bir sabittir, bırakılmaz. Boş değer P = 0'dır. }

interface

const
  // Delphi'de System.SysUtils'in Windows bölümünde
  fmOpenRead       = $0000;
  fmOpenWrite      = $0001;
  fmOpenReadWrite  = $0002;
  fmExclusive      = $0004;
  fmShareCompat    = $0000;
  fmShareExclusive = $0010;
  fmShareDenyWrite = $0020;
  fmShareDenyRead  = $0030;
  fmShareDenyNone  = $0040;

const
  CP_ACP = 0;
  CP_UTF7 = 65000;
  CP_UTF8 = 65001;
  MB_ERR_INVALID_CHARS = 8;

type
  PShortInt = ^ShortInt;
  PSmallInt = ^SmallInt;
  PInteger = ^Integer;
  PInt64 = ^Int64;
  PByte = ^Byte;
  PShortString = ^ShortString;
  PWideString = ^WideString;
  UTF8Char = AnsiChar;
  PAnsiString = ^AnsiString;
  PRawByteString = ^RawByteString;
  PUTF8String = ^UTF8String;
  PWord = ^Word;
  PCardinal = ^Cardinal;
  PLongInt = ^LongInt;
  PLongWord = ^LongWord;
  PUInt64 = ^UInt64;
  PInt8 = ^Int8;
  PUInt8 = ^UInt8;
  PInt16 = ^Int16;
  PUInt16 = ^UInt16;
  PInt32 = ^Int32;
  PUInt32 = ^UInt32;
  PNativeInt = ^NativeInt;
  PNativeUInt = ^NativeUInt;
  PSingle = ^Single;
  PDouble = ^Double;
  PExtended = ^Extended;
  PCurrency = ^Currency;
  PBoolean = ^Boolean;
  PChar = ^Char;
  PWideChar = ^WideChar;
  PAnsiChar = ^AnsiChar;
  PPointer = ^Pointer;
  PString = ^string;
  PDate = ^Double;
  PDateTime = ^TDateTime;
  PError = ^LongWord;
  PWordBool = ^WordBool;
  PLongBool = ^LongBool;
  PComp = ^Comp;
  PPWideChar = ^PWideChar;
  PPAnsiChar = ^PAnsiChar;
  PUTF8Char = PAnsiChar;
  TBytes = TArray<Byte>;
  TBoundArray = array of NativeInt;
  PointerArray = array[0..$0FFFFFE] of Pointer;
  PPointerArray = ^PointerArray;
  IntegerArray = array[0..$0EFFFFF] of Integer;
  PIntegerArray = ^IntegerArray;
  PUnicodeChar = ^WideChar;
  PUnicodeString = ^string;
  TDate = type TDateTime;
  TTime = type TDateTime;
  HRESULT = type Integer;
  TLocaleID = type Cardinal;
  UIntPtr = NativeUInt;
  PUIntPtr = ^NativeUInt;
  PIntPtr = ^NativeInt;
  TFloatSpecial = (fsZero, fsNZero, fsDenormal, fsNDenormal, fsPositive, fsNegative, fsInf,
    fsNInf, fsNaN);
  THandle = type NativeUInt;
  HMODULE = type NativeUInt;
  HINST = HMODULE;
  TVarType = Word;
  TVarOp = Integer;
  PVariant = ^Variant;
  POleVariant = ^OleVariant;
  UCS4Char = type Cardinal;
  PUCS4Char = ^UCS4Char;
  UCS4String = array of UCS4Char;
  MarshaledAString = PAnsiChar;
  MarshaledString = PWideChar;

  TObject = class;
  TClass = class of TObject;

  PGUID = ^TGUID;
  TGUID = record
    D1: Cardinal;
    D2: Word;
    D3: Word;
    D4: array[0..7] of Byte;
    class operator Equal(const Left, Right: TGUID): Boolean;
    class operator NotEqual(const Left, Right: TGUID): Boolean;
    class function Empty: TGUID; static;
    class function Create(const Data; BigEndian: Boolean = False): TGUID; overload; static;
    class function Create(const Data: array of Byte; AStartIndex: Cardinal; BigEndian: Boolean = False): TGUID; overload; static;
    function IsEmpty: Boolean;
  end;

  TMethod = record
    Code, Data: Pointer;
    class operator Equal(const Left, Right: TMethod): Boolean;
    class operator NotEqual(const Left, Right: TMethod): Boolean;
    class operator GreaterThan(const Left, Right: TMethod): Boolean;
    class operator GreaterThanOrEqual(const Left, Right: TMethod): Boolean;
    class operator LessThan(const Left, Right: TMethod): Boolean;
    class operator LessThanOrEqual(const Left, Right: TMethod): Boolean;
  end;
  PMethod = ^TMethod;

  TTypeKind = (tkUnknown, tkInteger, tkChar, tkEnumeration, tkFloat, tkString, tkSet, tkClass, tkMethod,
    tkWChar, tkLString, tkWString, tkVariant, tkArray, tkRecord, tkInterface, tkInt64, tkDynArray, tkUString,
    tkClassRef, tkPointer, tkProcedure, tkMRecord);

  /// Bütün sınıfların atası
  TObject = class
  public
    constructor Create;
    procedure Free;
    procedure DisposeOf;
    procedure CleanupInstance;
    function ClassType: TClass;
    class function ClassName: string;
    class function ClassNameIs(const Name: string): Boolean;
    class function ClassParent: TClass;
    class function InstanceSize: Integer;
    class function InheritsFrom(AClass: TClass): Boolean;
    class function QualifiedClassName: string;
    class function UnitName: string;
    class function ClassInfo: Pointer;
    function GetInterface(const IID: TGUID; out Obj): Boolean;
    function Equals(Obj: TObject): Boolean; virtual;
    function GetHashCode: Integer; virtual;
    function ToString: string; virtual;
    procedure AfterConstruction; virtual;
    procedure BeforeDestruction; virtual;
    class function NewInstance: TObject; virtual;
    procedure FreeInstance; virtual;
    destructor Destroy; virtual;
  end;

  TCustomAttribute = class(TObject)
  end;

  IInterface = interface
    ['{00000000-0000-0000-C000-000000000046}']
    function QueryInterface(const IID: TGUID; out Obj): HRESULT; stdcall;
    function _AddRef: Integer; stdcall;
    function _Release: Integer; stdcall;
  end;
  IUnknown = IInterface;
  /// Yalnızca bildirimlerde geçer: tarayıcıda COM nesnesi yoktur
  IDispatch = interface(IInterface)
    ['{00020400-0000-0000-C000-000000000046}']
    function GetTypeInfoCount(out Count: Integer): HRESULT; stdcall;
    function GetTypeInfo(Index, LocaleID: Integer; out TypeInfo): HRESULT; stdcall;
    function GetIDsOfNames(const IID: TGUID; Names: Pointer; NameCount, LocaleID: Integer;
      DispIDs: Pointer): HRESULT; stdcall;
    function Invoke(DispID: Integer; const IID: TGUID; LocaleID: Integer; Flags: Word; var Params;
      VarResult, ExcepInfo, ArgErr: Pointer): HRESULT; stdcall;
  end;
  PDispatch = ^IDispatch;
  PUnknown = ^IUnknown;
  PInterface = ^IInterface;

  IEnumerator = interface(IInterface)
    ['{496B0ABE-CDEE-11D3-88E8-00902754C43A}']
    function GetCurrent: TObject;
    function MoveNext: Boolean;
    procedure Reset;
    property Current: TObject read GetCurrent;
  end;

  IEnumerable = interface(IInterface)
    ['{496B0ABF-CDEE-11D3-88E8-00902754C43A}']
    function GetEnumerator: IEnumerator;
  end;

  IEnumerator<T> = interface(IEnumerator)
    function GetCurrent: T;
    property Current: T read GetCurrent;
  end;

  IEnumerable<T> = interface(IEnumerable)
    function GetEnumerator: IEnumerator<T>;
  end;

  IComparable = interface(IInterface)
    ['{7F4FBAA6-1F4C-4F5B-9F5F-5F0B3F1C9C11}']
    function CompareTo(Obj: TObject): Integer;
  end;

  IComparable<T> = interface(IComparable)
    function CompareTo(Value: T): Integer;
  end;

  IEquatable<T> = interface(IInterface)
    function Equals(Value: T): Boolean;
  end;

  TMonitor = record
    class procedure Enter(const AObject: TObject); static;
    class function TryEnter(const AObject: TObject): Boolean; static;
    class procedure Exit(const AObject: TObject); static;
  end;

  TInterfacedObject = class(TObject, IInterface)
  protected
    FRefCount: Integer;
    function QueryInterface(const IID: TGUID; out Obj): HRESULT; stdcall;
    function _AddRef: Integer; stdcall;
    function _Release: Integer; stdcall;
  public
    procedure AfterConstruction; override;
    procedure BeforeDestruction; override;
    class function NewInstance: TObject; override;
    property RefCount: Integer read FRefCount;
  end;
  TInterfacedClass = class of TInterfacedObject;

  /// Sayacı tutulmayan interface desteği
  TNoRefCountObject = class(TObject, IInterface)
  protected
    function QueryInterface(const IID: TGUID; out Obj): HRESULT; stdcall;
    function _AddRef: Integer; stdcall;
    function _Release: Integer; stdcall;
  end;

  /// array of const elemanı
  PVarArrayBound = ^TVarArrayBound;
  TVarArrayBound = record
    ElementCount, LowBound: Integer;
  end;
  TVarArrayBoundArray = array[0..0] of TVarArrayBound;
  PVarArrayBoundArray = ^TVarArrayBoundArray;
  TVarArrayCoorArray = array[0..0] of Integer;
  PVarArrayCoorArray = ^TVarArrayCoorArray;
  PVarArray = ^TVarArray;
  TVarArray = record
    DimCount, Flags: Word;
    ElementSize, LockCount: Integer;
    Data: Pointer;
    Bounds: TVarArrayBoundArray;
  end;
  PVarRecord = ^TVarRecord;
  TVarRecord = record
    PRecord, RecInfo: Pointer;
  end;
  /// Variant'ın bellekteki hali: 2 bayt tür, 8. bayttan başlayan değer
  PVarData = ^TVarData;
  TVarData = packed record
    case Integer of
      0: (VType: TVarType;
          Reserved1, Reserved2, Reserved3: Word;
          case Integer of
            2: (VSmallInt: SmallInt);
            3: (VInteger: Integer);
            4: (VSingle: Single);
            5: (VDouble: Double);
            6: (VCurrency: Currency);
            7: (VDate: TDateTime);
            8: (VOleStr: PWideChar);
            9: (VDispatch: Pointer);
            10: (VError: HRESULT);
            11: (VBoolean: WordBool);
            13: (VUnknown: Pointer);
            16: (VShortInt: ShortInt);
            17: (VByte: Byte);
            18: (VWord: Word);
            19: (VUInt32: UInt32);
            -1: (VLongWord: Cardinal);
            20: (VInt64: Int64);
            21: (VUInt64: UInt64);
            36: (VRecord: TVarRecord);
            $100: (VString: Pointer);
            $101: (VAny: Pointer);
            $102: (VUString: Pointer);
            $2000: (VArray: PVarArray);
            $4000: (VPointer: Pointer));
      1: (RawData: array[0..3] of Integer);
      2: (_R: Word; VWords: array[0..6] of Word);
      3: (_B: Word; VBytes: array[0..13] of Byte);
      4: (_L: Integer; VLongs: array[0..2] of Integer);
  end;

  PDynArrayTypeInfo = ^TDynArrayTypeInfo;
  TDynArrayTypeInfo = packed record
    kind: TTypeKind;
    name: Byte;
    elSize: Integer;
    elType: ^PDynArrayTypeInfo;
    varType: Integer;
  end;

  PVarRec = ^TVarRec;
  TVarRec = record
    case Integer of
      0: (case Byte of
            0: (VInteger: Integer);
            1: (VBoolean: Boolean);
            2: (VChar: AnsiChar);
            3: (VExtended: PExtended);
            4: (VString: PShortString);
            5: (VPointer: Pointer);
            6: (VPChar: PAnsiChar);
            7: (VObject: TObject);
            8: (VClass: TClass);
            9: (VWideChar: WideChar);
            10: (VPWideChar: PWideChar);
            11: (VAnsiString: Pointer);
            12: (VCurrency: PCurrency);
            13: (VVariant: PVariant);
            14: (VInterface: Pointer);
            15: (VWideString: Pointer);
            16: (VInt64: PInt64);
            17: (VUnicodeString: Pointer));
      1: (_Reserved1: Integer;
          VType: Byte);
  end;

  PResStringRec = ^string;

  PExceptionRecord = ^TExceptionRecord;
  TExceptionRecord = record
    ExceptionCode: Cardinal;
    ExceptionFlags: Cardinal;
    ExceptionRecord: PExceptionRecord;
    ExceptionAddress: Pointer;
    NumberParameters: Cardinal;
    ExceptAddr: Pointer;
    ExceptObject: Pointer;
  end;

const
  vtInteger = 0;
  vtBoolean = 1;
  vtChar = 2;
  vtExtended = 3;
  vtString = 4;
  vtPointer = 5;
  vtPChar = 6;
  vtObject = 7;
  vtClass = 8;
  vtWideChar = 9;
  vtPWideChar = 10;
  vtAnsiString = 11;
  vtCurrency = 12;
  varEmpty = 0;
  varNull = 1;
  varSmallint = 2;
  varInteger = 3;
  varSingle = 4;
  varDouble = 5;
  varCurrency = 6;
  varDate = 7;
  varOleStr = 8;
  varDispatch = 9;
  varError = 10;
  varBoolean = 11;
  varVariant = 12;
  varUnknown = 13;
  varShortInt = 16;
  varByte = 17;
  varWord = 18;
  varLongWord = 19;
  varUInt32 = 19;
  varInt64 = 20;
  varUInt64 = 21;
  varRecord = 36;
  varStrArg = $48;
  varObject = $49;
  varUStrArg = $4A;
  varString = $100;
  varAny = $101;
  varUString = $102;
  varTypeMask = $FFF;
  varArray = $2000;
  varByRef = $4000;
  opAdd = 0;
  opSubtract = 1;
  opMultiply = 2;
  opDivide = 3;
  opIntDivide = 4;
  opModulus = 5;
  opShiftLeft = 6;
  opShiftRight = 7;
  opAnd = 8;
  opOr = 9;
  opXor = 10;
  opCompare = 11;
  opNegate = 12;
  opNot = 13;
  opCmpEQ = 14;
  opCmpNE = 15;
  opCmpLT = 16;
  opCmpLE = 17;
  opCmpGT = 18;
  opCmpGE = 19;
  vtVariant = 13;
  vtInterface = 14;
  vtWideString = 15;
  vtInt64 = 16;
  vtUnicodeString = 17;

  S_OK = 0;
  E_NOINTERFACE = HRESULT($80004002);

  Pi = 3.1415926535897932385;
  sLineBreak = #13#10;

  feeINVALID = 1;
  feeDIVBYZERO = 4;
  feeOVERFLOW = 8;
  feeUNDERFLOW = 16;
  feeINEXACT = 32;

  cInfinity = 1.0 / 0.0;
  cNInfinity = -1.0 / 0.0;
  cNaN = 0.0 / 0.0;

type
  TRuntimeError = (reNone, reOutOfMemory, reInvalidPtr, reDivByZero, reRangeError, reIntOverflow,
    reInvalidOp, reZeroDivide, reOverflow, reUnderflow, reInvalidCast, reAccessViolation,
    rePrivInstruction, reControlBreak, reStackOverflow, reVarTypeCast, reVarInvalidOp, reVarDispatch,
    reVarArrayCreate, reVarNotArray, reVarArrayBounds, reAssertionFailed, reExternalException,
    reIntfCastError, reSafeCallError, reMonitorNotLocked, reNoMonitorSupport);

procedure Error(ErrorCode: TRuntimeError);

procedure MoveChars(const Source; var Dest; Length: Integer);
procedure MonitorEnter(const AObject: TObject);
procedure MonitorExit(const AObject: TObject);
function MonitorTryEnter(const AObject: TObject): Boolean;

{ WASM'da işlemcinin ondalık hata bayrakları yoktur. }
procedure FClearExcept;
procedure FCheckExcept;
procedure FRaiseExcept(Excepts: Cardinal; CheckExceptionMask: Boolean = True);

function Pos(const SubStr, Str: string; Offset: Integer = 1): Integer; overload;
function StringOfChar(Ch: Char; Count: Integer): string; overload;
function UpCase(Ch: Char): Char; overload;
function UpCase(Ch: AnsiChar): AnsiChar; overload;
function Pos(const SubStr, Str: RawByteString; Offset: Integer = 1): Integer; overload;
function StringOfChar(Ch: AnsiChar; Count: Integer): AnsiString; overload;
function StringCodePage(const S: string): Word; overload;
function StringCodePage(const S: RawByteString): Word; overload;
function StringElementSize(const S: string): Word; overload;
function StringElementSize(const S: RawByteString): Word; overload;
function StringRefCount(const S: string): Integer; overload;
function StringRefCount(const S: RawByteString): Integer; overload;
procedure SetCodePage(var S: RawByteString; CodePage: Word; Convert: Boolean = True);
procedure SetAnsiString(Dest: PAnsiString; Source: PAnsiChar; Length: Integer; CodePage: Word); overload;
procedure SetAnsiString(Dest: PAnsiString; Source: PWideChar; Length: Integer; CodePage: Word); overload;
function UTF8Encode(const S: string): RawByteString; overload;
function UTF8Encode(const S: RawByteString): RawByteString; overload;
function UTF8Decode(const S: RawByteString): string;
function UTF8ToString(const S: RawByteString): string; overload;
function UTF8ToString(const S: PAnsiChar): string; overload;
function UTF8ToString(const S: ShortString): string; overload;
function UTF8ToString(const S: array of AnsiChar): string; overload;
function UTF8ToString(const S: array of Byte): string; overload;
function UTF8ToUnicodeString(const S: RawByteString): string; overload;
function UTF8ToUnicodeString(const S: PAnsiChar): string; overload;
function UTF8ToWideString(const S: RawByteString): string;
function AnsiToUtf8(const S: string): RawByteString;
function Utf8ToAnsi(const S: RawByteString): string;
function UnicodeToUtf8(Dest: PAnsiChar; MaxDestBytes: Cardinal; Source: PWideChar; SourceChars: Cardinal): Cardinal;
function Utf8ToUnicode(Dest: PWideChar; MaxDestChars: Cardinal; Source: PAnsiChar; SourceBytes: Cardinal): Cardinal;
procedure SetString(out S: string; Buffer: PChar; Len: Integer); overload;
procedure SetString(out S: AnsiString; Buffer: PAnsiChar; Len: Integer); overload;
procedure SetString(out S: UTF8String; Buffer: PAnsiChar; Len: Integer); overload;
procedure SetString(out S: RawByteString; Buffer: PAnsiChar; Len: Integer); overload;
procedure SetString(out S: ShortString; Buffer: PAnsiChar; Len: Integer); overload;
procedure SetString(out S: string; Buffer: PAnsiChar; Len: Integer); overload; inline;
procedure _SetAnsi(out S: string; Buffer: PAnsiChar; Len: Integer);

type
  TRandom32Proc = function: UInt32;
  TRandomizeProc = procedure(NewSeed: UInt64);

function DefaultRandom32: UInt32;
procedure DefaultRandomize(NewSeed: UInt64);

var
  RandSeed: Integer = 0;
  Random32Proc: TRandom32Proc = DefaultRandom32;
  RandomizeProc: TRandomizeProc = DefaultRandomize;

/// Windows'taki gibi; uses satırında birim gerekmez
function GetTickCount: Cardinal;
function GetTickCount64: UInt64;
function _Tick: Double; external 'wasmbuilder' name 'tick';
procedure Randomize;
function Random(const ARange: Integer): Integer; overload;
function Random: Extended; overload;

procedure UniqueString(var S: string); overload;
procedure UniqueString(var S: AnsiString); overload;

function LoadResString(ResStringRec: PResStringRec): string;

/// except bölümünde işlenmekte olan nesne
function ExceptObject: TObject;
function ExceptAddr: Pointer;
function ReturnAddress: Pointer;
/// Nesneyi except bölümünden devralır: bölüm bitince yıkılmaz
function AcquireExceptionObject: Pointer;
procedure ReleaseExceptionObject;

/// Henüz bırakılmamış bellek bloğu sayısı (sızıntı aramak için)
function HeapBlockCount: Integer;

function _Alloc(Size: Integer): Integer;
procedure _Free(P: Integer);
procedure _Move(Src, Dst, Count: Integer);
procedure _FillChar(Dst, Count, Value: Integer);

function _AddRef(P: Integer): Integer;
procedure _StrRelease(P: Integer);
procedure _StrAssign(Dst, P: Integer);
function _StrNew(Len: Integer): Integer;
function _StrUnique(P: Integer): Integer;
function _StrUniqueAt(Dst: Integer): Integer;
function _StrJoin(A, B: Integer): Integer;
function _StrJoinChar(A, Ch: Integer): Integer;
function _StrCat(A, B: Integer): Integer;
function _StrCatChar(A, Ch: Integer): Integer;
function _StrFromChar(Ch: Integer): Integer;
function _StrFromPChar(P: Integer): Integer;
function _StrFromBuf(P, Max: Integer): Integer;
function _PCharOf(P: Integer): Integer;
function AtomicCmpExchange(var Target: Pointer; NewValue, Comparand: Pointer): Pointer; overload;
function AtomicCmpExchange(var Target: Integer; NewValue, Comparand: Integer): Integer; overload;
function AtomicExchange(var Target: Pointer; Value: Pointer): Pointer; overload;
function AtomicExchange(var Target: Integer; Value: Integer): Integer; overload;
function AtomicIncrement(var Target: Integer; Value: Integer = 1): Integer; overload;
function AtomicIncrement(var Target: Int64; Value: Int64 = 1): Int64; overload;
function AtomicDecrement(var Target: Integer; Value: Integer = 1): Integer; overload;
function AtomicDecrement(var Target: Int64; Value: Int64 = 1): Int64; overload;

procedure GetMem(var P; Size: NativeInt);
function GetMemory(Size: NativeInt): Pointer;
function AllocMem(Size: NativeInt): Pointer;
procedure FreeMem(P: Pointer; Size: NativeInt = -1);
function FreeMemory(P: Pointer): Integer;
procedure ReallocMem(var P; Size: NativeInt);
function ReallocMemory(P: Pointer; Size: NativeInt): Pointer;
function _NewMem(Size: Integer): Integer;
function _NewRaw(Size: Integer): Integer;
procedure _DisposeMem(P, Info: Integer);
procedure _DisposeRaw(P, Size: Integer);

function _ToUtf8(Src: PChar; Count: Integer; Dst: PByte; Room: Integer): Integer;
function _FromUtf8(Src: PByte; Count: Integer; Dst: PChar; Room: Integer; Strict: Boolean): Integer;
function LocaleCharsFromUnicode(CodePage, Flags: Cardinal; UnicodeStr: PWideChar; UnicodeStrLen: Integer;
  LocaleStr: PAnsiChar; LocaleStrLen: Integer; DefaultChar: PAnsiChar; UsedDefaultChar: Pointer): Integer;
function UnicodeFromLocaleChars(CodePage, Flags: Cardinal; LocaleStr: PAnsiChar; LocaleStrLen: Integer;
  UnicodeStr: PWideChar; UnicodeStrLen: Integer): Integer;

function Lo(X: Integer): Byte; overload;
function Lo(X: Int64): Byte; overload;
function Hi(X: Integer): Byte; overload;
function Hi(X: Int64): Byte; overload;
function Swap(X: Word): Word; overload;
function Swap(X: Integer): Integer; overload;

function _SetBit(V: Integer): Integer;
function _SetBits(Lo, Hi: Integer): Integer;
procedure _SetAdd(Dest, V, Size: Integer);
procedure _SetAddRange(Dest, Lo, Hi, Size: Integer);
function _SetConv(Src, SrcSize, SrcBase, DstSize, DstBase: Integer): Integer;
procedure _SetUnion(Dest, A, B, Size: Integer);
procedure _SetCommon(Dest, A, B, Size: Integer);
procedure _SetMinus(Dest, A, B, Size: Integer);
function _SetEqual(A, B, Size: Integer): Boolean;
function _SetInside(A, B, Size: Integer): Boolean;
function _PCharLen(P, Size: Integer): Integer;
function _StrEqual(A, B: Integer): Boolean;
function _StrCompare(A, B: Integer): Integer;
function _AnsiNew(Len, CP: Integer): Integer;
function _AnsiUnique(P: Integer): Integer;
function _AnsiUniqueAt(Dst: Integer): Integer;
function _AnsiJoin(A, B: Integer): Integer;
function _AnsiCat(A, B: Integer): Integer;
function _AnsiFromChar(Ch, CP: Integer): Integer;
function _AnsiFromBuf(P, Max, CP: Integer): Integer;
function _AnsiFromShort(P, CP: Integer): Integer;
function _ShortBuf(A, Max: Integer): Integer;
procedure _ShortDelete(P, Index, Count: Integer);
procedure _ShortInsert(P, Src, Index, Max: Integer);
function _AnsiCompare(A, B: Integer): Integer;
function _AnsiCopy(P, Index, Count: Integer): Integer;
function _AnsiSetLength(P, Len, CP: Integer): Integer;
function _AnsiDelete(P, Index, Count: Integer): Integer;
function _AnsiInsert(P, Src, Index: Integer): Integer;
function _StrCopy(P, Index, Count: Integer): Integer;
function _StrSetLength(P, Len: Integer): Integer;
function _StrDelete(P, Index, Count: Integer): Integer;
function _StrInsert(P, Src, Index: Integer): Integer;

function _ArrNew(Info, ElemSize, Len: Integer): Integer;
procedure _ArrRelease(P, Info: Integer);
procedure _ArrAssign(Dst, P, Info: Integer);
function _ArrSetLength(P, Len, Info: Integer): Integer;
function _ArrSetLength2(P, Len, Len2, Info: Integer): Integer;
function _ArrCopy(P, Start, Count, Info, ElemSize: Integer): Integer;
function _ArrConcat(A, B, Info, ElemSize: Integer): Integer;
function _ArrDelete(P, Index, Count, Info: Integer): Integer;
function _ArrInsert(P, Src, Index, Info: Integer): Integer;

function _CurMul(A, B: Int64): Int64;
function _CurDiv(A, B: Int64): Int64;
function _CurRound(A: Int64): Int64;

function _NewObj(Cls: Integer): Integer;
procedure _AfterNew(P: Integer);
procedure _DestroyObj(P: Integer);
function _EnterExcept(P: Integer): Integer;
procedure _LeaveExcept(P, Prev: Integer);
function _IsClass(P, Cls: Integer): Boolean;
function _AsClass(P, Cls: Integer): Integer;
function _IntfToObj(P: Integer): Integer;
function _IntfToClass(P, Cls: Integer): Integer;
function _IntfIsClass(P, Cls: Integer): Boolean;
function _IntfAsClass(P, Cls: Integer): Integer;
function _ObjAsIntf(P: Integer; const IID: TGUID): Integer;
function _IntfAsIntf(P: Integer; const IID: TGUID): Integer;
function _NextSerial: Integer;
function _AsyncNew(Size, Code: Integer): Integer;
function _AsyncResume(F: Integer): Integer;
function _IntfAddRef(P: Integer): Integer;
procedure _IntfRelease(P: Integer);
procedure _IntfAssign(Dst, P: Integer);
function _MakeRef(Code, Data, IsFrame: Integer): Integer;
procedure _RefRelease(P: Integer);
procedure _RefAssign(Dst, P: Integer);
function _NewFrame(Size, Info, Link: Integer): Integer;
procedure _FrameRelease(P: Integer);

procedure _Finalize(P, Info: Integer);
function StringToOleStr(const Source: string): PWideChar; overload;
function StringToOleStr(const Source: RawByteString): PWideChar; overload;
function _RangeChk(const V, Lo, Hi: Int64): Int64;

type
  TVarTextFunc = function(P: Pointer): string;
var
  // Variant'ın Format içindeki hali; System.Variants kullanılıyorsa dolar
  _VarText: TVarTextFunc = nil;

procedure _AddRefAll(P, Info: Integer);
procedure _CopyManaged(Dst, Src, Info: Integer);
procedure _MoveManaged(Dst, Src, Info: Integer);

// Değerin TypeInfo'su üzerinden kopyalama ve bırakma (TypeInfo düzeni: WC.CodeGen, RttiAddr)
procedure InitializeArray(P, TypeInfo: Pointer; Count: NativeUInt);
procedure FinalizeArray(P, TypeInfo: Pointer; Count: NativeUInt);
procedure CopyArray(Dest, Source, TypeInfo: Pointer; Count: NativeInt);
procedure MoveArray(Dest, Source, TypeInfo: Pointer; Count: NativeInt);
procedure InitializeRecord(P, TypeInfo: Pointer);
procedure FinalizeRecord(P, TypeInfo: Pointer);
procedure CopyRecord(Dest, Source, TypeInfo: Pointer);
function DynArrayIndex(P: Pointer; const Indices: array of Integer; TypInfo: Pointer): Pointer;
function IsDynArrayRectangular(const DynArray: Pointer; typeInfo: Pointer): Boolean;
function DynArrayBounds(const DynArray: Pointer; typeInfo: Pointer): TBoundArray;
function DynArraySize(A: Pointer): NativeInt;
function DynArrayDim(TypeInfo: Pointer): Integer;
procedure DynArrayClear(var A: Pointer; TypeInfo: Pointer);
procedure DynArrayAssign(var Dest: Pointer; Source, TypeInfo: Pointer);
procedure DynArraySetLength(var A: Pointer; TypeInfo: Pointer; DimCnt: NativeInt; LengthVec: PInteger);
procedure DynArrayCopy(var Result: Pointer; A, TypeInfo: Pointer);
procedure DynArrayCopyRange(var Result: Pointer; A, TypeInfo: Pointer; Index, Count: NativeInt);
function UTF8IdentToString(const Name: PShortString): string;
function UTF8IdentStringCompare(const Name1: PShortString; const Name2: string): Boolean;
function UTF8IdentIdentCompare(const Name1, Name2: PShortString): Boolean;
function UTF8IdentLength(const Name: string): Integer;

function Power10(val: Extended; power: Integer): Extended;

function _ExtDigits(V: Double; Precision, Decimals: Integer; D: PChar; out Exp: Integer;
  out Neg: Boolean): Integer;
function _CurDigits(V: Int64; Decimals: Integer; D: PChar; out Exp: Integer;
  out Neg: Boolean): Integer;
function _ValInt(const S: string; Max: Int64; out Code: Integer): Int64;
function _ValUInt64(const S: string; out Code: Integer): UInt64;
function _ValExt(const S: string; out Code: Integer): Extended;
function _StrUInt(V: UInt64; Width: Integer): string;
function _StrUInt32(V: Cardinal; Neg: Boolean): string;
function _StrInt(V: Int64; Width: Integer): string;
function _StrExt(V: Extended; Width, Decimals: Integer): string;
function _StrCur(V: Int64; Width, Decimals: Integer): string;

implementation

{ --- bellek --- }

const
  // WC.CodeGen.pas (InlineMem) bu değerleri ve FreeList düzenini bilir
  HEADER = 16;
  SMALL_MAX = 1024;

var
  // Her boy sınıfı için boş blokların zinciri
  FreeList: array[0..159] of Integer;
  HeapTop: Integer;
  EmptyChar: Integer;

{ Boy sınıfları: 1 KB'a kadar 16'nın katları, sonra her iki katına çıkışta 4
  basamak. Toplam: sınıfın başlık dahil bayt sayısı. }
function SizeClass(Need: Integer; out Total: Integer): Integer;
var
  Step, N: Integer;
begin
  if Need <= SMALL_MAX then
  begin
    Result := (Need + 15) div 16;
    Total := Result * 16;
    Exit;
  end;
  Result := SMALL_MAX div 16;
  Total := SMALL_MAX;
  Step := SMALL_MAX div 4;
  N := 0;
  while Total < Need do
  begin
    Inc(Total, Step);
    Inc(Result);
    Inc(N);
    if N = 4 then
    begin
      N := 0;
      Step := Step * 2;
    end;
  end;
end;

/// Hazır boş blok yoksa veya blok büyükse. Ayrı durur: _Alloc kısa kalır, yığında yer açmaz
function AllocSlow(Size: Integer): Integer;
var
  Cls, Total, Have, Want: Integer;
begin
  if (Size < 0) or (Size > 1500000000) then
    raise EOutOfMemory.Create('');
  Cls := SizeClass(Size + HEADER, Total);
  Result := FreeList[Cls];
  if Result <> 0 then
    FreeList[Cls] := PInteger(Result)^
  else
  begin
    if HeapTop = 0 then
      HeapTop := __HeapBase;
    Have := __MemSize;
    // Adresler 2 GB'ı geçmesin: Integer taşardı
    if Total > MaxInt - 65536 - HeapTop then
      raise EOutOfMemory.Create('');
    Want := (HeapTop + Total + 65535) div 65536 - Have;
    if Want > 0 then
    begin
      // Sık sık büyütmemek için toplamın sekizde biri kadar fazla istenir
      if (Want < Have div 8) and (Have < 28000) and (__MemGrow(Have div 8) >= 0) then
        Want := 0;
      if (Want > 0) and (__MemGrow(Want) < 0) then
        raise EOutOfMemory.Create('');
    end;
    Result := HeapTop + HEADER;
    Inc(HeapTop, Total);
    PInteger(Result - 16)^ := Cls;
    PInteger(Result - 12)^ := Total - HEADER;
  end;
  PInteger(Result - 8)^ := 1;
end;

/// Sayacı 1 olan yeni blok; içeriği temizlenmez
function _Alloc(Size: Integer): Integer;
var
  Cls: Integer;
begin
  // Kısa yol: küçük ve bırakılmış bir blok hazır
  if Cardinal(Size) <= SMALL_MAX - HEADER then
  begin
    Cls := (Size + HEADER + 15) shr 4; // SizeClass ile aynı
    Result := FreeList[Cls];
    if Result <> 0 then
    begin
      FreeList[Cls] := PInteger(Result)^;
      PInteger(Result - 8)^ := 1;
      Exit;
    end;
  end;
  Result := AllocSlow(Size);
end;

procedure _Free(P: Integer);
var
  Cls: Integer;
begin
  Cls := PWord(P - 16)^; // üst yarısı AnsiString'in kod sayfası
  PInteger(P)^ := FreeList[Cls];
  FreeList[Cls] := P;
end;

function HeapBlockCount: Integer;
var
  P, I: Integer;
begin
  Result := 0;
  if HeapTop = 0 then
    Exit;
  P := __HeapBase;
  while P < HeapTop do
  begin
    Inc(Result);
    Inc(P, PInteger(P + 4)^ + HEADER);
  end;
  for I := 0 to 159 do
  begin
    P := FreeList[I];
    while P <> 0 do
    begin
      Dec(Result);
      P := PInteger(P)^;
    end;
  end;
end;

procedure MoveChars(const Source; var Dest; Length: Integer);
begin
  Move(Source, Dest, Length * 2);
end;

procedure _Move(Src, Dst, Count: Integer);
begin
  if Count > 0 then
    Move(PByte(Src)^, PByte(Dst)^, Count);
end;

procedure _FillChar(Dst, Count, Value: Integer);
begin
  if Count > 0 then
    FillChar(PByte(Dst)^, Count, Value);
end;

{ --- string --- }

function _AddRef(P: Integer): Integer;
var
  R: Integer;
begin
  Result := P;
  if P = 0 then
    Exit;
  R := PInteger(P - 8)^;
  if R > 0 then
    PInteger(P - 8)^ := R + 1;
end;

procedure _StrRelease(P: Integer);
var
  R: Integer;
begin
  if P = 0 then
    Exit;
  R := PInteger(P - 8)^;
  if R = 1 then
    _Free(P)
  else if R > 0 then
    PInteger(P - 8)^ := R - 1;
end;

procedure _StrAssign(Dst, P: Integer);
var
  Old: Integer;
begin
  Old := PInteger(Dst)^;
  PInteger(Dst)^ := P;
  _StrRelease(Old);
end;

/// Len > 0 harflik blok; harfleri çağıran doldurur
function _StrNew(Len: Integer): Integer;
begin
  if Len > 700000000 then
    raise EOutOfMemory.Create('');
  Result := _Alloc(Len * 2 + 2);
  PInteger(Result - 4)^ := Len;
  PWord(Result + Len * 2)^ := 0;
end;

function _StrUnique(P: Integer): Integer;
var
  Len: Integer;
begin
  Result := P;
  if P = 0 then
    raise EAccessViolation.Create('');  // boş metnin harfi değiştirilemez
  if PInteger(P - 8)^ = 1 then
    Exit;
  Len := PInteger(P - 4)^;
  Result := _StrNew(Len);
  Move(PByte(P)^, PByte(Result)^, Len * 2);
  _StrRelease(P);
end;

function _StrUniqueAt(Dst: Integer): Integer;
begin
  Result := PInteger(Dst)^;
  if (Result <> 0) and (PInteger(Result - 8)^ = 1) then
    Exit;
  Result := _StrUnique(Result);
  PInteger(Dst)^ := Result;
end;

function _StrJoin(A, B: Integer): Integer;
var
  LA, LB: Integer;
begin
  if A = 0 then
    Exit(_AddRef(B));
  if B = 0 then
    Exit(_AddRef(A));
  LA := PInteger(A - 4)^;
  LB := PInteger(B - 4)^;
  Result := _StrNew(LA + LB);
  Move(PByte(A)^, PByte(Result)^, LA * 2);
  Move(PByte(B)^, PByte(Result + LA * 2)^, LB * 2);
end;

function _StrJoinChar(A, Ch: Integer): Integer;
var
  LA: Integer;
begin
  if A = 0 then
    Exit(_StrFromChar(Ch));
  LA := PInteger(A - 4)^;
  Result := _StrNew(LA + 1);
  Move(PByte(A)^, PByte(Result)^, LA * 2);
  PWord(Result + LA * 2)^ := Ch;
end;

/// A devralınır. Sonuna Extra harf sığacak biçimde döner, boyu yeni boydur.
function Grow(A, LA, Extra: Integer): Integer;
var
  Len: Integer;
begin
  Len := LA + Extra;
  if PInteger(A - 8)^ = 1 then
  begin
    if (Len + 1) * 2 <= PInteger(A - 12)^ then
    begin
      PInteger(A - 4)^ := Len;
      PWord(A + Len * 2)^ := 0;
      Exit(A);
    end;
    // Ekleme sürüyor olabilir: biraz boş yer bırakılır
    Result := _StrNew(Len + Len div 4);
    PInteger(Result - 4)^ := Len;
    PWord(Result + Len * 2)^ := 0;
  end
  else
    Result := _StrNew(Len);
  Move(PByte(A)^, PByte(Result)^, LA * 2);
  _StrRelease(A);
end;

/// A devralınır, B ödünçtür
function _StrCat(A, B: Integer): Integer;
var
  LA, LB: Integer;
begin
  if B = 0 then
    Exit(A);
  if A = 0 then
    Exit(_AddRef(B));
  LA := PInteger(A - 4)^;
  LB := PInteger(B - 4)^;
  Result := Grow(A, LA, LB);
  Move(PByte(B)^, PByte(Result + LA * 2)^, LB * 2);
end;

function _StrCatChar(A, Ch: Integer): Integer;
var
  LA: Integer;
begin
  if A = 0 then
    Exit(_StrFromChar(Ch));
  LA := PInteger(A - 4)^;
  Result := Grow(A, LA, 1);
  PWord(Result + LA * 2)^ := Ch;
end;

function _StrFromChar(Ch: Integer): Integer;
begin
  Result := _StrNew(1);
  PWord(Result)^ := Ch;
end;

function _StrFromBuf(P, Max: Integer): Integer;
var
  N: Integer;
begin
  N := 0;
  if P <> 0 then
    while (N < Max) and (PWord(P + N * 2)^ <> 0) do
      Inc(N);
  if N = 0 then
    Exit(0);
  Result := _StrNew(N);
  Move(PByte(P)^, PByte(Result)^, N * 2);
end;

function _StrFromPChar(P: Integer): Integer;
begin
  Result := _StrFromBuf(P, MaxInt);
end;

/// PChar(S): boş metinde de #0 ile biten bir yer göstermeli
function _PCharOf(P: Integer): Integer;
begin
  Result := P;
  if P = 0 then
    Result := Integer(@EmptyChar);
end;

{ --- tek iş parçacığında bölünmez işlemler --- }

function AtomicCmpExchange(var Target: Pointer; NewValue, Comparand: Pointer): Pointer;
begin
  Result := Target;
  if Result = Comparand then
    Target := NewValue;
end;

function AtomicCmpExchange(var Target: Integer; NewValue, Comparand: Integer): Integer;
begin
  Result := Target;
  if Result = Comparand then
    Target := NewValue;
end;

function AtomicExchange(var Target: Pointer; Value: Pointer): Pointer;
begin
  Result := Target;
  Target := Value;
end;

function AtomicExchange(var Target: Integer; Value: Integer): Integer;
begin
  Result := Target;
  Target := Value;
end;

function AtomicIncrement(var Target: Integer; Value: Integer): Integer;
begin
  Target := Target + Value;
  Result := Target;
end;

function AtomicIncrement(var Target: Int64; Value: Int64): Int64;
begin
  Target := Target + Value;
  Result := Target;
end;

function AtomicDecrement(var Target: Integer; Value: Integer): Integer;
begin
  Target := Target - Value;
  Result := Target;
end;

function AtomicDecrement(var Target: Int64; Value: Int64): Int64;
begin
  Target := Target - Value;
  Result := Target;
end;

{ --- UTF-8 --- }

/// Dst nil ise yalnızca gereken bayt sayısı; yer yetmezse 0
function _ToUtf8(Src: PChar; Count: Integer; Dst: PByte; Room: Integer): Integer;
var
  I, N: Integer;
  C: Cardinal;
begin
  Result := 0;
  I := 0;
  while I < Count do
  begin
    C := Ord(Src[I]);
    Inc(I);
    if (C >= $D800) and (C <= $DFFF) then
      if (C < $DC00) and (I < Count) and (Src[I] >= #$DC00) and (Src[I] <= #$DFFF) then
      begin
        C := $10000 + (C - $D800) shl 10 + Cardinal(Ord(Src[I]) - $DC00);
        Inc(I);
      end
      else
        C := $FFFD;
    if C < $80 then N := 1
    else if C < $800 then N := 2
    else if C < $10000 then N := 3
    else N := 4;
    if Dst <> nil then
    begin
      if Result + N > Room then
        Exit(0);
      case N of
        1: Dst[Result] := C;
        2: Dst[Result] := $C0 or (C shr 6);
        3: Dst[Result] := $E0 or (C shr 12);
      else
        Dst[Result] := $F0 or (C shr 18);
      end;
      if N = 4 then
        Dst[Result + 1] := $80 or ((C shr 12) and $3F);
      if N >= 3 then
        Dst[Result + N - 2] := $80 or ((C shr 6) and $3F);
      if N >= 2 then
        Dst[Result + N - 1] := $80 or (C and $3F);
    end;
    Inc(Result, N);
  end;
end;

/// Strict: bozuk bayt varsa 0. Değilse her bozuk bölüm U+FFFD olur
function _FromUtf8(Src: PByte; Count: Integer; Dst: PChar; Room: Integer; Strict: Boolean): Integer;
var
  I, J, N: Integer;
  B, C, Lo, Hi: Cardinal;
begin
  Result := 0;
  I := 0;
  while I < Count do
  begin
    B := Src[I];
    Inc(I);
    Lo := $80;
    Hi := $BF;
    N := 0;
    C := B;
    if B >= $80 then
      if (B >= $C2) and (B <= $DF) then
      begin
        N := 1;
        C := B and $1F;
      end
      else if (B >= $E0) and (B <= $EF) then
      begin
        N := 2;
        C := B and $0F;
        if B = $E0 then Lo := $A0;
        if B = $ED then Hi := $9F;
      end
      else if (B >= $F0) and (B <= $F4) then
      begin
        N := 3;
        C := B and $07;
        if B = $F0 then Lo := $90;
        if B = $F4 then Hi := $8F;
      end
      else
        C := $FFFFFFFF;
    for J := 1 to N do
    begin
      if (I >= Count) or (Src[I] < Lo) or (Src[I] > Hi) then
      begin
        C := $FFFFFFFF;
        Break;
      end;
      C := C shl 6 or (Src[I] and $3F);
      Inc(I);
      Lo := $80;
      Hi := $BF;
    end;
    if C = $FFFFFFFF then
    begin
      if Strict then
        Exit(0);
      C := $FFFD;
    end;
    N := 1 + Ord(C >= $10000);
    if Dst <> nil then
    begin
      if Result + N > Room then
        Exit(0);
      if N = 1 then
        Dst[Result] := Char(C)
      else
      begin
        Dst[Result] := Char($D800 + (C - $10000) shr 10);
        Dst[Result + 1] := Char($DC00 + (C - $10000) and $3FF);
      end;
    end;
    Inc(Result, N);
  end;
end;

/// Yalnızca UTF-8: öteki kod sayfaları TEncoding'dedir
function LocaleCharsFromUnicode(CodePage, Flags: Cardinal; UnicodeStr: PWideChar; UnicodeStrLen: Integer;
  LocaleStr: PAnsiChar; LocaleStrLen: Integer; DefaultChar: PAnsiChar; UsedDefaultChar: Pointer): Integer;
begin
  if CodePage <> CP_UTF8 then
    raise ENotSupportedException.Create('LocaleCharsFromUnicode');
  if LocaleStrLen = 0 then
    LocaleStr := nil;
  Result := _ToUtf8(UnicodeStr, UnicodeStrLen, PByte(LocaleStr), LocaleStrLen);
end;

function UnicodeFromLocaleChars(CodePage, Flags: Cardinal; LocaleStr: PAnsiChar; LocaleStrLen: Integer;
  UnicodeStr: PWideChar; UnicodeStrLen: Integer): Integer;
begin
  if CodePage <> CP_UTF8 then
    raise ENotSupportedException.Create('UnicodeFromLocaleChars');
  if UnicodeStrLen = 0 then
    UnicodeStr := nil;
  Result := _FromUtf8(PByte(LocaleStr), LocaleStrLen, UnicodeStr, UnicodeStrLen, Flags <> 0);
end;

{ --- elle ayrılan bellek --- }

function GetMemory(Size: NativeInt): Pointer;
begin
  if Size = 0 then
    Exit(nil);
  Result := Pointer(_Alloc(Size));
end;

procedure GetMem(var P; Size: NativeInt);
begin
  Pointer(P) := GetMemory(Size);
end;

function AllocMem(Size: NativeInt): Pointer;
begin
  Result := GetMemory(Size);
  _FillChar(Integer(Result), Size, 0);
end;

procedure FreeMem(P: Pointer; Size: NativeInt);
begin
  if P <> nil then
    _Free(Integer(P));
end;

function FreeMemory(P: Pointer): Integer;
begin
  FreeMem(P);
  Result := 0;
end;

function ReallocMemory(P: Pointer; Size: NativeInt): Pointer;
var
  Have: Integer;
begin
  if P = nil then
    Exit(GetMemory(Size));
  if Size = 0 then
  begin
    FreeMem(P);
    Exit(nil);
  end;
  Have := PInteger(Integer(P) - 12)^;
  if (Size <= Have) and (Size > Have div 4) then
    Exit(P);
  Result := GetMemory(Size);
  if Size < Have then
    Have := Size;
  _Move(Integer(P), Integer(Result), Have);
  FreeMem(P);
end;

procedure ReallocMem(var P; Size: NativeInt);
begin
  Pointer(P) := ReallocMemory(Pointer(P), Size);
end;

/// New, sayaçlı alanı olmayan tür: içerik belirsizdir. Küçük blokta memory.fill
/// ayırmanın kendisinden pahalı olduğu için sıfırlanmaz.
function _NewRaw(Size: Integer): Integer;
begin
  if Size = 0 then
    Exit(0);
  Result := _Alloc(Size);
end;

/// New, sayaçlı alanı olan tür: alanlar boş başlamalı
function _NewMem(Size: Integer): Integer;
begin
  if Size = 0 then
    Exit(0);
  Result := _Alloc(Size);
  _FillChar(Result, Size, 0);
end;

procedure _DisposeMem(P, Info: Integer);
begin
  if P = 0 then
    Exit;
  if Info <> 0 then
    _Finalize(P, Info);
  _Free(P);
end;

/// Dispose, sayaçlı alanı olmayan tür. Küçük boyda derleyici bunun yerine kısa yolu yazar.
procedure _DisposeRaw(P, Size: Integer);
begin
  if P <> 0 then
    _Free(P);
end;

function Lo(X: Integer): Byte;
begin
  Result := Byte(X);
end;

function Lo(X: Int64): Byte;
begin
  Result := Byte(X);
end;

function Hi(X: Integer): Byte;
begin
  Result := Byte(X shr 8);
end;

function Hi(X: Int64): Byte;
begin
  Result := Byte(X shr 8);
end;

function Swap(X: Word): Word;
begin
  Result := Word(X shl 8 or X shr 8);
end;

/// Yalnızca alt 16 bitin baytları yer değiştirir
function Swap(X: Integer): Integer;
begin
  Result := X and Integer($FFFF0000) or (X and $FF) shl 8 or (X shr 8) and $FF;
end;

{ --- kümeler: elemanlar kümenin ilk bitine göre numaralıdır --- }

function _SetBit(V: Integer): Integer;
begin
  if Cardinal(V) > 31 then
    Exit(0);
  Result := 1 shl V;
end;

function _SetBits(Lo, Hi: Integer): Integer;
begin
  Result := 0;
  if Lo < 0 then
    Lo := 0;
  if Hi > 31 then
    Hi := 31;
  while Lo <= Hi do
  begin
    Result := Result or (1 shl Lo);
    Inc(Lo);
  end;
end;

procedure _SetAdd(Dest, V, Size: Integer);
var
  P: PByte;
begin
  if Cardinal(V) >= Cardinal(Size * 8) then
    Exit;
  P := PByte(Dest + V shr 3);
  P^ := P^ or (1 shl (V and 7));
end;

procedure _SetAddRange(Dest, Lo, Hi, Size: Integer);
begin
  if Lo < 0 then
    Lo := 0;
  if Hi >= Size * 8 then
    Hi := Size * 8 - 1;
  while Lo <= Hi do
  begin
    _SetAdd(Dest, Lo, Size);
    Inc(Lo);
  end;
end;

var
  SetTemp: array[0..31] of Byte;

/// Kümeyi başka aralıklı kümeye çevirir; çağıran hemen kopyalar
function _SetConv(Src, SrcSize, SrcBase, DstSize, DstBase: Integer): Integer;
var
  I, J: Integer;
begin
  FillChar(SetTemp, SizeOf(SetTemp), 0);
  for I := 0 to SrcSize - 1 do
  begin
    J := I + (SrcBase - DstBase) div 8;
    if (J >= 0) and (J < DstSize) then
      SetTemp[J] := PByte(Src + I)^;
  end;
  Result := Integer(@SetTemp);
end;

procedure _SetUnion(Dest, A, B, Size: Integer);
var
  I: Integer;
begin
  for I := 0 to Size - 1 do
    PByte(Dest + I)^ := PByte(A + I)^ or PByte(B + I)^;
end;

procedure _SetCommon(Dest, A, B, Size: Integer);
var
  I: Integer;
begin
  for I := 0 to Size - 1 do
    PByte(Dest + I)^ := PByte(A + I)^ and PByte(B + I)^;
end;

procedure _SetMinus(Dest, A, B, Size: Integer);
var
  I: Integer;
begin
  for I := 0 to Size - 1 do
    PByte(Dest + I)^ := PByte(A + I)^ and not PByte(B + I)^;
end;

function _SetEqual(A, B, Size: Integer): Boolean;
var
  I: Integer;
begin
  for I := 0 to Size - 1 do
    if PByte(A + I)^ <> PByte(B + I)^ then
      Exit(False);
  Result := True;
end;

/// A'nın bütün elemanları B'de var
function _SetInside(A, B, Size: Integer): Boolean;
var
  I: Integer;
begin
  for I := 0 to Size - 1 do
    if PByte(A + I)^ and not PByte(B + I)^ <> 0 then
      Exit(False);
  Result := True;
end;

/// #0 ile biten metnin boyu; Size harfin bayt sayısı
function _PCharLen(P, Size: Integer): Integer;
begin
  Result := 0;
  if P = 0 then
    Exit;
  if Size = 1 then
    while PByte(P + Result)^ <> 0 do
      Inc(Result)
  else
    while PWord(P + Result * 2)^ <> 0 do
      Inc(Result);
end;

function _StrEqual(A, B: Integer): Boolean;
var
  N, I: Integer;
begin
  if A = B then
    Exit(True);
  if (A = 0) or (B = 0) then
    Exit(False);
  N := PInteger(A - 4)^;
  if N <> PInteger(B - 4)^ then
    Exit(False);
  // İkişer harf; tek boyda sondaki #0 da karşılaştırılır
  I := 0;
  while I < N do
  begin
    if PInteger(A + I * 2)^ <> PInteger(B + I * 2)^ then
      Exit(False);
    Inc(I, 2);
  end;
  Result := True;
end;

function _StrCompare(A, B: Integer): Integer;
var
  LA, LB, N, I: Integer;
begin
  if A = B then
    Exit(0);
  LA := 0;
  LB := 0;
  if A <> 0 then
    LA := PInteger(A - 4)^;
  if B <> 0 then
    LB := PInteger(B - 4)^;
  N := LA;
  if LB < N then
    N := LB;
  for I := 0 to N - 1 do
  begin
    Result := Integer(PWord(A + I * 2)^) - Integer(PWord(B + I * 2)^);
    if Result <> 0 then
      Exit;
  end;
  Result := LA - LB;
end;

function _StrCopy(P, Index, Count: Integer): Integer;
var
  Len: Integer;
begin
  Result := 0;
  if P = 0 then
    Exit;
  Len := PInteger(P - 4)^;
  if Index < 1 then
    Index := 0
  else
    Dec(Index);
  if (Index >= Len) or (Count <= 0) then
    Exit;
  if Count > Len - Index then
    Count := Len - Index;
  if Count = Len then
    Exit(_AddRef(P));
  Result := _StrNew(Count);
  Move(PByte(P + Index * 2)^, PByte(Result)^, Count * 2);
end;

/// P devralınır. Eklenen harfler #0'dır.
function _StrSetLength(P, Len: Integer): Integer;
var
  Old: Integer;
begin
  if Len <= 0 then
  begin
    _StrRelease(P);
    Exit(0);
  end;
  Old := 0;
  if P <> 0 then
    Old := PInteger(P - 4)^;
  if (P <> 0) and (PInteger(P - 8)^ = 1) and (Len <= 700000000) and
     ((Len + 1) * 2 <= PInteger(P - 12)^) then
  begin
    Result := P;
    PInteger(P - 4)^ := Len;
    PWord(P + Len * 2)^ := 0;
  end
  else
  begin
    Result := _StrNew(Len);
    if Old > Len then
      Old := Len;
    if Old > 0 then
      Move(PByte(P)^, PByte(Result)^, Old * 2);
    _StrRelease(P);
  end;
  if Len > Old then
    FillChar(PByte(Result + Old * 2)^, (Len - Old) * 2, 0);
end;

/// P devralınır
function _StrDelete(P, Index, Count: Integer): Integer;
var
  Len: Integer;
begin
  Result := P;
  if P = 0 then
    Exit;
  Len := PInteger(P - 4)^;
  if (Index < 1) or (Index > Len) or (Count <= 0) then
    Exit;
  Dec(Index);
  if Count > Len - Index then
    Count := Len - Index;
  if Count = Len then
  begin
    _StrRelease(P);
    Exit(0);
  end;
  Result := _StrUnique(P);
  Move(PByte(Result + (Index + Count) * 2)^, PByte(Result + Index * 2)^, (Len - Index - Count) * 2);
  PInteger(Result - 4)^ := Len - Count;
  PWord(Result + (Len - Count) * 2)^ := 0;
end;

/// P devralınır, Src ödünçtür. Src, P'nin kendisi olabilir.
function _StrInsert(P, Src, Index: Integer): Integer;
var
  Len, N: Integer;
begin
  if Src = 0 then
    Exit(P);
  if P = 0 then
    Exit(_AddRef(Src));
  Len := PInteger(P - 4)^;
  N := PInteger(Src - 4)^;
  if Index < 1 then
    Index := 1;
  if Index > Len + 1 then
    Index := Len + 1;
  Dec(Index);
  Result := _StrNew(Len + N);
  Move(PByte(P)^, PByte(Result)^, Index * 2);
  Move(PByte(Src)^, PByte(Result + Index * 2)^, N * 2);
  Move(PByte(P + Index * 2)^, PByte(Result + (Index + N) * 2)^, (Len - Index) * 2);
  _StrRelease(P);
end;

{ --- AnsiString ---
  Bloğun düzeni string ile aynıdır, harfler tek bayttır. Kod sayfası başlıktaki boy
  sınıfının üst yarısında durur (P - 14). }

function _AnsiNew(Len, CP: Integer): Integer;
begin
  Result := _Alloc(Len + 2);
  PWord(Result - 14)^ := CP;
  PInteger(Result - 4)^ := Len;
  PByte(Result + Len)^ := 0;
end;

function _AnsiUnique(P: Integer): Integer;
var
  Len: Integer;
begin
  Result := P;
  if P = 0 then
    raise EAccessViolation.Create('');
  if PInteger(P - 8)^ = 1 then
    Exit;
  Len := PInteger(P - 4)^;
  Result := _AnsiNew(Len, PWord(P - 14)^);
  Move(PByte(P)^, PByte(Result)^, Len);
  _StrRelease(P);
end;

function _AnsiUniqueAt(Dst: Integer): Integer;
begin
  Result := _AnsiUnique(PInteger(Dst)^);
  PInteger(Dst)^ := Result;
end;

function _AnsiJoin(A, B: Integer): Integer;
begin
  if A = 0 then
    Exit(_AddRef(B));
  Result := _AnsiCat(_AddRef(A), B);
end;

/// A devralınır, B ödünçtür. Sonuç A'nın kod sayfasındadır
function _AnsiCat(A, B: Integer): Integer;
var
  LA, LB, Len: Integer;
begin
  if B = 0 then
    Exit(A);
  if A = 0 then
    Exit(_AddRef(B));
  LA := PInteger(A - 4)^;
  LB := PInteger(B - 4)^;
  Len := LA + LB;
  if (PInteger(A - 8)^ = 1) and (Len + 1 <= PInteger(A - 12)^) then
    Result := A
  else
  begin
    Result := _AnsiNew(Len + Len div 4, PWord(A - 14)^);
    Move(PByte(A)^, PByte(Result)^, LA);
  end;
  Move(PByte(B)^, PByte(Result + LA)^, LB);
  PInteger(Result - 4)^ := Len;
  PByte(Result + Len)^ := 0;
  if Result <> A then
    _StrRelease(A);
end;

function _AnsiFromChar(Ch, CP: Integer): Integer;
begin
  Result := _AnsiNew(1, CP);
  PByte(Result)^ := Ch;
end;

/// #0'a veya Max bayta kadar
function _AnsiFromBuf(P, Max, CP: Integer): Integer;
var
  N: Integer;
begin
  N := 0;
  if P <> 0 then
    while (N < Max) and (PByte(P + N)^ <> 0) do
      Inc(N);
  if N = 0 then
    Exit(0);
  Result := _AnsiNew(N, CP);
  Move(PByte(P)^, PByte(Result)^, N);
end;

function _AnsiFromShort(P, CP: Integer): Integer;
var
  N: Integer;
begin
  N := PByte(P)^;
  if N = 0 then
    Exit(0);
  Result := _AnsiNew(N, CP);
  Move(PByte(P + 1)^, PByte(Result)^, N);
end;

var
  ShortTemp: array[0..255] of Byte;

/// string[Max] değeri; çağıran hemen kopyalar
function _ShortBuf(A, Max: Integer): Integer;
var
  N: Integer;
begin
  Result := Integer(@ShortTemp);
  N := 0;
  if A <> 0 then
    N := PInteger(A - 4)^;
  if N > Max then
    N := Max;
  PByte(Result)^ := N;
  if N > 0 then
    Move(PByte(A)^, PByte(Result + 1)^, N);
end;

procedure _ShortDelete(P, Index, Count: Integer);
var
  N: Integer;
begin
  N := PByte(P)^;
  if (Index < 1) or (Index > N) or (Count <= 0) then
    Exit;
  if Count > N - Index + 1 then
    Count := N - Index + 1;
  Move(PByte(P + Index + Count)^, PByte(P + Index)^, N - Index - Count + 1);
  PByte(P)^ := N - Count;
end;

procedure _ShortInsert(P, Src, Index, Max: Integer);
var
  S: Integer;
begin
  S := _AnsiInsert(_AnsiFromShort(P, 0), Src, Index);
  Move(PByte(_ShortBuf(S, Max))^, PByte(P)^, Max + 1);
  _StrRelease(S);
end;

function _AnsiCompare(A, B: Integer): Integer;
var
  LA, LB, N, I: Integer;
begin
  if A = B then
    Exit(0);
  LA := 0;
  LB := 0;
  if A <> 0 then
    LA := PInteger(A - 4)^;
  if B <> 0 then
    LB := PInteger(B - 4)^;
  N := LA;
  if LB < N then
    N := LB;
  for I := 0 to N - 1 do
  begin
    Result := Integer(PByte(A + I)^) - Integer(PByte(B + I)^);
    if Result <> 0 then
      Exit;
  end;
  Result := LA - LB;
end;

function _AnsiCopy(P, Index, Count: Integer): Integer;
var
  Len: Integer;
begin
  Result := 0;
  if P = 0 then
    Exit;
  Len := PInteger(P - 4)^;
  if Index < 1 then
    Index := 0
  else
    Dec(Index);
  if (Index >= Len) or (Count <= 0) then
    Exit;
  if Count > Len - Index then
    Count := Len - Index;
  if Count = Len then
    Exit(_AddRef(P));
  Result := _AnsiNew(Count, PWord(P - 14)^);
  Move(PByte(P + Index)^, PByte(Result)^, Count);
end;

/// P devralınır
function _AnsiSetLength(P, Len, CP: Integer): Integer;
var
  Old: Integer;
begin
  if Len <= 0 then
  begin
    _StrRelease(P);
    Exit(0);
  end;
  Old := 0;
  if P <> 0 then
  begin
    Old := PInteger(P - 4)^;
    CP := PWord(P - 14)^;
  end;
  if (P <> 0) and (PInteger(P - 8)^ = 1) and (Len + 1 <= PInteger(P - 12)^) then
  begin
    Result := P;
    PInteger(P - 4)^ := Len;
    PByte(P + Len)^ := 0;
  end
  else
  begin
    Result := _AnsiNew(Len, CP);
    if Old > Len then
      Old := Len;
    if Old > 0 then
      Move(PByte(P)^, PByte(Result)^, Old);
    _StrRelease(P);
  end;
  if Len > Old then
    FillChar(PByte(Result + Old)^, Len - Old, 0);
end;

/// P devralınır
function _AnsiDelete(P, Index, Count: Integer): Integer;
var
  Len: Integer;
begin
  Result := P;
  if P = 0 then
    Exit;
  Len := PInteger(P - 4)^;
  if (Index < 1) or (Index > Len) or (Count <= 0) then
    Exit;
  Dec(Index);
  if Count > Len - Index then
    Count := Len - Index;
  if Count = Len then
  begin
    _StrRelease(P);
    Exit(0);
  end;
  Result := _AnsiUnique(P);
  Move(PByte(Result + Index + Count)^, PByte(Result + Index)^, Len - Index - Count);
  PInteger(Result - 4)^ := Len - Count;
  PByte(Result + Len - Count)^ := 0;
end;

/// P devralınır, Src ödünçtür
function _AnsiInsert(P, Src, Index: Integer): Integer;
var
  Len, N: Integer;
begin
  if Src = 0 then
    Exit(P);
  if P = 0 then
    Exit(_AddRef(Src));
  Len := PInteger(P - 4)^;
  N := PInteger(Src - 4)^;
  if Index < 1 then
    Index := 1;
  if Index > Len + 1 then
    Index := Len + 1;
  Dec(Index);
  Result := _AnsiNew(Len + N, PWord(P - 14)^);
  Move(PByte(P)^, PByte(Result)^, Index);
  Move(PByte(Src)^, PByte(Result + Index)^, N);
  Move(PByte(P + Index)^, PByte(Result + Index + N)^, Len - Index);
  _StrRelease(P);
end;

function Pos(const SubStr, Str: RawByteString; Offset: Integer): Integer;
var
  I, J, N: Integer;
begin
  N := Length(SubStr);
  if (N = 0) or (Offset < 1) then
    Exit(0);
  for I := Offset to Length(Str) - N + 1 do
  begin
    J := 0;
    while (J < N) and (Str[I + J] = SubStr[J + 1]) do
      Inc(J);
    if J = N then
      Exit(I);
  end;
  Result := 0;
end;

function StringOfChar(Ch: AnsiChar; Count: Integer): AnsiString;
begin
  Result := '';
  if Count <= 0 then
    Exit;
  SetLength(Result, Count);
  FillChar(PAnsiChar(Result)^, Count, Ord(Ch));
end;

function UpCase(Ch: AnsiChar): AnsiChar;
begin
  Result := Ch;
  if (Ch >= 'a') and (Ch <= 'z') then
    Result := AnsiChar(Ord(Ch) - 32);
end;

function StringCodePage(const S: string): Word;
begin
  Result := 1200;
end;

function StringCodePage(const S: RawByteString): Word;
var
  A: AnsiString;
begin
  if S <> '' then
    Exit(PWord(Integer(Pointer(S)) - 14)^);
  A := 'x';
  Result := PWord(Integer(Pointer(A)) - 14)^;
end;

function StringElementSize(const S: string): Word;
begin
  Result := 2;
end;

function StringElementSize(const S: RawByteString): Word;
begin
  Result := 1;
end;

function StringRefCount(const S: string): Integer;
begin
  Result := 0;
  if S <> '' then
    Result := PInteger(Integer(Pointer(S)) - 8)^;
end;

function StringRefCount(const S: RawByteString): Integer;
begin
  Result := 0;
  if S <> '' then
    Result := PInteger(Integer(Pointer(S)) - 8)^;
end;

procedure SetCodePage(var S: RawByteString; CodePage: Word; Convert: Boolean);
var
  T: string;
  U: UTF8String;
  A: AnsiString;
begin
  if (S = '') or (StringCodePage(S) = CodePage) then
    Exit;
  if Convert then
  begin
    T := string(S);
    if CodePage = CP_UTF8 then
    begin
      U := UTF8String(T);
      S := U;
    end
    else
    begin
      A := AnsiString(T);
      S := A;
      if (S <> '') and (StringCodePage(S) <> CodePage) then
        raise ENotSupportedException.Create('SetCodePage');
    end;
    Exit;
  end;
  UniqueString(AnsiString(S));
  PWord(Integer(Pointer(S)) - 14)^ := CodePage;
end;

procedure SetAnsiString(Dest: PAnsiString; Source: PAnsiChar; Length: Integer; CodePage: Word);
var
  R: RawByteString;
begin
  SetString(R, Source, Length);
  SetCodePage(R, CodePage, False);
  Dest^ := R;
end;

procedure SetAnsiString(Dest: PAnsiString; Source: PWideChar; Length: Integer; CodePage: Word);
var
  S: string;
  R: RawByteString;
  U: UTF8String;
  A: AnsiString;
begin
  SetString(S, Source, Length);
  if CodePage = CP_UTF8 then
  begin
    U := UTF8String(S);
    R := U;
  end
  else
  begin
    A := AnsiString(S);
    R := A;
    if CodePage <> 0 then
      SetCodePage(R, CodePage, True);
  end;
  PRawByteString(Dest)^ := R;
end;

function UTF8Encode(const S: string): RawByteString;
begin
  Result := UTF8String(S);
end;

function UTF8Encode(const S: RawByteString): RawByteString;
begin
  Result := UTF8String(string(S));
end;

/// Baytlar, metnin kendi kod sayfası ne olursa olsun UTF-8 sayılır
function InfoOf(TypeInfo: Pointer): Integer;
begin
  Result := PInteger(Integer(TypeInfo) - 8)^;
end;

function SizeOfType(TypeInfo: Pointer): Integer;
begin
  Result := PInteger(Integer(TypeInfo) - 12)^;
end;

procedure InitializeArray(P, TypeInfo: Pointer; Count: NativeUInt);
begin
  if InfoOf(TypeInfo) <> 0 then
    FillChar(P^, Integer(Count) * SizeOfType(TypeInfo), 0);
end;

procedure FinalizeArray(P, TypeInfo: Pointer; Count: NativeUInt);
var
  I: Integer;
begin
  if InfoOf(TypeInfo) <> 0 then
    for I := 0 to Integer(Count) - 1 do
      _Finalize(Integer(P) + I * SizeOfType(TypeInfo), InfoOf(TypeInfo));
end;

procedure CopyArray(Dest, Source, TypeInfo: Pointer; Count: NativeInt);
var
  I: Integer;
begin
  if InfoOf(TypeInfo) = 0 then
    Move(Source^, Dest^, Count * SizeOfType(TypeInfo))
  else
    for I := 0 to Count - 1 do
      _CopyManaged(Integer(Dest) + I * SizeOfType(TypeInfo), Integer(Source) + I * SizeOfType(TypeInfo),
        InfoOf(TypeInfo));
end;

procedure MoveArray(Dest, Source, TypeInfo: Pointer; Count: NativeInt);
begin
  if Dest = Source then
    Exit;
  CopyArray(Dest, Source, TypeInfo, Count);
  FinalizeArray(Source, TypeInfo, Count);
end;

procedure InitializeRecord(P, TypeInfo: Pointer);
begin
  InitializeArray(P, TypeInfo, 1);
end;

procedure FinalizeRecord(P, TypeInfo: Pointer);
begin
  FinalizeArray(P, TypeInfo, 1);
end;

procedure CopyRecord(Dest, Source, TypeInfo: Pointer);
begin
  CopyArray(Dest, Source, TypeInfo, 1);
end;

function DynArraySize(A: Pointer): NativeInt;
begin
  Result := 0;
  if A <> nil then
    Result := PInteger(Integer(A) - 4)^;
end;

/// İç içe dizinin derinliği
function DynArrayDim(TypeInfo: Pointer): Integer;
var
  Info: Integer;
begin
  Result := 0;
  Info := InfoOf(TypeInfo);
  while (Info <> 0) and (PInteger(Info)^ = 2) do
  begin
    Inc(Result);
    Info := PInteger(Info + 8)^;
  end;
end;

/// İç içe dizinin elemanının adresi
function DynArrayIndex(P: Pointer; const Indices: array of Integer; TypInfo: Pointer): Pointer;
var
  I: Integer;
  T: PDynArrayTypeInfo;
begin
  Result := P;
  for I := 0 to High(Indices) do
  begin
    if I > 0 then
      Result := PPointer(Result)^;
    if (Result = nil) or (Indices[I] < 0) then
      Exit(nil);
    T := PDynArrayTypeInfo(Integer(TypInfo) + PByte(Integer(TypInfo) + 1)^);
    Inc(PByte(Result), Indices[I] * T.elSize);
    if T.elType <> nil then
      TypInfo := T.elType^;
  end;
end;

/// Bütün satırların boyu aynı mı
function IsDynArrayRectangular(const DynArray: Pointer; typeInfo: Pointer): Boolean;
var
  I, Level, Dim: Integer;
  Rows, Next: TArray<Integer>;
  Len: Integer;
  R, J: Integer;
begin
  Dim := DynArrayDim(typeInfo);
  Rows := [Integer(DynArray)];
  for Level := 2 to Dim do
  begin
    Next := nil;
    for R in Rows do
      for I := 0 to DynArraySize(Pointer(R)) - 1 do
        Next := Next + [PInteger(R + I * 4)^];
    Len := -1;
    for J in Next do
    begin
      if Len < 0 then
        Len := DynArraySize(Pointer(J));
      if DynArraySize(Pointer(J)) <> Len then
        Exit(False);
    end;
    Rows := Next;
  end;
  Result := True;
end;

/// Her boyutun son indisi
function DynArrayBounds(const DynArray: Pointer; typeInfo: Pointer): TBoundArray;
var
  I: Integer;
  P: Pointer;
begin
  SetLength(Result, DynArrayDim(typeInfo));
  P := DynArray;
  for I := 0 to High(Result) do
  begin
    if P = nil then
      Break; // boş dizide sınır 0 kalır
    Result[I] := DynArraySize(P) - 1;
    P := PPointer(P)^;
  end;
end;

procedure DynArrayClear(var A: Pointer; TypeInfo: Pointer);
begin
  _Finalize(Integer(@A), InfoOf(TypeInfo));
end;

procedure DynArrayAssign(var Dest: Pointer; Source, TypeInfo: Pointer);
begin
  _ArrAssign(Integer(@Dest), _AddRef(Integer(Source)), InfoOf(TypeInfo));
end;

procedure DynArraySetLength(var A: Pointer; TypeInfo: Pointer; DimCnt: NativeInt; LengthVec: PInteger);
begin
  if DimCnt = 1 then
    A := Pointer(_ArrSetLength(Integer(A), LengthVec^, InfoOf(TypeInfo)))
  else if DimCnt = 2 then
    A := Pointer(_ArrSetLength2(Integer(A), LengthVec^, PInteger(Integer(LengthVec) + 4)^, InfoOf(TypeInfo)))
  else
    raise ENotSupportedException.Create('DynArraySetLength');
end;

procedure DynArrayCopyRange(var Result: Pointer; A, TypeInfo: Pointer; Index, Count: NativeInt);
begin
  _ArrAssign(Integer(@Result), _ArrCopy(Integer(A), Index, Count, InfoOf(TypeInfo),
    PInteger(InfoOf(TypeInfo) + 4)^), InfoOf(TypeInfo));
end;

procedure DynArrayCopy(var Result: Pointer; A, TypeInfo: Pointer);
begin
  DynArrayCopyRange(Result, A, TypeInfo, 0, MaxInt);
end;

function UTF8IdentToString(const Name: PShortString): string;
begin
  Result := UTF8ToString(Name^);
end;

/// Adlarda büyük/küçük harf ayrımı yoktur
function FoldIdent(C: Char): Char;
begin
  Result := C;
  case Ord(C) of
    $41..$5A, $C0..$D6, $D8..$DE, $391..$3A9, $410..$42F: Inc(Result, 32);
    $100..$12F, $132..$137, $14A..$177: Result := Char(Ord(C) or 1);
    $139..$148, $179..$17E: Result := Char(Ord(C) + (Ord(C) and 1));
    $178: Result := #$00FF;
    $400..$40F: Inc(Result, 80);
  end;
end;

function UTF8IdentStringCompare(const Name1: PShortString; const Name2: string): Boolean;
var
  S: string;
  I: Integer;
begin
  S := UTF8IdentToString(Name1);
  Result := Length(S) = Length(Name2);
  if Result then
    for I := 1 to Length(S) do
      if (S[I] <> Name2[I]) and (FoldIdent(S[I]) <> FoldIdent(Name2[I])) then
        Exit(False);
end;

function UTF8IdentIdentCompare(const Name1, Name2: PShortString): Boolean;
begin
  Result := UTF8IdentStringCompare(Name1, UTF8IdentToString(Name2));
end;

function UTF8IdentLength(const Name: string): Integer;
begin
  Result := Length(UTF8String(Name));
end;

function _Utf8Text(P, Count: Integer): string;
var
  N: Integer;
begin
  Result := '';
  if Count <= 0 then
    Exit;
  N := _FromUtf8(PByte(P), Count, nil, 0, False);
  SetLength(Result, N);
  _FromUtf8(PByte(P), Count, PChar(Result), N, False);
end;

function UTF8Decode(const S: RawByteString): string;
begin
  Result := _Utf8Text(Integer(Pointer(S)), Length(S));
end;

function UTF8ToString(const S: RawByteString): string;
begin
  Result := _Utf8Text(Integer(Pointer(S)), Length(S));
end;

function UTF8ToString(const S: PAnsiChar): string;
begin
  Result := _Utf8Text(Integer(S), Length(S));
end;

function UTF8ToString(const S: ShortString): string;
begin
  Result := _Utf8Text(Integer(@S[1]), Length(S));
end;

function UTF8ToString(const S: array of AnsiChar): string;
var
  N: Integer;
begin
  N := 0;
  while (N <= High(S)) and (S[N] <> #0) do
    Inc(N);
  Result := _Utf8Text(Integer(@S[0]), N);
end;

function UTF8ToString(const S: array of Byte): string;
var
  N: Integer;
begin
  N := 0;
  while (N <= High(S)) and (S[N] <> 0) do
    Inc(N);
  Result := _Utf8Text(Integer(@S[0]), N);
end;

function UTF8ToUnicodeString(const S: RawByteString): string;
begin
  Result := UTF8ToString(S);
end;

function UTF8ToUnicodeString(const S: PAnsiChar): string;
begin
  Result := UTF8ToString(S);
end;

function UTF8ToWideString(const S: RawByteString): string;
begin
  Result := UTF8ToString(S);
end;

function AnsiToUtf8(const S: string): RawByteString;
begin
  Result := UTF8Encode(S);
end;

function Utf8ToAnsi(const S: RawByteString): string;
begin
  Result := UTF8ToString(S);
end;

/// Sonuç, sondaki #0 dahil bayt sayısıdır
function UnicodeToUtf8(Dest: PAnsiChar; MaxDestBytes: Cardinal; Source: PWideChar; SourceChars: Cardinal): Cardinal;
var
  N: Integer;
begin
  if Source = nil then
    Exit(0);
  N := _ToUtf8(Source, SourceChars, nil, 0);
  if Dest = nil then
    Exit(N + 1);
  if Cardinal(N) >= MaxDestBytes then
    raise ENotSupportedException.Create('UnicodeToUtf8');
  _ToUtf8(Source, SourceChars, PByte(Dest), MaxDestBytes);
  Dest[N] := #0;
  Result := N + 1;
end;

function Utf8ToUnicode(Dest: PWideChar; MaxDestChars: Cardinal; Source: PAnsiChar; SourceBytes: Cardinal): Cardinal;
var
  N: Integer;
begin
  if Source = nil then
    Exit(0);
  N := _FromUtf8(PByte(Source), SourceBytes, nil, 0, False);
  if Dest = nil then
    Exit(N + 1);
  if Cardinal(N) >= MaxDestChars then
    raise ENotSupportedException.Create('Utf8ToUnicode');
  _FromUtf8(PByte(Source), SourceBytes, Dest, MaxDestChars, False);
  Dest[N] := #0;
  Result := N + 1;
end;

procedure UniqueString(var S: AnsiString);
begin
  if S <> '' then
    _AnsiUniqueAt(Integer(@S));
end;

procedure SetString(out S: AnsiString; Buffer: PAnsiChar; Len: Integer);
begin
  SetLength(S, Len);
  if (Buffer <> nil) and (Len > 0) then
    Move(Buffer^, PAnsiChar(S)^, Len);
end;

procedure SetString(out S: UTF8String; Buffer: PAnsiChar; Len: Integer);
begin
  SetLength(S, Len);
  if (Buffer <> nil) and (Len > 0) then
    Move(Buffer^, PAnsiChar(S)^, Len);
end;

procedure SetString(out S: RawByteString; Buffer: PAnsiChar; Len: Integer);
begin
  SetLength(S, Len);
  if (Buffer <> nil) and (Len > 0) then
    Move(Buffer^, PAnsiChar(S)^, Len);
end;

procedure SetString(out S: ShortString; Buffer: PAnsiChar; Len: Integer);
begin
  if Len > 255 then
    Len := 255;
  SetLength(S, Len);
  if (Buffer <> nil) and (Len > 0) then
    Move(Buffer^, S[1], Len);
end;

{ --- nesne ---

  Sınıf değeri, sınıf tanımının adresidir (biçimi: WC.CodeGen, VMT_SLOTS).
  Nesnenin ilk alanı sınıfıdır. Interface değeri, nesnenin içindeki tablo
  alanının adresidir; tablonun ilk elemanı bu alanın nesnedeki yeridir. }

function _NewObj(Cls: Integer): Integer;
begin
  Result := Integer(TClass(Cls).NewInstance);
end;

procedure _AfterNew(P: Integer);
begin
  TObject(P).AfterConstruction;
end;

procedure _DestroyObj(P: Integer);
begin
  if P = 0 then
    __RunError(2);
  TObject(P).BeforeDestruction;
  TObject(P).Destroy;
  TObject(P).FreeInstance;
end;

var
  CurExcept: Integer;
  Acquired: array of Integer;

function ExceptObject: TObject;
begin
  Result := TObject(CurExcept);
end;

function ExceptAddr: Pointer;
begin
  Result := nil;
end;

function ReturnAddress: Pointer;
begin
  Result := nil;
end;

function AcquireExceptionObject: Pointer;
var
  N: Integer;
begin
  Result := Pointer(CurExcept);
  if CurExcept = 0 then
    Exit;
  N := Length(Acquired);
  SetLength(Acquired, N + 1);
  Acquired[N] := CurExcept;
end;

procedure ReleaseExceptionObject;
begin
  if Length(Acquired) > 0 then
    SetLength(Acquired, Length(Acquired) - 1);
end;

/// Bir except bölümü başlıyor; öncekini verir
function _EnterExcept(P: Integer): Integer;
begin
  Result := CurExcept;
  CurExcept := P;
end;

/// Bölüm bitti. P = 0: nesne yeniden fırlatıldı
procedure _LeaveExcept(P, Prev: Integer);
var
  I, N: Integer;
begin
  CurExcept := Prev;
  if P = 0 then
    Exit;
  N := Length(Acquired);
  for I := N - 1 downto 0 do
    if Acquired[I] = P then
    begin
      Acquired[I] := Acquired[N - 1];
      SetLength(Acquired, N - 1);
      Exit;
    end;
  _DestroyObj(P);
end;

function _IsClass(P, Cls: Integer): Boolean;
begin
  if P = 0 then
    Exit(False);
  P := PInteger(P)^;
  while P <> 0 do
  begin
    if P = Cls then
      Exit(True);
    P := PInteger(P)^;
  end;
  Result := False;
end;

function _AsClass(P, Cls: Integer): Integer;
begin
  if (P <> 0) and not _IsClass(P, Cls) then
    __RunError(3);
  Result := P;
end;

function _IntfToObj(P: Integer): Integer;
begin
  if P = 0 then
    Exit(0);
  Result := P - PInteger(PInteger(P)^)^;
end;

function _IntfToClass(P, Cls: Integer): Integer;
begin
  Result := _IntfToObj(P);
  if not _IsClass(Result, Cls) then
    Result := 0;
end;

function _IntfIsClass(P, Cls: Integer): Boolean;
begin
  Result := _IsClass(_IntfToObj(P), Cls);
end;

function _IntfAsClass(P, Cls: Integer): Integer;
begin
  Result := _AsClass(_IntfToObj(P), Cls);
end;

function _ObjAsIntf(P: Integer; const IID: TGUID): Integer;
begin
  Result := 0;
  if P = 0 then
    Exit;
  if not TObject(P).GetInterface(IID, Result) then
    __RunError(7);
end;

function _IntfAsIntf(P: Integer; const IID: TGUID): Integer;
begin
  Result := 0;
  if P = 0 then
    Exit;
  if IInterface(P).QueryInterface(IID, Result) <> 0 then
    __RunError(7);
end;

function _IntfAddRef(P: Integer): Integer;
begin
  if P <> 0 then
    IInterface(P)._AddRef;
  Result := P;
end;

procedure _IntfRelease(P: Integer);
begin
  if P <> 0 then
    IInterface(P)._Release;
end;

procedure _IntfAssign(Dst, P: Integer);
var
  Old: Integer;
begin
  Old := PInteger(Dst)^;
  PInteger(Dst)^ := P;
  _IntfRelease(Old);
end;

/// "reference to" değeri: 0 fonksiyon, 4 ilk parametresi, 8 ilk parametre blok mu
function _MakeRef(Code, Data, IsFrame: Integer): Integer;
begin
  Result := _Alloc(12);
  PInteger(Result)^ := Code;
  PInteger(Result + 4)^ := Data;
  PInteger(Result + 8)^ := IsFrame;
  if IsFrame <> 0 then
    _AddRef(Data);
end;

procedure _RefRelease(P: Integer);
var
  R: Integer;
begin
  if P = 0 then
    Exit;
  R := PInteger(P - 8)^ - 1;
  PInteger(P - 8)^ := R;
  if R > 0 then
    Exit;
  if PInteger(P + 8)^ <> 0 then
    _FrameRelease(PInteger(P + 4)^);
  _Free(P);
end;

procedure _RefAssign(Dst, P: Integer);
var
  Old: Integer;
begin
  Old := PInteger(Dst)^;
  PInteger(Dst)^ := P;
  _RefRelease(Old);
end;

/// Anonim fonksiyonun paylaştığı yerellerin bloğu
function _NewFrame(Size, Info, Link: Integer): Integer;
begin
  Result := _Alloc(Size);
  FillChar(PByte(Result)^, Size, 0);
  PInteger(Result)^ := _AddRef(Link);
  PInteger(Result + 4)^ := Info;
end;

procedure _FrameRelease(P: Integer);
var
  R, Link: Integer;
begin
  if P = 0 then
    Exit;
  R := PInteger(P - 8)^ - 1;
  PInteger(P - 8)^ := R;
  if R > 0 then
    Exit;
  if PInteger(P + 4)^ <> 0 then
    _Finalize(P, PInteger(P + 4)^);
  Link := PInteger(P)^;
  _Free(P);
  _FrameRelease(Link);
end;

constructor TObject.Create;
begin
end;

destructor TObject.Destroy;
begin
end;

procedure TObject.Free;
begin
  if Self <> nil then
    _DestroyObj(Integer(Self));
end;

procedure TObject.DisposeOf;
begin
  if Self <> nil then
    _DestroyObj(Integer(Self));
end;

var
  // JavaScript'ten çağrılan fonksiyonun oluşturduğu nesneleri tanımak için (yükleyici:
  // release). Nesnenin 4 bayt önünde durur; metin uzunluğuyla karışmasın diye büyüktür
  ObjSerial: Integer = $40000000;

function _NextSerial: Integer;
begin
  Inc(ObjSerial);
  Result := ObjSerial;
end;

class function TObject.NewInstance: TObject;
var
  P, Tab, I: Integer;
begin
  P := _Alloc(PInteger(Integer(Self) + 8)^);
  PInteger(P - 4)^ := ObjSerial;
  FillChar(PByte(P)^, PInteger(Integer(Self) + 8)^, 0);
  PInteger(P)^ := Integer(Self);
  Tab := PInteger(Integer(Self) + 16)^;
  if Tab <> 0 then
    for I := 1 to PInteger(Tab)^ do
      PInteger(P + PInteger(Tab + I * 8 - 4)^)^ := PInteger(Tab + I * 8)^;
  Result := TObject(P);
end;

procedure TObject.CleanupInstance;
var
  Info: Integer;
begin
  Info := PInteger(PInteger(Integer(Self))^ + 12)^;
  if Info <> 0 then
    _Finalize(Integer(Self), Info);
end;

procedure TObject.FreeInstance;
begin
  CleanupInstance;
  PInteger(Integer(Self) - 4)^ := 0;
  _Free(Integer(Self));
end;

procedure TObject.AfterConstruction;
begin
end;

procedure TObject.BeforeDestruction;
begin
end;

function TObject.ClassType: TClass;
begin
  if Self = nil then
    __RunError(2);
  Result := TClass(PInteger(Integer(Self))^);
end;

class function TObject.ClassName: string;
begin
  if Integer(Self) = 0 then
    __RunError(2);
  Result := PString(Integer(Self) + 4)^;
end;

class function TObject.ClassNameIs(const Name: string): Boolean;
var
  S: string;
  I: Integer;
begin
  S := ClassName;
  if Length(S) <> Length(Name) then
    Exit(False);
  for I := 1 to Length(S) do
    if (S[I] <> Name[I]) and (UpCase(S[I]) <> UpCase(Name[I])) then
      Exit(False);
  Result := True;
end;

class function TObject.ClassParent: TClass;
begin
  Result := TClass(PInteger(Integer(Self))^);
end;

class function TObject.InstanceSize: Integer;
begin
  Result := PInteger(Integer(Self) + 8)^;
end;

class function TObject.InheritsFrom(AClass: TClass): Boolean;
var
  P: Integer;
begin
  P := Integer(Self);
  while P <> 0 do
  begin
    if P = Integer(AClass) then
      Exit(True);
    P := PInteger(P)^;
  end;
  Result := False;
end;

class function TObject.UnitName: string;
begin
  Result := PString(Integer(Self) + 24)^;
end;

class function TObject.ClassInfo: Pointer;
begin
  Result := PPointer(Integer(Self) + 28)^;
end;

class function TObject.QualifiedClassName: string;
begin
  Result := UnitName + '.' + ClassName;
end;

function TObject.Equals(Obj: TObject): Boolean;
begin
  Result := Obj = Self;
end;

function TObject.GetHashCode: Integer;
begin
  Result := Integer(Self);
end;

function TObject.ToString: string;
begin
  Result := ClassName;
end;

/// Obj'ye interface'in payı alınmış adresi yazılır
function TObject.GetInterface(const IID: TGUID; out Obj): Boolean;
var
  Tab, I, P: Integer;
begin
  Tab := PInteger(PInteger(Integer(Self))^ + 20)^;
  Integer(Obj) := 0;
  if Tab <> 0 then
    // En son sınıfınki önceliklidir
    for I := PInteger(Tab)^ downto 1 do
      if PGUID(PInteger(Tab + I * 8 - 4)^)^ = IID then
      begin
        P := Integer(Self) + PInteger(Tab + I * 8)^;
        Integer(Obj) := _IntfAddRef(P);
        Exit(True);
      end;
  Result := False;
end;

function TInterfacedObject.QueryInterface(const IID: TGUID; out Obj): HRESULT;
begin
  if GetInterface(IID, Obj) then
    Result := 0
  else
    Result := E_NOINTERFACE;
end;

function TInterfacedObject._AddRef: Integer;
begin
  Inc(FRefCount);
  Result := FRefCount;
end;

function TInterfacedObject._Release: Integer;
begin
  Dec(FRefCount);
  Result := FRefCount;
  if Result = 0 then
  begin
    // Yıkılırken alınan paylar nesneyi ikinci kez yıkmasın
    FRefCount := Integer($80000000);
    _DestroyObj(Integer(Self));
  end;
end;

class function TInterfacedObject.NewInstance: TObject;
begin
  Result := inherited NewInstance;
  // Kurucu çalışırken alınıp bırakılan paylar nesneyi yıkmasın
  TInterfacedObject(Result).FRefCount := 1;
end;

procedure TInterfacedObject.AfterConstruction;
begin
  Dec(FRefCount);
end;

procedure TInterfacedObject.BeforeDestruction;
begin
  if FRefCount and $7FFFFFFF <> 0 then
    __RunError(8);
end;

function TNoRefCountObject.QueryInterface(const IID: TGUID; out Obj): HRESULT;
begin
  if GetInterface(IID, Obj) then
    Result := 0
  else
    Result := E_NOINTERFACE;
end;

function TNoRefCountObject._AddRef: Integer;
begin
  Result := -1;
end;

function TNoRefCountObject._Release: Integer;
begin
  Result := -1;
end;

class operator TGUID.Equal(const Left, Right: TGUID): Boolean;
var
  A, B: PInteger;
begin
  A := PInteger(@Left);
  B := PInteger(@Right);
  Result := (A[0] = B[0]) and (A[1] = B[1]) and (A[2] = B[2]) and (A[3] = B[3]);
end;

class operator TGUID.NotEqual(const Left, Right: TGUID): Boolean;
begin
  Result := not (Left = Right);
end;

class function TGUID.Create(const Data; BigEndian: Boolean): TGUID;
begin
  Move(Data, Result, SizeOf(TGUID));
  if BigEndian then
  begin
    Result.D1 := Cardinal(Swap(Word(Result.D1))) shl 16 or Swap(Word(Result.D1 shr 16));
    Result.D2 := Swap(Result.D2);
    Result.D3 := Swap(Result.D3);
  end;
end;

class function TGUID.Create(const Data: array of Byte; AStartIndex: Cardinal; BigEndian: Boolean): TGUID;
begin
  if Length(Data) < Integer(16 + AStartIndex) then
    Result := TGUID.Empty
  else
    Result := TGUID.Create(Data[AStartIndex], BigEndian);
end;

class function TGUID.Empty: TGUID;
begin
  FillChar(Result, SizeOf(Result), 0);
end;

function TGUID.IsEmpty: Boolean;
begin
  Result := Self = TGUID.Empty;
end;

class operator TMethod.Equal(const Left, Right: TMethod): Boolean;
begin
  Result := (Left.Code = Right.Code) and (Left.Data = Right.Data);
end;

class operator TMethod.GreaterThan(const Left, Right: TMethod): Boolean;
begin
  Result := (Cardinal(Left.Data) > Cardinal(Right.Data)) or
    (Left.Data = Right.Data) and (Cardinal(Left.Code) > Cardinal(Right.Code));
end;

class operator TMethod.GreaterThanOrEqual(const Left, Right: TMethod): Boolean;
begin
  Result := not (Left < Right);
end;

class operator TMethod.LessThan(const Left, Right: TMethod): Boolean;
begin
  Result := Right > Left;
end;

class operator TMethod.LessThanOrEqual(const Left, Right: TMethod): Boolean;
begin
  Result := not (Left > Right);
end;

{ Tek iş parçacığı var: kilitlenecek bir şey yok }
procedure MonitorEnter(const AObject: TObject);
begin
end;

procedure MonitorExit(const AObject: TObject);
begin
end;

function MonitorTryEnter(const AObject: TObject): Boolean;
begin
  Result := True;
end;

class procedure TMonitor.Enter(const AObject: TObject);
begin
end;

class function TMonitor.TryEnter(const AObject: TObject): Boolean;
begin
  Result := True;
end;

class procedure TMonitor.Exit(const AObject: TObject);
begin
end;

class operator TMethod.NotEqual(const Left, Right: TMethod): Boolean;
begin
  Result := not (Left = Right);
end;

function LoadResString(ResStringRec: PResStringRec): string;
begin
  if ResStringRec = nil then
    Result := ''
  else
    Result := ResStringRec^;
end;

{ --- tür tanımıyla çalışanlar (biçimi: WC.CodeGen, TypeInfoAddr) --- }

/// Adresteki değerin paylarını bırakır ve boşaltır
procedure _Finalize(P, Info: Integer);
var
  I, N, Size: Integer;
begin
  case PInteger(Info)^ of
    1:
      begin
        N := PInteger(P)^;
        PInteger(P)^ := 0;
        _StrRelease(N);
      end;
    2:
      begin
        N := PInteger(P)^;
        PInteger(P)^ := 0;
        _ArrRelease(N, Info);
      end;
    3:
      // Delphi gibi: son alandan ilkine
      for I := PInteger(Info + 4)^ downto 1 do
        _Finalize(P + PInteger(Info + 4 + I * 8)^, PInteger(Info + 8 + I * 8)^);
    5:
      begin
        N := PInteger(P)^;
        PInteger(P)^ := 0;
        _IntfRelease(N);
      end;
    6:
      begin
        N := PInteger(P)^;
        PInteger(P)^ := 0;
        _RefRelease(N);
      end;
    7:
      // Variant: içinde metin, dizi veya interface varsa System.Variants bırakır
      if PWord(P)^ and $BFE8 <> 0 then
        TVarHook(PInteger(Info + 4)^)(P)
      else
        PWord(P)^ := 0;
  else
    Size := PInteger(Info + 8)^;
    for I := 0 to PInteger(Info + 4)^ - 1 do
      _Finalize(P + I * Size, PInteger(Info + 12)^);
  end;
end;

/// {$R+} denetimi
function _RangeChk(const V, Lo, Hi: Int64): Int64;
begin
  if (V < Lo) or (V > Hi) then
    __RunError(9);
  Result := V;
end;

/// BSTR yerine payı alınmış bir metin: WideString(P) onu sahiplenir
function StringToOleStr(const Source: string): PWideChar;
var
  P: Pointer;
begin
  P := nil;
  string(P) := Source;
  Result := P;
end;

function StringToOleStr(const Source: RawByteString): PWideChar;
begin
  Result := StringToOleStr(string(Source));
end;

type
  TVarHook = procedure(P: Integer);
  TAsyncBody = procedure(F: Integer);

/// JavaScript'i bekleyen fonksiyonun bloğu (WC.CodeGen, AwaitStmt):
///   0 gövdenin tablo numarası  4 bunu bekleyen blok  8 bitti  12 exception
///   16 kaldığı yer  24 sonuç, ardından yereller
function _AsyncNew(Size, Code: Integer): Integer;
begin
  Result := _Alloc(Size);
  FillChar(PByte(Result)^, Size, 0);
  PInteger(Result)^ := Code;
end;

/// F bitti: bekleyenler sürdürülür. En dıştaki de bittiyse onun bloğu, yoksa 0 döner
function _AsyncResume(F: Integer): Integer;
var
  P: Integer;
begin
  while True do
  begin
    P := PInteger(F + 4)^;
    if P = 0 then
      Exit(F);
    TAsyncBody(PInteger(P)^)(P);
    if PInteger(P + 8)^ = 0 then
      Exit(0);
    F := P;
  end;
end;

procedure _AddRefAll(P, Info: Integer);
var
  I, Size: Integer;
begin
  case PInteger(Info)^ of
    1, 2, 6:
      _AddRef(PInteger(P)^);
    5:
      _IntfAddRef(PInteger(P)^);
    3:
      for I := 1 to PInteger(Info + 4)^ do
        _AddRefAll(P + PInteger(Info + 4 + I * 8)^, PInteger(Info + 8 + I * 8)^);
    7:
      if PWord(P)^ and $BFE8 <> 0 then
        TVarHook(PInteger(Info + 8)^)(P);
  else
    Size := PInteger(Info + 8)^;
    for I := 0 to PInteger(Info + 4)^ - 1 do
      _AddRefAll(P + I * Size, PInteger(Info + 12)^);
  end;
end;

function InfoSize(Info: Integer): Integer;
begin
  case PInteger(Info)^ of
    1, 2, 5, 6: Result := 4;
    3: Result := PInteger(Info + 8)^;
    7: Result := 16;
  else
    Result := PInteger(Info + 4)^ * PInteger(Info + 8)^;
  end;
end;

/// Kayıt kopyalar. Eski değer en son bırakılır: kaynak onun içinde olabilir.
procedure _CopyManaged(Dst, Src, Info: Integer);
var
  Buf: array[0..127] of Byte;
  Size, Old: Integer;
begin
  if Dst = Src then
    Exit;
  Size := InfoSize(Info);
  if Size <= 128 then
    Old := Integer(@Buf)
  else
    Old := _Alloc(Size);
  Move(PByte(Dst)^, PByte(Old)^, Size);
  Move(PByte(Src)^, PByte(Dst)^, Size);
  _AddRefAll(Dst, Info);
  _Finalize(Old, Info);
  if Size > 128 then
    _Free(Old);
end;

/// Geçici yerdeki değeri taşır; kaynak boş kalır
procedure _MoveManaged(Dst, Src, Info: Integer);
var
  Buf: array[0..127] of Byte;
  Size, Old: Integer;
begin
  if Dst = Src then
    Exit;
  Size := InfoSize(Info);
  if Size <= 128 then
    Old := Integer(@Buf)
  else
    Old := _Alloc(Size);
  Move(PByte(Dst)^, PByte(Old)^, Size);
  Move(PByte(Src)^, PByte(Dst)^, Size);
  FillChar(PByte(Src)^, Size, 0);
  _Finalize(Old, Info);
  if Size > 128 then
    _Free(Old);
end;

{ --- dinamik dizi --- }

/// Len elemanlı, sıfırlanmış dizi
function _ArrNew(Info, ElemSize, Len: Integer): Integer;
begin
  if Len <= 0 then
    Exit(0);
  if Len > 1500000000 div ElemSize then
    raise EOutOfMemory.Create('');
  Result := _Alloc(Len * ElemSize);
  PInteger(Result - 4)^ := Len;
  FillChar(PByte(Result)^, Len * ElemSize, 0);
end;

/// First..Last-1 arasındaki elemanların paylarını alır veya bırakır
procedure EachElem(P, First, Last, Info: Integer; Add: Boolean);
var
  Elem, Size, I: Integer;
begin
  Elem := PInteger(Info + 8)^;
  if Elem = 0 then
    Exit;
  Size := PInteger(Info + 4)^;
  for I := First to Last - 1 do
    if Add then
      _AddRefAll(P + I * Size, Elem)
    else
      _Finalize(P + I * Size, Elem);
end;

procedure _ArrRelease(P, Info: Integer);
var
  R: Integer;
begin
  if P = 0 then
    Exit;
  R := PInteger(P - 8)^;
  if R = 1 then
  begin
    EachElem(P, 0, PInteger(P - 4)^, Info, False);
    _Free(P);
  end
  else if R > 0 then
    PInteger(P - 8)^ := R - 1;
end;

procedure _ArrAssign(Dst, P, Info: Integer);
var
  Old: Integer;
begin
  Old := PInteger(Dst)^;
  PInteger(Dst)^ := P;
  _ArrRelease(Old, Info);
end;

/// P devralınır
function _ArrSetLength(P, Len, Info: Integer): Integer;
var
  Old, Size, Keep: Integer;
begin
  if Len < 0 then
    raise ERangeError.Create('');
  if Len = 0 then
  begin
    _ArrRelease(P, Info);
    Exit(0);
  end;
  Size := PInteger(Info + 4)^;
  if P = 0 then
    Exit(_ArrNew(Info, Size, Len));
  if Len > 1500000000 div Size then
    raise EOutOfMemory.Create('');
  Old := PInteger(P - 4)^;
  Keep := Old;
  if Len < Keep then
    Keep := Len;
  if PInteger(P - 8)^ = 1 then
  begin
    if Len < Old then
      EachElem(P, Len, Old, Info, False);
    Result := P;
    if Len * Size > PInteger(P - 12)^ then
    begin
      // Elemanlar taşınır, sayaçları değişmez
      Result := _Alloc(Len * Size);
      Move(PByte(P)^, PByte(Result)^, Keep * Size);
      _Free(P);
    end;
  end
  else
  begin
    Result := _Alloc(Len * Size);
    Move(PByte(P)^, PByte(Result)^, Keep * Size);
    EachElem(Result, 0, Keep, Info, True);
    _ArrRelease(P, Info);
  end;
  PInteger(Result - 4)^ := Len;
  if Len > Keep then
    FillChar(PByte(Result + Keep * Size)^, (Len - Keep) * Size, 0);
end;

function _ArrSetLength2(P, Len, Len2, Info: Integer): Integer;
var
  I: Integer;
begin
  Result := _ArrSetLength(P, Len, Info);
  for I := 0 to Len - 1 do
    PInteger(Result + I * 4)^ := _ArrSetLength(PInteger(Result + I * 4)^, Len2, PInteger(Info + 8)^);
end;

function _ArrCopy(P, Start, Count, Info, ElemSize: Integer): Integer;
var
  Len: Integer;
begin
  Result := 0;
  if P = 0 then
    Exit;
  Len := PInteger(P - 4)^;
  if Start < 0 then
  begin
    if Count < MaxInt then
      Inc(Count, Start);
    Start := 0;
  end;
  if (Start >= Len) or (Count <= 0) then
    Exit;
  if Count > Len - Start then
    Count := Len - Start;
  Result := _Alloc(Count * ElemSize);
  PInteger(Result - 4)^ := Count;
  Move(PByte(P + Start * ElemSize)^, PByte(Result)^, Count * ElemSize);
  EachElem(Result, 0, Count, Info, True);
end;

function _ArrConcat(A, B, Info, ElemSize: Integer): Integer;
var
  LA, LB: Integer;
begin
  if A = 0 then
    Exit(_ArrCopy(B, 0, MaxInt, Info, ElemSize));
  if B = 0 then
    Exit(_ArrCopy(A, 0, MaxInt, Info, ElemSize));
  LA := PInteger(A - 4)^;
  LB := PInteger(B - 4)^;
  Result := _ArrNew(Info, ElemSize, LA + LB);
  Move(PByte(A)^, PByte(Result)^, LA * ElemSize);
  Move(PByte(B)^, PByte(Result + LA * ElemSize)^, LB * ElemSize);
  EachElem(Result, 0, LA + LB, Info, True);
end;

/// P devralınır
function _ArrDelete(P, Index, Count, Info: Integer): Integer;
var
  Len, Size: Integer;
begin
  Result := P;
  if P = 0 then
    Exit;
  Len := PInteger(P - 4)^;
  if (Index < 0) or (Index >= Len) or (Count <= 0) then
    Exit;
  if Count > Len - Index then
    Count := Len - Index;
  Size := PInteger(Info + 4)^;
  if Count = Len then
    Exit(_ArrSetLength(P, 0, Info));
  Result := _ArrSetLength(P, Len, Info); // yalnızca bizim olan kopya
  EachElem(Result, Index, Index + Count, Info, False);
  Move(PByte(Result + (Index + Count) * Size)^, PByte(Result + Index * Size)^,
    (Len - Index - Count) * Size);
  PInteger(Result - 4)^ := Len - Count;
end;

/// P devralınır, Src ödünçtür. Src, P'nin kendisi olabilir.
function _ArrInsert(P, Src, Index, Info: Integer): Integer;
var
  Len, N, Size: Integer;
begin
  if Src = 0 then
    Exit(P);
  Size := PInteger(Info + 4)^;
  if P = 0 then
    Exit(_ArrCopy(Src, 0, MaxInt, Info, Size));
  Len := PInteger(P - 4)^;
  N := PInteger(Src - 4)^;
  if Index < 0 then
    Index := 0;
  if Index > Len then
    Index := Len;
  Result := _ArrNew(Info, Size, Len + N);
  Move(PByte(P)^, PByte(Result)^, Index * Size);
  Move(PByte(Src)^, PByte(Result + Index * Size)^, N * Size);
  Move(PByte(P + Index * Size)^, PByte(Result + (Index + N) * Size)^, (Len - Index) * Size);
  EachElem(Result, 0, Len + N, Info, True);
  _ArrRelease(P, Info);
end;

{ --- Currency --- }

/// A * B / D; ara çarpım 128 bittir. En yakına, tam yarımda çifte yuvarlar.
function MulDiv(A, B, D: Int64): Int64;
var
  UA, UB, UD, Hi, Lo, Mid, Q, R: UInt64;
  I: Integer;
begin
  if D = 0 then
    raise EZeroDivide.Create('');
  UA := UInt64(Abs(A));
  UB := UInt64(Abs(B));
  UD := UInt64(Abs(D));
  if ((UA shr 32) = 0) and ((UB shr 32) = 0) then
  begin
    Lo := UA * UB;
    Q := Lo div UD;
    R := Lo - Q * UD;
  end
  else
  begin
    Lo := (UA and $FFFFFFFF) * (UB and $FFFFFFFF);
    Mid := (UA shr 32) * (UB and $FFFFFFFF) + (Lo shr 32);
    Hi := (UA shr 32) * (UB shr 32) + (Mid shr 32);
    Mid := (UA and $FFFFFFFF) * (UB shr 32) + (Mid and $FFFFFFFF);
    Hi := Hi + (Mid shr 32);
    Lo := (Mid shl 32) or (Lo and $FFFFFFFF);
    if Hi >= UD then
      raise EOverflow.Create('');
    if Hi = 0 then
    begin
      Q := Lo div UD;
      R := Lo - Q * UD;
    end
    else
    begin
      // 128 bitin 64 bite bölünmesi, bit bit. UD < 2^63 olduğundan taşmaz
      R := Hi;
      Q := 0;
      for I := 63 downto 0 do
      begin
        R := (R shl 1) or ((Lo shr I) and 1);
        Q := Q shl 1;
        if R >= UD then
        begin
          R := R - UD;
          Q := Q or 1;
        end;
      end;
    end;
  end;
  if (R > UD - R) or ((R = UD - R) and Odd(Q)) then
    Q := Q + 1;
  if (Q shr 63) <> 0 then
    raise EOverflow.Create('');
  Result := Int64(Q);
  if ((A < 0) <> (B < 0)) <> (D < 0) then
    Result := -Result;
end;

function _CurMul(A, B: Int64): Int64;
begin
  Result := MulDiv(A, B, 10000);
end;

function _CurDiv(A, B: Int64): Int64;
begin
  Result := MulDiv(A, 10000, B);
end;

function _CurRound(A: Int64): Int64;
begin
  Result := MulDiv(A, 1, 10000);
end;

{ --- Delphi'nin System birimindekiler --- }

procedure FClearExcept;
begin
end;

procedure FCheckExcept;
begin
end;

/// Delphi 12'den beri ondalık hatalar varsayılan olarak kapalıdır: 1/0 = INF,
/// Ln(-1) = NAN. WASM da böyle davranır.
procedure FRaiseExcept(Excepts: Cardinal; CheckExceptionMask: Boolean);
begin
end;

procedure Error(ErrorCode: TRuntimeError);
begin
  case ErrorCode of
    reRangeError: raise ERangeError.Create('');
    reIntOverflow: raise EIntOverflow.Create('');
    reInvalidOp: raise EInvalidOp.Create('');
    reZeroDivide: raise EZeroDivide.Create('');
    reOverflow: raise EOverflow.Create('');
    reDivByZero: raise EDivByZero.Create('');
    reInvalidCast: raise EInvalidCast.Create('');
    reOutOfMemory: raise EOutOfMemory.Create('');
  else
    raise EExternal.Create('');
  end;
end;

function Pos(const SubStr, Str: string; Offset: Integer): Integer;
var
  N, L, I, J: Integer;
begin
  N := Length(SubStr);
  L := Length(Str);
  if (N = 0) or (Offset < 1) then
    Exit(0);
  for I := Offset to L - N + 1 do
    if Str[I] = SubStr[1] then
    begin
      J := 1;
      while (J < N) and (Str[I + J] = SubStr[J + 1]) do
        Inc(J);
      if J = N then
        Exit(I);
    end;
  Result := 0;
end;

function StringOfChar(Ch: Char; Count: Integer): string;
var
  I: Integer;
  P: PChar;
begin
  Result := '';
  if Count <= 0 then
    Exit;
  SetLength(Result, Count);
  P := PChar(Result);
  for I := 0 to Count - 1 do
    P[I] := Ch;
end;

function UpCase(Ch: Char): Char;
begin
  Result := Ch;
  if (Ch >= 'a') and (Ch <= 'z') then
    Result := Char(Ord(Ch) - 32);
end;

procedure SetString(out S: string; Buffer: PChar; Len: Integer);
begin
  if Len <= 0 then
    Exit;
  SetLength(S, Len);
  if Buffer <> nil then
    Move(Buffer^, PChar(S)^, Len * 2);
end;

procedure SetString(out S: string; Buffer: PAnsiChar; Len: Integer);
begin
  _SetAnsi(S, Buffer, Len);
end;

/// Asıl gövde System.SysUtils'te (bkz. MkCall)
procedure _SetAnsi(out S: string; Buffer: PAnsiChar; Len: Integer);
begin
end;

{ --- Random: Delphi'ninkiyle aynı sayı dizisi --- }

function JsNow: Double; external 'wasmbuilder' name 'now';

function GetTickCount64: UInt64;
begin
  Result := Trunc(_Tick);
end;

function GetTickCount: Cardinal;
begin
  Result := Cardinal(GetTickCount64);
end;

function DefaultRandom32: UInt32;
begin
  Result := UInt32(RandSeed) * $08088405 + 1;
  RandSeed := Integer(Result);
end;

procedure DefaultRandomize(NewSeed: UInt64);
begin
  RandSeed := Integer(UInt32(NewSeed) xor UInt32(NewSeed shr 32));
end;

procedure Randomize;
begin
  RandomizeProc(UInt64(Random(MaxInt)) shl 32 xor UInt64(Trunc(JsNow * 1000)));
end;

function Random(const ARange: Integer): Integer;
begin
  Result := Integer(UInt32(UInt64(UInt32(ARange)) * UInt64(Random32Proc()) shr 32));
end;

function Random: Extended;
begin
  Result := Int64(Random32Proc()) * (1.0 / 65536 / 65536);
end;

procedure UniqueString(var S: string);
begin
  if S <> '' then
    _StrUniqueAt(Integer(@S));
end;

{ --- sayı ve metin --- }

const
  DIGIT_COUNT = 18;

{ 10'un kuvvetleri, iki parça olarak: üst parçanın yalnızca ilk 27 biti doludur,
  alt parça kalanıdır. Böylece çarpımların çoğu yuvarlanmadan hesaplanır. Son
  parçadaki 1E-256, küçülüp hassasiyeti kaybolmasın diye 2^850 ile çarpılıdır. }
const
  POW_P: array[0..63] of UInt64 = (
    $3FF0000000000000, $0000000000000000, $4024000000000000, $0000000000000000,
    $4059000000000000, $0000000000000000, $408F400000000000, $0000000000000000,
    $40C3880000000000, $0000000000000000, $40F86A0000000000, $0000000000000000,
    $412E848000000000, $0000000000000000, $416312D000000000, $0000000000000000,
    $4197D78400000000, $0000000000000000, $41CDCD6500000000, $0000000000000000,
    $4202A05F20000000, $0000000000000000, $42374876E8000000, $0000000000000000,
    $426D1A94A0000000, $40B0000000000000, $42A2309CE4000000, $40E4000000000000,
    $42D6BCC41C000000, $4124800000000000, $430C6BF524000000, $4151A00000000000,
    $4341C37934000000, $419F040000000000, $4376345784000000, $41BD8A0000000000,
    $43ABC16D64000000, $41FA764000000000, $43E158E460000000, $421227A000000000,
    $4415AF1D78000000, $4246B18800000000, $444B1AE4D4000000, $4297177A80000000,
    $4480F0CF04000000, $42D26EAC90000000, $44B52D02C4000000, $430F0A57B4000000,
    $44EA784378000000, $432D99DB42000000, $45208B2A2C000000, $433401484A000000,
    $4554ADF4B4000000, $43A99019A5C80000, $4589D971E4000000, $43BFD0803CE80000,
    $45C027E72C000000, $4418F89409844000, $45F431E0F8000000, $444736B90BE55000,
    $46293E5938000000, $446A08CE9DBD4800, $465F8DEF88000000, $44416048A5934000);
  POW_N: array[0..63] of UInt64 = (
    $3FF0000000000000, $0000000000000000, $3FB9999998000000, $3DF999999999999A,
    $3F847AE144000000, $3DDD70A3D70A3D71, $3F50624DD0000000, $3DA78D4FDF3B645A,
    $3F1A36E2E8000000, $3D68E219652BD3C3, $3EE4F8B588000000, $3D1C6D1E108C3F3E,
    $3EB0C6F7A0000000, $3CE6BDB1A6D698FE, $3E7AD7F298000000, $3CC5E57A42BC3D33,
    $3E45798EE0000000, $3C918461CEFCFDC2, $3E112E0BE8000000, $3C236B4A59731681,
    $3DDB7CDFD8000000, $3C1D7BDBAB7D6AE7, $3DA5FD7FE0000000, $3BE7964955FDEF1F,
    $3D71979980000000, $3BB2DEA11197F27F, $3D3C25C268000000, $3B525DA07099432D,
    $3D06849B84000000, $3B55095CD80F5385, $3CD203AF9C000000, $3B273AB0ACD90F9D,
    $3C9CD2B294000000, $3AEEC44DE15B4C2F, $3C670EF544000000, $3AB236A4B44909BF,
    $3C32725DD0000000, $3A7D243ABA0E75FE, $3BFD83C94C000000, $3A4DB69561A52B32,
    $3BC79CA10C000000, $39F248446BAA23D3, $3B92E3B408000000, $39E074DA7BEED3F7,
    $3B5E392010000000, $39575EE5962A6499, $3B282DB340000000, $3922B25144EEB6E1,
    $3AF357C298000000, $393A88EA76A58925, $3ABEF2D0F4000000, $38FDA7DD8AA27508,
    $3A88C240C4000000, $38B5D962776A54D9, $3A53CE9A34000000, $38A791E07E48775F,
    $3A1FB0F6BC000000, $38628300CA0D8BCB, $39E95A5EFC000000, $3835359A3B3E096F,
    $39B4484BFC000000, $38075E14FC31A126, $398039D664000000, $37C89687F9E901D6);
  POW_P32: array[0..15] of UInt64 = (
    $3FF0000000000000, $0000000000000000, $4693B8B5B4000000, $44D056E16B3BE040,
    $4D384F03E8000000, $4B73FF9F4DAA797F, $53DDF67560000000, $5226C59B14A2C5D0,
    $5A827748F8000000, $58C301D319BF8CDE, $6126C2D424000000, $5F66FFCC2F54AEF7,
    $67CC0E1EF0000000, $660A724EAAD50B78, $6E714A52DC000000, $6CCFE33CC92F82BD);
  POW_N32: array[0..15] of UInt64 = (
    $3FF0000000000000, $0000000000000000, $3949F623D4000000, $378A8A732974CFBC,
    $32A50FFD44000000, $30DE94E7A694FC8E, $2C0116805C000000, $2A57FD75539B11DC,
    $255BBA08CC000000, $23AC64BCE4A0AC7D, $1EB67E9C10000000, $1D03DB73A09359ED,
    $18123FF06C000000, $16675423CC067B63, $116D9CA79C000000, $0FA894629D7B49F1);
  POW_256: array[0..3] of UInt64 = (
    $75154FDD7C000000, $736B9DF9DE8DDDBC, $3FE8062864000000, $3E158DE864E7EA44);
  TWO_M850: UInt64 = $0AD0000000000000; // 2^-850

/// A * (B[0] + B[1])
function MulPair(A: Double; B: PDouble): Double;
var
  H, L: Double;
begin
  PInt64(@H)^ := PInt64(@A)^ and Int64($FFFFFFFFF8000000);
  L := A - H;
  if B[1] = 0 then
    Result := H * B[0] + L * B[0]
  else
  begin
    Result := L * B[1];
    Result := Result + H * B[1];
    Result := Result + L * B[0];
    Result := Result + H * B[0];
  end;
end;

function Power10(val: Extended; power: Integer): Extended;
var
  N, I: Integer;
  Small, Big: PDouble;
begin
  Result := val;
  if power = 0 then
    Exit;
  if power > 0 then
  begin
    if power >= 632 then
    begin
      FRaiseExcept(feeOVERFLOW);
      Exit(cInfinity);
    end;
    N := power;
    Small := PDouble(@POW_P[0]);
    Big := PDouble(@POW_P32[0]);
  end
  else
  begin
    N := -power;
    if N >= 632 then
      Exit(0);
    Small := PDouble(@POW_N[0]);
    Big := PDouble(@POW_N32[0]);
  end;
  I := N and 31;
  if I <> 0 then
    Result := MulPair(Result, @Small[I * 2]);
  I := (N shr 5) and 7;
  if I <> 0 then
    Result := MulPair(Result, @Big[I * 2]);
  for I := 1 to N shr 8 do
    if power > 0 then
      Result := MulPair(Result, PDouble(@POW_256[0]))
    else
      Result := MulPair(Result, PDouble(@POW_256[2])) * PDouble(@TWO_M850)^;
end;

/// V'nin son Count basamağını, soldan sıfırla doldurarak yazar.
procedure PutDigits(V: Int64; P: PChar; Count: Integer);
var
  Q: Int64;
begin
  while Count > 0 do
  begin
    Dec(Count);
    Q := V div 10;
    P[Count] := Char(48 + Integer(V - Q * 10));
    V := Q;
  end;
end;

{ Ondalık sayıyı en çok 18 anlamlı basamağa çevirir: değer 0,DDD * 10^Exp.
  Yuvarlama önce Precision basamağa, sonra virgülden sonraki Decimals basamağa
  göre (hangisi daha kısaysa) yapılır. Sonuç: sondaki sıfırlar atılınca kalan
  basamak sayısı. Sonsuzda Exp = 2047, sayı değilse Exp = 2048 olur. }
function _ExtDigits(V: Double; Precision, Decimals: Integer; D: PChar; out Exp: Integer;
  out Neg: Boolean): Integer;
var
  B, M: Int64;
  E, N: Integer;
begin
  B := PInt64(@V)^;
  Neg := B < 0;
  E := Integer(B shr 52) and $7FF;
  M := B and $FFFFFFFFFFFFF;
  Exp := 0;
  if (E = 0) and (M = 0) then
  begin
    Neg := False;
    Exit(0);
  end;
  if E = $7FF then
  begin
    Exp := $7FF;
    if M <> 0 then
    begin
      Exp := $800;
      Neg := False;
    end;
    Exit(0);
  end;
  if Neg then
    V := -V;
  if E = 0 then
    while M and $8000000000000 = 0 do
    begin
      Dec(E);
      M := M shl 1;
    end;
  // 19728 / 65536 = Log10(2)
  N := (E - 1023) * 19728;
  if N < 0 then
    N := -((-N + 65535) div 65536)
  else
    N := N div 65536;
  Exp := N + 1;
  V := Round(Power10(V, DIGIT_COUNT - Exp));
  if V >= 1E18 then
  begin
    V := V / 10;
    Inc(Exp);
  end;
  PutDigits(Round(V), D, DIGIT_COUNT);

  N := Exp + Decimals;
  if N < 0 then
  begin
    Exp := 0;
    Neg := False;
    Exit(0);
  end;
  if N > Precision then
    N := Precision;
  if (N >= DIGIT_COUNT) or (D[N] < '5') then
  begin
    if N > DIGIT_COUNT then
      N := DIGIT_COUNT;
    while (N > 0) and (D[N - 1] = '0') do
      Dec(N);
    if N = 0 then
      Neg := False;
    Exit(N);
  end;
  // Yukarı yuvarla: sondaki 9'lar düşer
  while (N > 0) and (D[N - 1] = '9') do
    Dec(N);
  if N = 0 then
  begin
    D[0] := '1';
    Inc(Exp);
    Exit(1);
  end;
  D[N - 1] := Char(Ord(D[N - 1]) + 1);
  Result := N;
end;

/// Currency için aynısı; V 10000 ile çarpılı değerdir, yarımlar çifte yuvarlanır.
function _CurDigits(V: Int64; Decimals: Integer; D: PChar; out Exp: Integer;
  out Neg: Boolean): Integer;
var
  U, Q, R, Cut: UInt64;
  I, N: Integer;
begin
  Neg := V < 0;
  Exp := 0;
  U := UInt64(V);
  if Neg then
    U := UInt64(-V);
  if Decimals < 0 then
    Decimals := 0;
  if Decimals < 4 then
  begin
    Cut := 1;
    for I := Decimals to 3 do
      Cut := Cut * 10;
    Q := U div Cut;
    R := U - Q * Cut;
    if (R > Cut div 2) or (R = Cut div 2) and (Q and 1 <> 0) then
      Inc(Q);
    U := Q * Cut;
  end;
  if U = 0 then
  begin
    Neg := False;
    Exit(0);
  end;
  N := 0;
  Q := U;
  while Q <> 0 do
  begin
    Q := Q div 10;
    Inc(N);
  end;
  Exp := N - 4;
  for I := N - 1 downto 0 do
  begin
    Q := U div 10;
    D[I] := Char(48 + Integer(U - Q * 10));
    U := Q;
  end;
  while D[N - 1] = '0' do
    Dec(N);
  Result := N;
end;

/// Boş satırda 1, hatada ilk yanlış karakterin sırası, doğruysa 0
function _ValInt(const S: string; Max: Int64; out Code: Integer): Int64;
var
  P: PChar;
  I, D, Base, N, Short: Integer;
  Limit: Int64;
  Neg, Empty: Boolean;
begin
  Result := 0;
  if S = '' then
  begin
    Code := 1;
    Exit;
  end;
  P := PChar(S);
  // Kısa yol: en çok 9 basamaklı, başka hiçbir şey içermeyen tam sayı
  N := Length(S);
  I := Ord(P[0] = '-');
  if (N > I) and (N - I <= 9) then
  begin
    Short := 0;
    repeat
      D := Ord(P[I]) - 48;
      if Cardinal(D) > 9 then
        Break;
      Short := Short * 10 + D;
      Inc(I);
    until I = N;
    if I = N then
    begin
      if P[0] = '-' then
        Short := -Short;
      Code := 0;
      Exit(Short);
    end;
  end;
  I := 0;
  while P[I] = ' ' do
    Inc(I);
  Neg := P[I] = '-';
  if Neg or (P[I] = '+') then
    Inc(I);
  Empty := True;
  Base := 10;
  Limit := Max div 10;
  if (P[I] = '0') and ((P[I + 1] = 'x') or (P[I + 1] = 'X')) then
  begin
    Inc(I, 2);
    Base := 16;
  end
  else if (P[I] = '$') or (P[I] = 'x') or (P[I] = 'X') then
  begin
    Inc(I);
    Base := 16;
  end;
  if Base = 16 then
    Limit := Max shr 3;
  while True do
  begin
    D := Ord(P[I]);
    if (D >= 48) and (D <= 57) then
      Dec(D, 48)
    else if (Base = 16) and (D or 32 >= 97) and (D or 32 <= 102) then
      D := (D or 32) - 87
    else
      Break;
    if (Result < 0) or (Result > Limit) then
      Break;
    Result := Result * Base + D;
    if Max = MaxInt then
      Result := Integer(Result);
    Inc(I);
    Empty := False;
  end;
  if Neg then
  begin
    Result := -Result;
    if Max = MaxInt then
      Result := Integer(Result);
  end;
  if (Base = 10) and (Result <> 0) and (Neg <> (Result < 0)) then
    Dec(I);
  if (P[I] <> #0) or Empty then
    Code := I + 1
  else
    Code := 0;
end;

function _ValUInt64(const S: string; out Code: Integer): UInt64;
var
  P: PChar;
  I, D, Base: Integer;
  Neg, Empty: Boolean;
begin
  Result := 0;
  if S = '' then
  begin
    Code := 1;
    Exit;
  end;
  P := PChar(S);
  I := 0;
  while P[I] = ' ' do
    Inc(I);
  Neg := P[I] = '-';
  if Neg or (P[I] = '+') then
    Inc(I);
  Empty := True;
  Base := 10;
  if (P[I] = '0') and ((P[I + 1] = 'x') or (P[I + 1] = 'X')) then
  begin
    Inc(I, 2);
    Base := 16;
  end
  else if (P[I] = '$') or (P[I] = 'x') or (P[I] = 'X') then
  begin
    Inc(I);
    Base := 16;
  end;
  while True do
  begin
    D := Ord(P[I]);
    if (D >= 48) and (D <= 57) then
      Dec(D, 48)
    else if (Base = 16) and (D or 32 >= 97) and (D or 32 <= 102) then
      D := (D or 32) - 87
    else
      Break;
    if Base = 16 then
    begin
      if Result > UInt64($FFFFFFFFFFFFFFF) then
        Break;
    end
    else if (Result > UInt64(1844674407370955161)) or
       (Result = UInt64(1844674407370955161)) and (D > 5) then
      Break;
    if Neg and (D <> 0) then
      Break;
    Result := Result * UInt64(Base) + UInt64(D);
    Inc(I);
    Empty := False;
  end;
  if (P[I] <> #0) or Empty then
    Code := I + 1
  else
    Code := 0;
end;

/// Ondalık ayırıcı her zaman noktadır.
function _ValExt(const S: string; out Code: Integer): Extended;
var
  P: PChar;
  I, Frac, E: Integer;
  Neg, NegE, Valid: Boolean;

  procedure Digits;
  begin
    while (P[I] >= '0') and (P[I] <= '9') do
    begin
      Result := Result * 10 + Ord(P[I]) - 48;
      Inc(I);
      Valid := True;
    end;
  end;

begin
  Result := 0;
  if S = '' then
  begin
    Code := 1;
    Exit;
  end;
  P := PChar(S);
  I := 0;
  while P[I] = ' ' do
    Inc(I);
  Neg := P[I] = '-';
  if Neg or (P[I] = '+') then
    Inc(I);
  Valid := False;
  Digits;
  Frac := 0;
  if P[I] = '.' then
  begin
    Inc(I);
    Frac := I;
    Digits;
    Frac := Frac - I;
    if not Valid and (P[I] = #0) then
    begin
      Valid := True;
      Dec(I);
    end;
  end;
  E := 0;
  if (P[I] = 'e') or (P[I] = 'E') then
  begin
    Inc(I);
    Valid := False;
    NegE := P[I] = '-';
    if NegE or (P[I] = '+') then
      Inc(I);
    while (P[I] >= '0') and (P[I] <= '9') do
    begin
      E := E * 10 + Ord(P[I]) - 48;
      Inc(I);
      Valid := True;
    end;
    if NegE then
      E := -E;
  end;
  if Frac + E <> 0 then
    Result := Power10(Result, Frac + E);
  if Neg then
    Result := -Result;
  if Valid and ((P[I] = #0) or (P[I] = '.') and (P[I + 1] = #0) and (Frac = 0)) then
    Code := 0
  else
    Code := I + 1;
end;

function PadLeft(const S: string; Width: Integer): string;
begin
  if Width > 255 then
    Width := 255;
  Result := StringOfChar(' ', Width - Length(S)) + S;
end;

/// 32 bite sığan sayı: 64 bit bölme yapılmaz, metin baştan tam boyunda ayrılır
function _StrUInt32(V: Cardinal; Neg: Boolean): string;
var
  N, P: Integer;
  Q: Cardinal;
begin
  N := 1 + Ord(Neg) + Ord(V >= 10) + Ord(V >= 100) + Ord(V >= 1000) + Ord(V >= 10000) + Ord(V >= 100000) +
    Ord(V >= 1000000) + Ord(V >= 10000000) + Ord(V >= 100000000) + Ord(V >= 1000000000);
  P := _StrNew(N);
  PInteger(@Result)^ := P;
  if Neg then
    PWord(P)^ := Ord('-');
  P := P + N * 2;
  repeat
    Q := V div 10;
    Dec(P, 2);
    PWord(P)^ := Word(48 + V - Q * 10);
    V := Q;
  until V = 0;
end;

function _StrUInt(V: UInt64; Width: Integer): string;
var
  D: array[0..20] of Char;
  N: Integer;
  Q: UInt64;
begin
  if (V <= High(Cardinal)) and (Width <= 1) then
    Exit(_StrUInt32(Cardinal(V), False));
  N := 21;
  repeat
    Q := V div 10;
    Dec(N);
    D[N] := Char(48 + Integer(V - Q * 10));
    V := Q;
  until V = 0;
  SetString(Result, PChar(@D[N]), 21 - N);
  if Width > 21 - N then
    Result := PadLeft(Result, Width);
end;

function _StrInt(V: Int64; Width: Integer): string;
begin
  if V >= 0 then
    Exit(_StrUInt(UInt64(V), Width));
  Result := '-' + _StrUInt(UInt64(-V), 0);
  if Width > Length(Result) then
    Result := PadLeft(Result, Width);
end;

{ Str(V:Width:Decimals). Decimals < 0 ise üslü yazım. Basamaklar D[1]'den
  başlar; yuvarlama taşarsa D[0] = '1' olur. }
function _StrExt(V: Extended; Width, Decimals: Integer): string;
var
  D: array[0..19] of Char;
  B: Int64;
  X: Double;
  E, N, First, Count, I: Integer;

  /// D[Pos + 1]'e bakarak D[Pos]'u yuvarlar
  procedure RoundAt(Pos: Integer);
  begin
    if D[Pos + 1] < '5' then
      Exit;
    while D[Pos] = '9' do
    begin
      D[Pos] := '0';
      Dec(Pos);
    end;
    D[Pos] := Char(Ord(D[Pos]) + 1);
  end;

  /// V = D,DDD * 10^E
  procedure Emit(Digits: Integer);
  begin
    E := 0;
    X := V;
    while X <> 0 do
    begin
      N := (Integer(PInt64(@X)^ shr 52) and $7FF - 1023) * 19728;
      if N < 0 then
        N := -((-N + 65535) div 65536)
      else
        N := N div 65536;
      if N = 0 then
        Break;
      Inc(E, N);
      X := Power10(X, -N);
    end;
    D[0] := '0';
    X := Round(Abs(X) * 1E17);
    if X >= 1E18 then
    begin
      X := X - 1E18;
      D[0] := '1';
      Dec(Digits);
    end;
    PutDigits(Round(X), @D[1], 18);
    D[19] := #0;
    if Digits <= 18 then
      RoundAt(Digits);
  end;

begin
  if Width > 255 then
    Width := 255;
  B := PInt64(@V)^;
  if (B shr 52) and $7FF = $7FF then
  begin
    if B and $FFFFFFFFFFFFF <> 0 then
      Exit(StringOfChar(' ', Width - 3) + 'Nan');
    if B < 0 then
      Exit(StringOfChar(' ', Width - 4) + '-Inf');
    Exit(StringOfChar(' ', Width - 4) + '+Inf');
  end;
  Emit(99);
  if (Decimals < 0) or (Abs(V) > 6.64613997892457936E35) or (Abs(E) > 35) then
  begin
    if Width < 10 then
      Width := 10;
    Emit(Width - 8);
    First := 1;
    if D[0] = '1' then
    begin
      First := 0;
      Inc(E);
    end;
    Count := Width - 9;
    if Count > 17 then
      Count := 17;
    Result := StringOfChar(' ', Width - 26);
    if V < 0 then
      Result := Result + '-'
    else
      Result := Result + ' ';
    Result := Result + D[First] + '.';
    for I := 1 to Count do
      if D[First + I] = #0 then
        Result := Result + '0'
      else
        Result := Result + D[First + I];
    if E < 0 then
      Result := Result + 'E-'
    else
      Result := Result + 'E+';
    N := Length(Result);
    SetLength(Result, N + 4);
    PutDigits(Abs(E), @PChar(Result)[N], 4);
    Exit;
  end;

  Emit(18);
  First := 1;
  if D[0] = '1' then
  begin
    First := 0;
    Inc(E);
  end;
  if Decimals > 216 then
    Decimals := 216;
  N := Decimals + E;
  if (N < 18) and (N >= -1) then
  begin
    I := Ord(D[0]);
    RoundAt(First + N);
    if (First = 1) and (Ord(D[0]) <> I) then
    begin
      First := 0;
      Inc(E);
    end;
  end;
  Result := '';
  if V < 0 then
    Result := '-';
  if E < 0 then
    Result := Result + '0'
  else
    for I := 0 to E do
      if I < 18 then
        Result := Result + D[First + I]
      else
        Result := Result + '0';
  if Decimals > 0 then
  begin
    Result := Result + '.';
    for I := E + 1 to E + Decimals do
      if (I < 0) or (I >= 18) then
        Result := Result + '0'
      else
        Result := Result + D[First + I];
  end;
  if Width > Length(Result) then
    Result := PadLeft(Result, Width);
end;

/// Str(Currency): ondalık basamaklar yuvarlanmaz, kesilir (Delphi Win64 gibi).
function _StrCur(V: Int64; Width, Decimals: Integer): string;
var
  D, Sign: string;
  U: UInt64;
  E, N, I: Integer;
  Neg, Up: Boolean;
begin
  Neg := V < 0;
  U := UInt64(V);
  if Neg then
    U := UInt64(-V);
  D := _StrUInt(U, 0);
  if Decimals < 0 then
  begin
    if Width < 10 then
      Width := 10;
    E := Length(D) - 5;
    if V = 0 then
      E := 0;
    N := Width - 8; // gösterilecek basamak
    if N < Length(D) then
    begin
      Up := D[N + 1] > '5';
      if D[N + 1] = '5' then
      begin
        Up := Odd(Ord(D[N]));
        for I := N + 2 to Length(D) do
          if D[I] <> '0' then
            Up := True;
      end;
      SetLength(D, N);
      if Up then
      begin
        while (N > 0) and (D[N] = '9') do
        begin
          D[N] := '0';
          Dec(N);
        end;
        if N > 0 then
          D[N] := Char(Ord(D[N]) + 1)
        else
        begin
          D := '1' + D;
          Inc(E);
        end;
      end;
    end;
    N := Width - 8;
    while Length(D) < N do
      D := D + '0';
    SetLength(D, N);
    Sign := ' ';
    if Neg then
      Sign := '-';
    Result := Sign + D[1] + '.' + Copy(D, 2, N);
    if E < 0 then
      Result := Result + 'E-00'
    else
      Result := Result + 'E+00';
    E := Abs(E);
    Exit(Result + Char(48 + E div 10) + Char(48 + E mod 10));
  end;
  while Length(D) < 5 do
    D := '0' + D;
  N := Length(D) - 4;
  Result := Copy(D, 1, N);
  if Neg then
    Result := '-' + Result;
  if Decimals > 0 then
    Result := Result + '.' + Copy(D, N + 1, Decimals) + StringOfChar('0', Decimals - 4);
  if Width > Length(Result) then
    Result := PadLeft(Result, Width);
end;

end.
