unit WC.DebugInfo;

{ Tarayıcıda hata ayıklarken değişkenlerin değerini göstermek için gereken bilgi:
  hangi değişken nerede duruyor, türü ne, türün içinde ne var. Chrome eklentisi
  (chrome-extension\pascal.js) okur. Kaynak haritasının "x_wasmbuilder" alanına JSON olarak yazılır:
    base    kod bölümünün dosyadaki yeri; s, e, r bunsuz, dosyanın başına göredir
    types   türler; öbür yerlerde sıra numarasıyla geçer
            p özellikler: okunduğu alanın yolu; "" okunamıyor; fonksiyonla okunuyorsa işlev (aşağıda)
    units   kullanıcının birimleri: v global değişkenler, c sabitler, g parametresiz işlevler;
            x birimde adı geçen ama başka birimden gelenler, içi aynı
    funcs   n adı, s başı, e sonu; kullanıcınınkilerde ayrıca r yerellerin hazır olduğu yer, u birimi,
            a JavaScript'i bekleyen fonksiyon,
            v değişkenler: [ad, tür, wasm yereli, yol, kaç fonksiyon dışarıda, üst sınırın yeri]
    cp      ShortString ve AnsiChar'ın kod sayfası
    code    .wasm dosyasının kod bölümünün sonuna kadarı, base64: eklenti işlevleri bununla hesaplar
  İşlev: [tür, wasm fonksiyonu, virtual tablosundaki yeri veya -1, Self (0 yok, 1 nesne, 2 sınıf),
  bellekte dönen sonucun boyu veya 0, özelliğin index değeri]
  Yol boşsa değer yerelin kendisidir. Değilse yerel bir adrestir: sonuncu dışındaki
  her adım eklenip oradaki adres okunur, sonuncusu yalnızca eklenir. }

interface

uses
  System.SysUtils, System.Generics.Collections, WC.Ast;

type
  TVarPlace = record
    Sym: TSym;
    Local: Integer;
    Path: TArray<Integer>;
    Level: Integer;         // 0: bu fonksiyonun, 1: bir dıştakinin...
    High: Integer;          // açık dizinin üst sınırını tutan yerel, yoksa -1
  end;

  TUnitSym = function(U: TUnitFile; const Key: string): TSym of object;

  TDebugInfo = class
  private
    FUnitSym: TUnitSym;
    FIndex: TDictionary<TType, Integer>;
    FTypes: TList<TType>;
    FFuncs, FUnits: TList<string>;
    FUnitIndex: TDictionary<TUnitFile, Integer>;
    FClassAddr: TDictionary<TType, Integer>;
    function TypeText(T: TType): string;
    function Members(T: TType): string;
    function Consts(Scope: TScope): string;
    function FuncText(S: TSym; T: TType; Index: TExpr = nil): string;
    function UnitNames(U: TUnitFile): string;
  public
    constructor Create(ClassAddr: TDictionary<TType, Integer>; UnitSym: TUnitSym);
    destructor Destroy; override;
    function TypeIndex(T: TType): Integer;
    procedure AddUnit(U: TUnitFile);
    procedure AddLib(const Name: string; First, Last: Integer);
    procedure AddFunc(R: TRoutine; const Name: string; First, Last, Ready: Integer; const Vars: TArray<TVarPlace>);
    function Json(Base: Integer; const Code: TBytes): string;
  end;

implementation

uses
  Winapi.Windows, System.StrUtils, System.NetEncoding, WC.Lexer, WC.Web;

constructor TDebugInfo.Create(ClassAddr: TDictionary<TType, Integer>; UnitSym: TUnitSym);
begin
  inherited Create;
  FUnitSym := UnitSym;
  FClassAddr := ClassAddr;
  FIndex := TDictionary<TType, Integer>.Create;
  FTypes := TList<TType>.Create;
  FFuncs := TList<string>.Create;
  FUnits := TList<string>.Create;
  FUnitIndex := TDictionary<TUnitFile, Integer>.Create;
end;

destructor TDebugInfo.Destroy;
begin
  FIndex.Free;
  FTypes.Free;
  FFuncs.Free;
  FUnits.Free;
  FUnitIndex.Free;
  inherited;
end;

function TDebugInfo.TypeIndex(T: TType): Integer;
begin
  if T = nil then
    Exit(-1);
  if not FIndex.TryGetValue(T, Result) then
  begin
    Result := FTypes.Add(T);
    FIndex.Add(T, Result);
  end;
end;

