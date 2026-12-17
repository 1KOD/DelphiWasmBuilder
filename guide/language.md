# Supported Delphi features

## Language

- Integer and floating-point types, `Currency`, `Comp`
- `string`, `AnsiString`, `ShortString`
- Enumerated types, sets, static and dynamic arrays, pointers
- Records with methods and operators
- Classes, virtual methods, properties, class helpers of the RTL such as `S.ToUpper`
- Interfaces with reference counting
- Generics and anonymous methods
- Exceptions: `try`, `except`, `finally`
- `Variant`, `TValue`, `TypeInfo`
- Range checks (`{$R+}`)
- `initialization` sections; they run after the HTML of the page has been read

## Library

Units of the RTL are compiled from the source code of your Delphi installation. Only the functions you reach go into the `.wasm` file. Commonly used parts:

| Area | Examples |
|---|---|
| Text | `Format`, `IntToStr`, `StringReplace`, `TStringBuilder`, `TStringList`, `TEncoding` |
| Dates | `Now`, `EncodeDate`, `FormatDateTime`, `System.DateUtils` |
| Collections | `TList<T>`, `TObjectList<T>`, `TDictionary<K, V>` |
| Streams | `TMemoryStream`, `TBytesStream`, `TStringStream` |
| Data | `System.JSON`, `System.NetEncoding` (Base64), `System.Hash` (MD5, SHA-2) |
| Math | `System.Math` |

See [Limitations](limitations.md) for what is missing.

## Measuring time

`GetTickCount`, `GetTickCount64` and `TStopwatch` use the clock of the browser (`performance.now()`). In the browser, `GetTickCount` needs no extra unit. It counts from the moment the page was opened.

```pascal
var
  Watch: TStopwatch;
begin
  Watch := TStopwatch.StartNew;
  Calculate;
  Log(Format('%d ms', [Watch.ElapsedMilliseconds]));
end;
```
