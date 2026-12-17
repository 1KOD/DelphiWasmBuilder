program DelphiWasmDemo;

{ An ordinary VCL program. One build gives two results:
    output\DelphiWasmDemo.exe     the desktop program
    output\DelphiWasmDemo.wasm    only the units that contain [JSExport]
  The form and the begin..end part below are not in the .wasm file.

  Open index.html to use the library in a web page, or
  output\DelphiWasmDemo.test.html to call every method. }

uses
  Vcl.Forms,
  MainForm in 'MainForm.pas' {DemoForm},
  Calculator in 'Calculator.pas',
  TextTools in 'TextTools.pas',
  Dates in 'Dates.pas',
  Orders in 'Orders.pas',
  Files in 'Files.pas',
  Algorithms in 'Algorithms.pas',
  AllTypes in 'AllTypes.pas',
  Browser in 'Browser.pas';

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.Title := 'Delphi WebAssembly Demo';
  Application.CreateForm(TDemoForm, DemoForm);
  Application.Run;
end.