function ConstText(S: TSym): string;
begin
  case S.Typ.Kind of
    tyInt, tyEnum, tyBool, tyChar, tyCurrency: Result := JsonText(IntToStr(S.Val.I));
    tyFloat: Result := JsonText(FloatToStr(S.Val.F, TFormatSettings.Invariant));
    tyString, tyStr: Result := JsonText(S.Val.S);
  else
    Result := '';
  end;
end;

function TDebugInfo.Consts(Scope: TScope): string;
var
  S: TSym;
  V: string;
begin
  Result := '';
  if Scope = nil then
    Exit;
  for S in Scope.Values do
    if (S.Kind = skConst) and (S.Typ <> nil) and (S.Name <> '') then
    begin
      V := ConstText(S);
      if V <> '' then
        Result := Result + IfThen(Result <> '', ',') + Format('[%s,%d,%s]', [JsonText(S.Name), TypeIndex(S.Typ), V]);
    end;
end;

procedure Append(var List: string; const Item: string);
begin
  if List <> '' then
    List := List + ',';
  List := List + Item;
end;

/// Parametresiz işlevin veya özelliği okuyanın çağrı bilgisi; programda yoksa ''
function TDebugInfo.FuncText(S: TSym; T: TType; Index: TExpr): string;
var
  R: TRoutine;
  Mode, Size: Integer;
begin
  for R in S.Routines do
    if (R.ResultType <> nil) and (Length(R.Visible) = Ord(Index <> nil)) then
    begin
      // Virtual metodun kendisi değil alt sınıftaki karşılığı üretilmiş olabilir
      if R.Async or R.IsExternal or (R.Level > 0) or (R.Kind <> rkProc) or (R.Index < 0) and (R.Slot < 0) then
        Continue;
      Mode := Ord(R.SelfSym <> nil);
      if (Mode = 1) and R.ClassMeth then
        Mode := 2;
      Size := 0;
      if not R.ResultType.IsScalar then
        Size := R.ResultType.Size;
      if T = nil then
        T := R.ResultType;
      Result := Format('[%d,%d,%d,%d,%d', [TypeIndex(T), R.Index, R.Slot, Mode, Size]);
      if Index <> nil then
        Result := Result + ',' + Index.Val.I.ToString;
      Exit(Result + ']');
    end;
  Result := '';
end;

/// Alanlar, okunabilen özellikler ve sınıf değişkenleri
function TDebugInfo.Members(T: TType): string;
var
  S, P: TSym;
  F, Props, Vars, Path: string;
begin
  F := '';
  if T.Fields <> nil then
    for S in T.Fields do
      if S.Typ <> nil then
        F := F + IfThen(F <> '', ',') + Format('[%s,%d,%d]', [JsonText(S.Name), TypeIndex(S.Typ), S.Ofs]);
  Result := ',"f":[' + F + ']';
  if (T.Members = nil) or (T.UnitFile = nil) then
    Exit;
  Props := '';
  Vars := '';
  for S in T.Members.Values do
    if (S.Kind = skProperty) and not S.Indexed and (S.Getter <> nil) then
    begin
      Path := '""';
      if S.Getter.Kind in [skField, skVar] then
      begin
        Path := S.Getter.Name;
        for P in S.GetPath do
          if P <> S.Getter then
            Path := Path + '.' + P.Name;
        Path := JsonText(Path);
      end
      else if (S.Getter.Kind = skRoutine) and (S.Typ <> nil) then
      begin
        F := FuncText(S.Getter, S.Typ, S.PropIndex);
        if F <> '' then
          Path := F;
      end;
      // Kütüphanenin programda kullanılmayan özellikleri dosyayı büyütmesin
      if (Path <> '""') or not T.UnitFile.IsLib then
        Append(Props, JsonText(S.Name) + ':' + Path);
    end
    else if not T.UnitFile.IsLib and (S.Kind = skRoutine) then
    begin
      F := FuncText(S, nil);
      if F <> '' then
        Append(Props, JsonText(S.Name) + ':' + F);
    end
    else if not T.UnitFile.IsLib and (S.Kind = skVar) and (S.Addr >= 0) and (S.Typ <> nil) then
      Append(Vars, Format('[%s,%d,%d]', [JsonText(S.Name), TypeIndex(S.Typ), S.Addr]));
  if Props <> '' then
    Result := Result + ',"p":{' + Props + '}';
  if Vars <> '' then
    Result := Result + ',"v":[' + Vars + ']';
end;

