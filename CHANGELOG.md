# Changelog

## 1.1.0

- A record with properties or private fields is exchanged with JavaScript through its public fields and properties, like a class; its getters and setters run. Before, its private fields were sent and setters were skipped.
- Test page: after a new build, remembered values of fields that no longer exist are dropped instead of failing the call.

## 1.0.0

First public version.

- Compiler that turns Delphi code into WebAssembly, without LLVM or Free Pascal
- Delphi 13 IDE add-in: WASM Library project and Project > WASM Settings, which also shows the version
- Setup program that installs the compiler and the add-in without administrator rights
- `[JSExport]` and `[JSImport]`, including asynchronous JavaScript functions
- Records, classes, interfaces, arrays, dates, `TBytes` and `TStream` exchanged with JavaScript
- Test page generated for every library
- Source-level debugging in the browser, with a Chrome extension that shows Pascal values
- Sets exchanged with JavaScript as numbers, including default values of parameters
- Example program with more than 50 exported methods, for the desktop and the browser
- Benchmark page: C++, C#, Delphi and JavaScript, with the test page of the example as its last tab
