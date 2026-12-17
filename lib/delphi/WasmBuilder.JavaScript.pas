unit WasmBuilder.JavaScript;

{ JavaScript ile alışveriş nitelikleri. Aynı birim masaüstünde (dcc32/dcc64) ve WASM'da kullanılır.

    [JSExport]                          JavaScript: wasm.methods.Topla(2, 3)
    function Topla(A, B: Integer): Integer;

    [JSImport('console.log')]           tarayıcının kendi fonksiyonu
    procedure Gunluk(const Metin: string);

    [JSImport('sayfa.tikla')]           sayfadaki window.sayfa nesnesinin fonksiyonu
    procedure Tikla(const Id: string; Olay: TProc);

    [JSImport('sayfa.sor', Wasm.Method.Async)]   Promise döndürür; Pascal sonucunu bekler
    function Sor(const Soru: string): Boolean;

  JSImport'lu fonksiyonun gövdesi yazılırsa yalnızca masaüstünde çalışır. Masaüstünde
  hiç çağrılmayacaksa gövde yerine "external 'js' delayed;" yazılabilir. }

interface

type
  {$SCOPEDENUMS ON}
  /// <summary>Options of JSExport and JSImport</summary>
  Wasm = class sealed
  public type
    /// <summary>Objects (classes) that travel between Pascal and JavaScript are copied.
    /// Free: after the call the objects created for it are freed: the parameters, and the result
    /// if the function created it. Keep: Pascal keeps them and frees them itself.</summary>
    Objects = (Free, Keep);
    /// <summary>Async: the JavaScript function gives a Promise (async function, fetch...). Pascal
    /// waits for its result without blocking the page; every exported function that waits
    /// gives a Promise to JavaScript. On the desktop it is an ordinary call.</summary>
    Method = (Sync, Async);
  end;
  {$SCOPEDENUMS OFF}

  /// <summary>Exposes the function to JavaScript. Without a name, the Pascal name is used.</summary>
  JSExportAttribute = class(TCustomAttribute)
  public
    constructor Create(const Name: string = ''); overload;
    constructor Create(Objects: Wasm.Objects); overload;
    constructor Create(const Name: string; Objects: Wasm.Objects); overload;
  end;

  /// <summary>Calling the function runs its JavaScript counterpart. The name is
  /// looked up in the page: 'alert', 'console.log', 'myPage.read' (window.myPage.read).</summary>
  JSImportAttribute = class(TCustomAttribute)
  public
    constructor Create(const Name: string = ''); overload;
    constructor Create(Method: Wasm.Method); overload;
    constructor Create(const Name: string; Method: Wasm.Method); overload;
  end;

implementation

constructor JSExportAttribute.Create(const Name: string);
begin
  inherited Create;
end;

constructor JSExportAttribute.Create(Objects: Wasm.Objects);
begin
  inherited Create;
end;

constructor JSExportAttribute.Create(const Name: string; Objects: Wasm.Objects);
begin
  inherited Create;
end;

constructor JSImportAttribute.Create(const Name: string);
begin
  inherited Create;
end;

constructor JSImportAttribute.Create(Method: Wasm.Method);
begin
  inherited Create;
end;

constructor JSImportAttribute.Create(const Name: string; Method: Wasm.Method);
begin
  inherited Create;
end;

end.
