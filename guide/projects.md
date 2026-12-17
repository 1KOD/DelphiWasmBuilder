# Projects, settings and command line

## A new library

File > New > Other > Delphi > WASM Library creates a project that builds the `.wasm` file after every compile. The result is in the `output` folder.

## An existing program

Select Project > WASM Settings > "Also build for WASM". Compile the program as usual; the `.wasm` file is built as well.

- Only units listed in the `.dpr` file with `in '...'` that contain `[JSExport]` are compiled, together with the units they use.
- Forms and the `begin..end` part of the program are left out.
- Move code for the desktop only inside `{$IFNDEF WASM} … {$ENDIF}`.

The check box adds a command to the post-build event of the project. Your other commands stay as they are.

## Settings

Project > WASM Settings saves to `Project1.wasm.ini`, next to the project:

| Key in `[WASM]` | Meaning | If missing |
|---|---|---|
| `MakeJs` | Write the loader `Project1.wasm.js` | 1 |
| `EmbedWasm` | Put the `.wasm` inside the `.js` file | 0 |
| `MakeTestPage` | Write the test page `Project1.test.html` | 1 |
| `OpenAfterBuild` | Open the test page after the build | 0 |
| `DebugInfo` | [Debug the `.pas` source in the browser](debugging.md); ignored in Release builds | 0 |

**`EmbedWasm`:** browsers do not load a separate `.wasm` file into a page opened by double-click (`file://`). Turn this on if the page must work without a web server. The embedded data is about a third larger.

The settings window itself can be shown in English or Turkish. The version of WasmBuilder is shown at the bottom left.

## Files to publish

Build with the Release configuration and publish `Project1.wasm.js`. Publish `Project1.wasm` as well, in the same folder, unless it is embedded. The test page is not needed.

## Command line

```bat
bin\WasmBuild.exe Project1.dpr -o output -DNAME1;NAME2 -U..\common;..\shared -config Release
```

| Option | Meaning |
|---|---|
| `-o Folder` | Output folder |
| `-DNAME1;NAME2` | Conditional symbols |
| `-UFolder1;Folder2` | Folders to search for units |
| `-config Release` | Leave out debug information |

Messages use the MSBuild format and the exit code is not zero after an error, so the compiler can be used in build scripts. The Delphi installation, with its RTL source code, is needed on that computer too.

## Where units are found

1. Folders given with `-U`
2. Search paths of the `.dproj` file. Its conditional symbols are used too, except `DEBUG` and `RELEASE`
3. Library paths of the IDE
4. The runtime library of WasmBuilder and the RTL source code of Delphi

## Conditional symbols

`WASM`, `WASM32`, `PUREPASCAL`, `UNICODE`, `CPU32BITS` and `VER370` are defined.