function TDebugInfo.TypeText(T: TType): string;
var
  S: TSym;
  Names: string;
  Addr: Integer;
begin
  Result := '"n":' + JsonText(T.Title);
  case T.Kind of
    tyInt: Result := Result + Format(',"k":"int","s":%d%s', [T.Size, IfThen(not T.Signed, ',"u":1')]);
    tyFloat: Result := Result + Format(',"k":"flt","s":%d%s', [T.Size, IfThen(T.DateKind <> '', ',"d":"' + T.DateKind + '"')]);
    tyCurrency: Result := Result + ',"k":"cur"';
    tyBool: Result := Result + Format(',"k":"bool","s":%d', [T.Size]);
    tyChar: Result := Result + Format(',"k":"chr","s":%d', [T.Size]);
    tyEnum:
      begin
        Names := '';
        if T.Root.Fields <> nil then
          for S in T.Root.Fields do
            Names := Names + IfThen(Names <> '', ',') + Format('"%d":%s', [S.Val.I, JsonText(S.Name)]);
        Result := Result + Format(',"k":"enum","s":%d,"e":{%s}', [T.Size, Names]);
      end;
    tySet: Result := Result + Format(',"k":"set","s":%d,"b":%d,"t":%d', [T.Size, T.Base, TypeIndex(T.Elem)]);
    tyString, tyStr: Result := Result + ',"k":"str"';
    tyAnsi: Result := Result + ',"k":"ansi"';
    tyDynArray: Result := Result + Format(',"k":"dyn","t":%d,"s":%d', [TypeIndex(T.Elem), T.Elem.Size]);
    tyOpenArray: Result := Result + Format(',"k":"open","t":%d,"s":%d', [TypeIndex(T.Elem), T.Elem.Size]);
    tyArray:
      if T.Short then
        Result := Result + ',"k":"short"'
      else
        Result := Result + Format(',"k":"arr","t":%d,"s":%d,"lo":%d,"hi":%d', [TypeIndex(T.Elem), T.Elem.Size,
          T.Index.Lo, T.Index.Hi]);
    tyRecord:
      if T.Vari <> 0 then
        Result := Result + ',"k":"vari"'
      else
        Result := Result + ',"k":"rec"' + Members(T);
    tyClass:
      begin
        Result := Result + ',"k":"cls"' + Members(T);
        if T.Parent <> nil then
          Result := Result + ',"q":' + TypeIndex(T.Parent).ToString;
        if FClassAddr.TryGetValue(T, Addr) then
          Result := Result + ',"a":' + Addr.ToString;
      end;
    tyIntf:
      begin
        Result := Result + ',"k":"intf"' + Members(T);
        if T.Parent <> nil then
          Result := Result + ',"q":' + TypeIndex(T.Parent).ToString;
      end;
    tyClassRef: Result := Result + ',"k":"cref"';
    tyPointer: Result := Result + Format(',"k":"ptr","t":%d', [TypeIndex(T.Elem)]);
    tyProc, tyMethod, tyRef: Result := Result + ',"k":"fn"';
  else
    Result := Result + ',"k":"ptr","t":-1';
  end;
  Result := '{' + Result + '}';
end;

/// Birimde adı geçen parametresiz işlevler ve başka birimlerin sabit ve değişkenleri
function TDebugInfo.UnitNames(U: TUnitFile): string;
var
  Seen: TDictionary<string, Boolean>;
  Own: Boolean;
  I: Integer;
  S: TSym;
  V, C, G, X, F: string;
begin
  V := '';
  C := '';
  G := '';
  X := '';
  Seen := TDictionary<string, Boolean>.Create;
  try
    for I := 0 to U.Tokens.Count - 1 do
      if (U.Tokens[I].Kind = tkIdent) and Seen.TryAdd(U.Tokens[I].Key, True) then
      begin
        S := FUnitSym(U, U.Tokens[I].Key);
        if (S = nil) or (S.Name = '') then
          Continue;
        if S.Kind = skRoutine then
        begin
          F := FuncText(S, nil);
          if F = '' then
            Continue;
          Own := U.Intf.ContainsKey(U.Tokens[I].Key) or U.Impl.ContainsKey(U.Tokens[I].Key);
          F := JsonText(S.Name) + ':' + F;
          if Own then Append(G, F) else Append(X, F);
        end
        else if (S.UnitFile <> U) and (S.Typ <> nil) and not U.Intf.ContainsKey(U.Tokens[I].Key) and
          not U.Impl.ContainsKey(U.Tokens[I].Key) then
          if S.Kind = skConst then
          begin
            F := ConstText(S);
            if F <> '' then
              Append(C, Format('[%s,%d,%s]', [JsonText(S.Name), TypeIndex(S.Typ), F]));
          end
          else if (S.Kind = skVar) and (S.Addr >= 0) then
            Append(V, Format('[%s,%d,%d]', [JsonText(S.Name), TypeIndex(S.Typ), S.Addr]));
      end;
  finally
    Seen.Free;
  end;
  Result := Format('"g":{%s},"x":{"v":[%s],"c":[%s],"g":{%s}}', [G, V, C, X]);
