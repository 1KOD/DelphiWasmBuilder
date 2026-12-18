# Working with JavaScript

Add `WasmBuilder.JavaScript` to the `uses` clause. Both attributes work on unit-level functions and on `class ... static` methods.

## Calling Pascal from JavaScript

```pascal
[JSExport]                    // wasm.methods.Add(2, 3)
function Add(A, B: Integer): Integer;

[JSExport('priceWithTax')]    // wasm.methods.priceWithTax(100, 20)
function AddTax(Price: Currency; Rate: Integer): Currency;

type
  TMathTools = class
  public
    [JSExport]                // wasm.methods.Square(4)
    class function Square(X: Double): Double; static;
  end;
```

Default parameter values also work in JavaScript. A missing value, a value of the wrong type or a number outside the range of the Pascal type raises an error.

The older `exports` section of a library works too: `exports Add name 'add';`

Load the generated `.wasm.js` file and wait until the library is ready:

```html
<script src="output/Project1.wasm.js"></script>
<script>
  wasm.ready(() => {
    console.log(wasm.methods.Add(2, 3));
  });
</script>
```

`await wasm.ready()` works too, and `wasm.loaded` tells whether loading has finished. Calling a method earlier raises an error.

Several libraries on one page share the same `wasm` object, so their method names must differ.

| Object | Content |
|---|---|
| `wasm.methods` | Exported functions |
| `wasm.models` | Records, classes and interfaces, as JavaScript classes |
| `wasm.enums` | Enumerated types: `wasm.enums.TColor.Red` |
| `wasm.locale` | Language of `FormatSettings` |

Only types that exported or imported functions use are in `models` and `enums`. If two units have a type with the same name, the second one is `wasm.models["Unit2.TOrder"]`.

## Calling JavaScript from Pascal

```pascal
[JSImport('console.log')]
procedure Log(const Text: string); external 'js' delayed;

[JSImport('page.onClick')]    // window.page.onClick
procedure OnClick(const Id: string; Handler: TProc); external 'js' delayed;
```

- The name is looked up in `window` when the function is called. Names declared with `const` or `let` are not in `window`.
- If the name is missing, or the JavaScript function throws, Pascal gets an exception that it can catch.
- Instead of `external 'js' delayed` you can write a body. The body runs **only on the desktop**; in the browser the JavaScript function is called.
- A Pascal function passed as a parameter, such as `Handler`, arrives as a JavaScript function. Anonymous methods work. `procedure of object` does not.
- A JavaScript function cannot be passed to a `[JSExport]` function.

The page for the example above:

```js
window.page = {
  onClick: (id, handler) => { document.getElementById(id).onclick = () => handler(); }
};
```

## Waiting for a Promise

With `Wasm.Method.Async`, Pascal waits for the result of a JavaScript Promise. The page does not freeze.

```pascal
[JSImport('page.load', Wasm.Method.Async)]
function Load(const Url: string): string; external 'js' delayed;

[JSExport]
function LengthOf(const Url: string): Integer;
begin
  try
    Result := Length(Load(Url));
  except
    on E: Exception do   // the Promise was rejected
      Result := -1;
  end;
end;
```

```js
window.page = {
  load: async (url) => (await fetch(url)).text()
};

const length = await wasm.methods.LengthOf('data.txt');
```

Every exported function that reaches such a call returns a Promise, so call it with `await`. Nothing else changes in the Pascal code: loops, `try/finally` and nested calls work as usual, and so do click handlers that wait.

These cannot wait, and the compiler reports an error: constructors, destructors, `initialization` sections, virtual and interface methods, functions called through a variable, and functions that contain `goto`.

## Types

| Pascal | JavaScript |
|---|---|
| `Integer`, `Double`, `Currency` and other numbers | number |
| `Int64`, `UInt64` | BigInt |
| `Boolean` | `true` / `false` |
| `string` | string |
| `TDateTime`, `TDate` | `Date`, in local time; `0` is `null` |
| `TTime` | `"14:30:00"` |
| enumerated type | number; when passing a value, the name also works |
| set of up to 64 elements | number with one bit per element; BigInt if the set takes 8 bytes |
| `record` | object of `wasm.models` |
| class, interface | object of `wasm.models`, a copy ([details](classes.md)) |
| `TArray<T>`, arrays, `TList<T>`, `TObjectList<T>`, `TStringList` | array |
| `TBytes`, `TStream` | `Uint8Array` |

`AnsiString` and `Variant` cannot be exchanged.

### Records

A record with only public fields is copied field by field. A record that has properties or private fields is copied like a [class](classes.md): only its public fields and properties go to JavaScript, and their getters and setters run.

```pascal
type
  TStudent = record
  private
    FName: string;
    procedure SetName(const Value: string);
    function GetInitial: Char;
  public
    property Name: string read FName write SetName;   // SetName runs for a value from JavaScript
    property Initial: Char read GetInitial;            // read-only: sent to JavaScript, ignored when given
  end;
```

```js
const s = wasm.methods.Check({ Name: 'Ada' });   // not { FName: 'Ada' }
console.log(s.Name, s.Initial);
```

The properties given by JavaScript are set in the order Pascal declares them, starting from an empty record. `new wasm.models.TStudent()` has the values that the getters give for an empty record.

### Sets

For a set of an enumerated type, the names are in `wasm.enums`. With `TDays = set of TDay`, the set `[Monday, Friday]` is:

```js
const { TDay } = wasm.enums;
const days = 1 << TDay.Monday | 1 << TDay.Friday;
```

### Dates

Instead of a `Date` you can pass text: `"2026-12-31"`, `"2026-12-31T14:30"` (local time), or with `Z` or an offset such as `+03:00`. Numbers are refused, because a number could mean Delphi days or JavaScript milliseconds.

### Files

`TBytes` and `TStream` accept a `Uint8Array`, an `ArrayBuffer`, a `DataView` or an array of numbers. Read a chosen file first:

```js
const bytes = await file.arrayBuffer();
wasm.methods.Import(bytes);
```

A returned stream is copied completely, whatever its `Position` is.

## Language

`FormatSettings` is filled from the language of the browser before the `initialization` sections run. Change it at any time:

```js
wasm.locale = 'de-DE';
wasm.locale = null;      // back to the language of the browser
```

In Pascal, `TFormatSettings.Create('de-DE')` gives the formats of one language.
