# WasmBuilder

[![Live benchmark](https://img.shields.io/badge/Live_benchmark-open-1b3fd8?style=for-the-badge&logo=webassembly&logoColor=white)](https://1kod.github.io/DelphiWasmBuilder/)
[![Feature demo](https://img.shields.io/badge/Feature_demo-open-b3202f?style=for-the-badge&logo=delphi&logoColor=white)](https://1kod.github.io/DelphiWasmBuilder/demo.html)
[![Download](https://img.shields.io/badge/Download-setup-2ea043?style=for-the-badge)](https://github.com/1KOD/DelphiWasmBuilder/releases/latest)
[![Video](https://img.shields.io/badge/Video-90_seconds-ff0000?style=for-the-badge&logo=youtube&logoColor=white)](https://youtu.be/TnE08XtOuQg)

Compile Delphi (Object Pascal) code to WebAssembly. The same `.pas` file runs in your desktop program and in the browser.

WasmBuilder is a compiler of its own plus a Delphi IDE add-in. It writes `.wasm` directly: no LLVM and no Free Pascal.

## Watch

[![DelphiWasmBuilder in 90 seconds](https://img.youtube.com/vi/TnE08XtOuQg/maxresdefault.jpg)](https://youtu.be/TnE08XtOuQg)

A 90-second video: Delphi code compiled to WebAssembly and called from the browser.

## Try it in your browser

Nothing to install:

- **[https://1kod.github.io/DelphiWasmBuilder/](https://1kod.github.io/DelphiWasmBuilder/)** compares the speed of the same algorithms in C++, C#, Delphi and JavaScript.
- **[https://1kod.github.io/DelphiWasmBuilder/demo.html](https://1kod.github.io/DelphiWasmBuilder/demo.html)** runs more than 50 methods of a Delphi program: records, classes, dates, files, JSON and more.

## Example

```pascal
unit Hello;

interface

uses WasmBuilder.JavaScript;

[JSExport]
function Add(A, B: Integer): Integer;

implementation

function Add(A, B: Integer): Integer;
begin
  Result := A + B;
end;

end.
```

```html
<script src="output/Project1.wasm.js"></script>
<script>
  wasm.ready(() => console.log(wasm.methods.Add(2, 3))); // 5
</script>
```

## Features

- `[JSExport]` and `[JSImport]` attributes, as in C#
- Strings, `Currency`, dates, records, classes, interfaces, arrays, `TBytes` and `TStream` are converted to JavaScript and back
- `Wasm.Method.Async`: Pascal code can wait for a JavaScript Promise without freezing the page
- Uses the RTL source of your own Delphi installation: generics collections, `TStringList`, streams, `System.JSON`, `System.Hash` and more
- Only the code that is reached goes into the `.wasm` file
- A test page with a form for every exported method
- Debugging of the `.pas` source in the browser

Not available in the browser: VCL and FMX, databases, the Windows API, the file system, `TRttiContext`. Put such code inside `{$IFNDEF WASM} … {$ENDIF}`. Anything unsupported stops with an error that names the file and line.

## Requirements

- Windows
- Delphi 13 with the RTL source code (`source\rtl`)

## Installation

1. Download `WasmBuilderSetup` from [Releases](https://github.com/1KOD/DelphiWasmBuilder/releases).
2. Close Delphi and run it. Administrator rights are not needed.
3. Start Delphi. File > New > Other > Delphi now contains "WASM Library".

The setup is not digitally signed, so Windows may warn about an unknown publisher. To remove WasmBuilder, use "Installed apps" in the Windows settings.

The optional [Chrome extension](guide/debugging.md) for debugging is in the `chrome-extension` folder of the installation, `%LOCALAPPDATA%\Programs\WasmBuilder` by default. Chrome only lets you add it by hand.

### From the source code

1. Clone this repository into a folder that will stay in place.
2. Close Delphi and build the compiler and the add-in:

   ```powershell
   .\build.cmd
   ```

3. Register the add-in:

   ```powershell
   powershell -ExecutionPolicy Bypass -File install.ps1
   ```

To remove the add-in, close Delphi and run `install.ps1 -Uninstall`.

## Usage

**New library:** File > New > Other > Delphi > WASM Library.

**Existing program:** open Project > WASM Settings and select "Also build for WASM". Only the units that contain `[JSExport]` are compiled; forms stay on the desktop.

**Command line:**

```bat
bin\WasmBuild.exe Project1.dpr -o output
```

The output is `Project1.wasm`, the loader `Project1.wasm.js` and, if enabled, the test page `Project1.test.html`.

A complete program is in [examples/Demo](examples/Demo): a desktop program whose units also run in the browser. It covers records, classes, interfaces, dates, files, JSON, asynchronous calls and more. Build `DelphiWasmDemo.dproj`, then open `index.html`.

Browsers do not load a separate `.wasm` file into a page opened by double-click. Use a web server, or turn on "Embed the .wasm in the .js file" in WASM Settings.

## Guide

- [Projects, settings and command line](guide/projects.md): new and existing projects, files to publish
- [Working with JavaScript](guide/javascript.md): `[JSExport]`, `[JSImport]`, type conversions, waiting for a Promise
- [Classes and interfaces](guide/classes.md): how objects are copied and who frees them
- [Test page](guide/test-page.md): try every exported method without writing a page
- [Debugging in the browser](guide/debugging.md): breakpoints in `.pas` files and the Chrome extension
- [Supported Delphi features](guide/language.md): language, library, measuring time
- [Limitations](guide/limitations.md): what is not supported and what differs from Delphi

## Repository layout

| Folder | Content |
|---|---|
| `src` | Compiler |
| `lib` | Runtime library of the compiler |
| `ide` | Delphi IDE add-in |
| `chrome-extension` | Shows Pascal values in Chrome DevTools |
| `guide` | Documentation |
| `examples` | Example programs |
| `benchmark` | Source of the benchmark page |
| `docs` | Published benchmark page and feature demo, generated by `benchmark\build.ps1` |

`bin` and `lib` must stay side by side.

## License

[MIT](LICENSE)

Delphi's own source code is not part of this repository; it is read from your installation. Delphi is a trademark of Embarcadero Technologies.