end;

procedure TDebugInfo.AddUnit(U: TUnitFile);
var
  Vars, C, D: string;

  procedure Add(Scope: TScope);
  var
    S: TSym;
  begin
    if Scope <> nil then
      for S in Scope.Values do
        // Adresi olmayanı program hiç kullanmıyor
        if (S.Kind = skVar) and (S.Owner = nil) and (S.Addr >= 0) and (S.Typ <> nil) and not S.Name.StartsWith('$') then
          Vars := Vars + IfThen(Vars <> '', ',') + Format('[%s,%d,%d]', [JsonText(S.Name), TypeIndex(S.Typ), S.Addr]);
  end;

begin
  Vars := '';
  Add(U.Intf);
  Add(U.Impl);
  C := Consts(U.Intf);
  D := Consts(U.Impl);
  if (C <> '') and (D <> '') then
    C := C + ',';
  FUnitIndex.Add(U, FUnits.Add(Format('{"n":%s,"v":[%s],"c":[%s],%s}', [JsonText(U.Name), Vars, C + D, UnitNames(U)])));
end;

/// Delphi kütüphanesinin fonksiyonu: yalnızca adı gösterilir
procedure TDebugInfo.AddLib(const Name: string; First, Last: Integer);
begin
  FFuncs.Add(Format('{"n":%s,"s":%d,"e":%d}', [JsonText(Name), First, Last]));
end;

procedure TDebugInfo.AddFunc(R: TRoutine; const Name: string; First, Last, Ready: Integer; const Vars: TArray<TVarPlace>);
var
  V: TVarPlace;
  Text, Path, C: string;
  I, U: Integer;
begin
  Text := '';
  for V in Vars do
  begin
    Path := '';
    for I in V.Path do
      Path := Path + IfThen(Path <> '', ',') + I.ToString;
    Text := Text + IfThen(Text <> '', ',') + Format('[%s,%d,%d,[%s],%d%s]', [JsonText(V.Sym.Name), TypeIndex(V.Sym.Typ),
      V.Local, Path, V.Level, IfThen(V.High >= 0, ',' + V.High.ToString)]);
  end;
  if not FUnitIndex.TryGetValue(R.UnitFile, U) then
    U := -1;
  C := Consts(R.Scope);
  FFuncs.Add(Format('{"n":%s,"s":%d,"e":%d,"r":%d,"u":%d,"v":[%s]%s}', [JsonText(Name), First, Last, Ready, U, Text,
    IfThen(R.Async, ',"a":1') + IfThen(C <> '', ',"c":[' + C + ']')]));
end;

function TDebugInfo.Json(Base: Integer; const Code: TBytes): string;
var
  Types: TStringBuilder;
  T: TPair<TType, Integer>;
  I: Integer;
  Encoder: TBase64Encoding;
begin
  // Değişkenin türü ata sınıf olabilir: oluşturulan her kullanıcı sınıfı bulunabilmeli
  for T in FClassAddr do
    if (T.Key.UnitFile <> nil) and not T.Key.UnitFile.IsLib then
      TypeIndex(T.Key);
  Encoder := TBase64Encoding.Create(0);
  Types := TStringBuilder.Create;
  try
    // TypeText listeye yeni türler ekler
    I := 0;
    while I < FTypes.Count do
    begin
      if I > 0 then
        Types.Append(',');
      Types.Append(TypeText(FTypes[I]));
      Inc(I);
    end;
    Result := Format('{"version":2,"base":%d,"cp":%d,"types":[', [Base, GetACP]) + Types.ToString + '],"units":[' +
      string.Join(',', FUnits.ToArray) + '],"funcs":[' + string.Join(',', FFuncs.ToArray) + '],"code":"' +
      Encoder.EncodeBytesToString(Code) + '"}';
  finally
    Types.Free;
    Encoder.Free;
  end;
end;

end.
