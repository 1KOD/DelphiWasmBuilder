# Test page

With "Create the test page" turned on in WASM Settings, the build writes `Project1.test.html`. Open it with a double-click; no web server is needed. Do not publish it: it is a tool for development.

## Calling methods

- The tree on the left lists the exported methods by unit. Search finds methods and types.
- Each method has a form. Records, classes, arrays and lists can be filled in field by field or as JSON.
- The result is shown with its duration.
- The JSON of a result can be pasted back as a parameter.
- "Copy as JavaScript" gives the code of the call.
- Entered values are remembered after a reload, except chosen files. Reset clears them. After a new build, remembered fields that the type no longer has are dropped, and the page says which.

Models and Enums in the tree describe the types your library exchanges.

## Descriptions

`///` comments directly above methods, types, fields, properties and enumerated values appear on the page. Plain text works, and so do XML tags:

```pascal
/// <summary>Adds the tax to a price</summary>
/// <param name="Rate">Tax rate in percent</param>
/// <returns>The price with tax</returns>
[JSExport]
function AddTax(Price: Currency; Rate: Integer): Currency;
```

The descriptions are written only to the test page, not to the `.wasm` or `.js` file.

## Calls to JavaScript

The "JavaScript console" panel at the bottom shows calls of `[JSImport]` functions, `console` messages and errors. In the JavaScript part of the tree you choose what each function does: call the real one, return a value you typed, or fail. For functions that Pascal waits for, you can also set a delay. This way you can test a library without the page it was written for.

A Pascal function given to JavaScript, such as a click handler, can be run with a button in the panel.
