unit Browser;

{ Pascal calls JavaScript: functions of the browser, functions of the page, events and
  waiting for a Promise. Except for SayHello, these work only in the browser.

  The app.* functions are in index.html. The test page does not have them: choose an
  answer for them in the JavaScript part of its tree. }

interface

uses
  WasmBuilder.JavaScript;

/// <summary>Shows a message: alert in the browser, ShowMessage on the desktop</summary>
[JSExport]
procedure SayHello(const Name: string = 'world');

/// <summary>Writes lines to the console of the browser</summary>
[JSExport]
procedure WriteToConsole(const Text: string = 'Hello from Pascal'; Times: Integer = 3);

/// <summary>Asks the browser whether it keeps the data of this page for good</summary>
/// <remarks>Waits for navigator.storage.persisted(), so it returns a Promise:
/// await wasm.methods.StorageReport()</remarks>
[JSExport]
function StorageReport: string;

/// <summary>Asks first, then deletes a record on the server</summary>
/// <remarks>Waits twice: app.confirm returns true or false, app.deleteRecord the number of
/// records that remain. A rejected Promise is an ordinary exception in Pascal.
/// On the test page, first choose answers for both in the JavaScript part of the tree.</remarks>
[JSExport]
function DeleteRecord(Id: Integer = 5): string;

/// <summary>Downloads several files one after the other and reports the progress</summary>
/// <returns>Total number of characters</returns>
/// <remarks>Waits in a loop with try/finally, while the page stays usable.
/// On the test page, first choose answers for app.download and app.progress.</remarks>
[JSExport]
function DownloadAll(const Names: TArray<string>): Integer;

/// <summary>Connects the buttons of index.html with Pascal code</summary>
/// <remarks>The page calls it once. Anonymous methods become JavaScript functions.</remarks>
[JSExport]
procedure Start;

implementation

uses
  {$IFNDEF WASM} Vcl.Dialogs, {$ENDIF}
  System.SysUtils, Calculator;

{$WARN SYMBOL_PLATFORM OFF} // "delayed" exists only on Windows

// The body runs only on the desktop
[JSImport('alert')]
procedure ShowText(const Text: string);
begin
  ShowMessage(Text);
end;

[JSImport('console.log')]
procedure Log(const Text: string); external 'js' delayed;

[JSImport('navigator.storage.persisted', Wasm.Method.Async)]
function IsStoragePersistent: Boolean; external 'js' delayed;

// Functions of window.app in index.html

[JSImport('app.onClick')]
procedure OnClick(const Id: string; Handler: TProc); external 'js' delayed;

[JSImport('app.read')]
function ReadText(const Id: string): string; external 'js' delayed;

[JSImport('app.write')]
procedure WriteText(const Id, Text: string); external 'js' delayed;

[JSImport('app.confirm', Wasm.Method.Async)]
function Confirm(const Question: string): Boolean; external 'js' delayed;

[JSImport('app.deleteRecord', Wasm.Method.Async)]
function DeleteOnServer(Id: Integer): Integer; external 'js' delayed;

[JSImport('app.download', Wasm.Method.Async)]
function Download(const Name: string): string; external 'js' delayed;

[JSImport('app.progress')]
procedure ShowProgress(Percent: Integer); external 'js' delayed;

procedure SayHello(const Name: string);
begin
  ShowText(Format('Hello %s, this is Delphi!', [Name]));
end;

procedure WriteToConsole(const Text: string; Times: Integer);
var
  I: Integer;
begin
  for I := 1 to Times do
    Log(Format('%d: %s', [I, Text]));
end;

function StorageReport: string;
begin
  if IsStoragePersistent then
    Result := 'The browser keeps the data of this page'
  else
    Result := 'The browser may delete the data of this page when space is short';
end;

function DeleteRecord(Id: Integer): string;
begin
  if not Confirm(Format('Delete record %d?', [Id])) then
    Exit('Nothing was deleted');
  try
    Result := Format('Deleted, %d records remain', [DeleteOnServer(Id)]);
  except
    on E: Exception do
      Result := 'Not deleted: ' + E.Message;
  end;
end;

function DownloadAll(const Names: TArray<string>): Integer;
var
  I: Integer;
begin
  Result := 0;
  try
    for I := 0 to High(Names) do
    begin
      ShowProgress(I * 100 div Length(Names));
      Result := Result + Length(Download(Names[I]));
    end;
  finally
    ShowProgress(100);
  end;
end;

procedure Start;
var
  Count: Integer;
begin
  Count := 0;

  OnClick('calculate',
    procedure
    begin
      Inc(Count); // the variable lives as long as the handler
      try
        WriteText('calculated', FloatToStr(Evaluate(ReadText('expression'))));
      except
        on E: EExpressionError do
          WriteText('calculated', E.Message);
      end;
      WriteText('count', Format('Calculated %d times', [Count]));
    end);

  OnClick('hello',
    procedure
    begin
      SayHello(ReadText('name'));
    end);

  // An event handler can wait too
  OnClick('delete',
    procedure
    begin
      WriteText('deleted', 'Waiting...');
      WriteText('deleted', DeleteRecord(StrToIntDef(ReadText('record'), 0)));
    end);

  OnClick('downloadAll',
    procedure
    begin
      WriteText('downloaded', Format('%d characters', [DownloadAll(['a.txt', 'b.txt', 'c.txt', 'd.txt'])]));
    end);
end;

end.
