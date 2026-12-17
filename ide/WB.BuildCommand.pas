unit WB.BuildCommand;

{ Projenin derleme sonrası (Post-build) komutundaki WasmBuild çağrısı.
  Kullanıcının oradaki başka komutlarına dokunulmaz. }

interface

function HasWasmCommand(const Event: string): Boolean;
/// <summary>Komut zaten varsa yalnızca eksik -config parametresini ekler</summary>
function AddWasmCommand(const Event, DprName: string): string;
function RemoveWasmCommand(const Event: string): string;

implementation

uses
  System.SysUtils, System.RegularExpressions;

const
  // "...\WasmBuild.exe" ve tırnaklı veya yalın parametreleri
  COMMAND = '("[^"]*WasmBuild\.exe"|[^\s"&]*WasmBuild\.exe)([ \t]+("[^"]*"|[^\s&"]+))*[ \t]*';
  SEPARATOR = '[ \t]*(&&?|\r?\n)[ \t]*';

function HasWasmCommand(const Event: string): Boolean;
begin
  Result := TRegEx.IsMatch(Event, COMMAND, [roIgnoreCase]);
end;

function AddWasmCommand(const Event, DprName: string): string;
begin
  if HasWasmCommand(Event) then
  begin
    if Event.Contains('-config ') then
      Exit(Event);
    Exit(TRegEx.Replace(Event, '(WasmBuild\.exe"?)', '$1 -config "$$(Config)"', [roIgnoreCase]));
  end;
  Result := Event.TrimRight;
  if Result <> '' then
    Result := Result + '&&';
  // WASMBUILDER değişkenini eklenti tanımlar (bkz. Register)
  Result := Result + '"$(WASMBUILDER)\WasmBuild.exe" "' + DprName + '" -o output -config "$(Config)"';
end;

function RemoveWasmCommand(const Event: string): string;
begin
  if not HasWasmCommand(Event) then
    Exit(Event);
  // Önce ayracıyla birlikte; komut baştaysa arkasındaki ayraçla
  Result := TRegEx.Replace(Event, SEPARATOR + COMMAND, '', [roIgnoreCase]);
  Result := TRegEx.Replace(Result, COMMAND + '(' + SEPARATOR + ')?', '', [roIgnoreCase]);
end;

end.
