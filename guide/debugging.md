# Debugging in the browser

You can open the `.pas` files in the developer tools of the browser, set breakpoints and step through the code.

> **Do not publish debug builds.** They contain your Pascal source code. Release builds do not.

## Turning it on

1. Select Project > WASM Settings > "Debug the .pas source in the browser".
2. Build with the **Debug** configuration.
3. Open the page and the developer tools (F12). Your units are in the Sources panel.

On the command line, set `DebugInfo=1` in the `[WASM]` section of `Project1.wasm.ini`. With `-config Release` no debug information is written.

Debug builds are larger and slower: do not measure speed with them.

## Seeing Pascal values

Without an extension the browser shows only plain numbers; strings, objects and arrays appear as addresses. The Chrome extension of WasmBuilder shows their values.

1. Open `chrome://extensions`.
2. Turn on Developer mode.
3. Choose "Load unpacked" and select the `chrome-extension` folder.
4. Close the developer tools and open them again.

You can then:

- hover over a name to see its value
- look at local variables in Scope
- type expressions such as `Order.Total`, `List[0]` or `P^` in Watch and in the console

Properties with a getter are calculated on a copy of the memory, so looking at a value does not change your program. If a value cannot be calculated, for example because the getter calls JavaScript, the reason is shown instead.

## Good to know

- Files are listed with the extra extension `.ts`, for example `Order.pas.ts`. Chrome chooses the language by the extension and does not know Pascal.
- In the displayed source, some `:=` and `<>` signs are replaced by look-alike characters. Do not copy code from the developer tools into Delphi.
- F10 steps line by line. At a line that waits for a Promise, set a breakpoint on the next line and continue.
- Chrome shows no value box for type names, for functions with parameters, or for names with non-English letters. Use Scope for those variables.
- Debug builds write a copy of the sources to `Project1.debug`. Do not publish that folder either.
