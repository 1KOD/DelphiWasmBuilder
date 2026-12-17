# Limitations

WasmBuilder stops with an error that names the file and line when it meets something it does not support. The reference for behavior is Delphi Win64.

## Not available in the browser

- VCL and FMX
- Databases
- The Windows API
- The file system
- `WriteLn` and `Halt`

Put such code inside a condition, so the unit still works on the desktop:

```pascal
{$IFNDEF WASM}
procedure SaveToDisk(const FileName: string);
{$ENDIF}
```

The symbols `WASM` and `WASM32` are defined only when WasmBuilder compiles the unit.

## Not supported by the compiler

- `TRttiContext`
- `[weak]` on interfaces
- Overflow checks (`{$Q+}`); range checks (`{$R+}`) work
- Enumerated types with negative values
- Assigning a plain function to a `reference to` type
- `System.Zip` and `System.ZLib`
- Assembler code

## Differences from Delphi Win64

- WebAssembly is 32-bit: pointers take 4 bytes, so `SizeOf` of types that contain pointers is smaller.
- `Trunc` and `Round` raise an error when the result does not fit in `Int64`. Delphi returns a meaningless number.
- `@Obj.Field` raises an error when `Obj` is `nil`. Delphi fails only when the address is used.
- `AnsiCompareStr` sorts by the language of the computer that compiled the library, not by `wasm.locale`.
- Some names and formats of the browser differ from those of Windows, for example short month names in German.

## Messages of the compiler

| Code | Meaning |
|---|---|
| DW001 | Error in the code, with file, line and column |
| DW002 | General error |
| DW100 | A compiler directive that is not checked, such as `{$Q+}` |
| DW101 | There is no file system in the browser |
| DW103 | The Delphi source code was not found |
| DW104 | A property that cannot be copied to JavaScript was skipped |
