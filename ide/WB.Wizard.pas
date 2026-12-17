unit WB.Wizard;

{ File > New > Other > Delphi altına "WASM Library", Project menüsüne
  "WASM Settings" seçeneğini ekler. }

interface

procedure Register;

implementation

uses
  Winapi.Windows, System.SysUtils, System.Classes, System.IOUtils, System.UITypes,
  Vcl.Dialogs, Vcl.Menus, ToolsAPI, PlatformAPI, WB.ProjectTemplate, WB.Options,
  WB.OptionsForm, WB.BuildCommand, CommonOptionStrs;

type
  TWasmLibraryWizard = class(TNotifierObject, IOTAWizard, IOTARepositoryWizard,
    IOTARepositoryWizard60, IOTARepositoryWizard80, IOTARepositoryWizard160,
    IOTARepositoryWizard190, IOTAProjectWizard)
  public
    // IOTAWizard
    function GetIDString: string;
    function GetName: string;
    function GetState: TWizardState;
    procedure Execute;
    // IOTARepositoryWizard
    function GetAuthor: string;
    function GetComment: string;
    function GetPage: string;
    function GetGlyph: THandle;
    function GetDesigner: string;
    function GetGalleryCategory: IOTAGalleryCategory;
    function GetPersonality: string;
    function GetFrameworkTypes: TArray<string>;
    function GetPlatforms: TArray<string>;
    function GetSupportedPlatforms: TArray<string>;
  end;

  TSettingsMenu = class(TComponent)
  private
    procedure Click(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;
  end;

var
  SettingsMenu: TSettingsMenu;

/// WasmBuild.exe, paketin klasöründe veya bir üstündedir (bin\ ve bin\Win64\)
function ToolDir: string;
begin
  Result := ExtractFileDir(GetModuleName(HInstance));
  if not FileExists(TPath.Combine(Result, 'WasmBuild.exe')) then
    Result := ExtractFileDir(Result);
end;

function TWasmLibraryWizard.GetIDString: string;
begin
  Result := 'WasmBuilder.WasmLibraryWizard';
end;

function TWasmLibraryWizard.GetName: string;
begin
  Result := 'WASM Library';
end;

function TWasmLibraryWizard.GetState: TWizardState;
begin
  Result := [wsEnabled];
end;

function TWasmLibraryWizard.GetAuthor: string;
begin
  Result := 'WasmBuilder';
end;

function TWasmLibraryWizard.GetComment: string;
begin
  Result := 'Creates a WebAssembly (.wasm) library that runs in the browser.';
end;

function TWasmLibraryWizard.GetPage: string;
begin
  Result := 'Delphi';
end;

function TWasmLibraryWizard.GetGlyph: THandle;
begin
  Result := 0; // IDE varsayılan simgeyi kullanır
end;

function TWasmLibraryWizard.GetDesigner: string;
begin
  Result := dAny;
end;

function TWasmLibraryWizard.GetGalleryCategory: IOTAGalleryCategory;
begin
  Result := (BorlandIDEServices as IOTAGalleryCategoryManager)
    .FindCategory(sCategoryDelphiNew);
end;

function TWasmLibraryWizard.GetPersonality: string;
begin
  Result := sDelphiPersonality;
end;

function TWasmLibraryWizard.GetFrameworkTypes: TArray<string>;
begin
  Result := [];
end;

function TWasmLibraryWizard.GetPlatforms: TArray<string>;
begin
  Result := [cWin32Platform, cWin64Platform];
end;

function TWasmLibraryWizard.GetSupportedPlatforms: TArray<string>;
begin
  Result := GetPlatforms;
end;

procedure TWasmLibraryWizard.Execute;
var
  Dialog: TSaveDialog;
  Options: TWasmOptions;
  Build: Boolean;
begin
  Dialog := TSaveDialog.Create(nil);
  try
    Dialog.Title := 'New WASM Library Project';
    Dialog.Filter := 'Delphi project (*.dproj)|*.dproj';
    Dialog.DefaultExt := 'dproj';
    Dialog.FileName := 'WasmLibrary1';
    Dialog.Options := Dialog.Options + [ofPathMustExist, ofNoReadOnlyReturn];
    if not Dialog.Execute then
      Exit;
    Options := TWasmOptions.ForNewProject;
    Build := True;
    if not EditWasmOptions(TPath.GetFileNameWithoutExtension(Dialog.FileName), Options, Build, False) then
      Exit;
    try
      CreateWasmProject(Dialog.FileName, ToolDir);
      Options.Save(Dialog.FileName);
    except
      on E: Exception do
      begin
        MessageDlg(E.Message, mtError, [mbOK], 0);
        Exit;
      end;
    end;
    (BorlandIDEServices as IOTAActionServices).OpenProject(Dialog.FileName, True);
  finally
    Dialog.Free;
  end;
end;

{ Proje ayarları }

/// Projenin bütün yapılandırmaları: Base, Debug, Release ve platforma özel olanlar
function AllConfigurations(const Project: IOTAProject): TArray<IOTABuildConfiguration>;
var
  List: IOTAProjectOptionsConfigurations;
  Config: IOTABuildConfiguration;
  I: Integer;
  P: string;
begin
  Result := [];
  if not Supports(Project.ProjectOptions, IOTAProjectOptionsConfigurations, List) then
    Exit;
  for I := 0 to List.ConfigurationCount - 1 do
  begin
    Config := List.Configurations[I];
    Result := Result + [Config];
    for P in Config.Platforms do
      if Config.PlatformConfiguration[P] <> nil then
        Result := Result + [Config.PlatformConfiguration[P]];
  end;
end;

/// Yapılandırmanın kendisinde yazılı (üstten gelmeyen) komut
function OwnEvent(const Config: IOTABuildConfiguration): string;
begin
  if Config.PropertyExists(sPostBuildEvent) then
    Result := Config.GetValue(sPostBuildEvent, False)
  else
    Result := '';
end;

function BuildsWasm(const Project: IOTAProject): Boolean;
var
  Config: IOTABuildConfiguration;
begin
  for Config in AllConfigurations(Project) do
    if HasWasmCommand(OwnEvent(Config)) then
      Exit(True);
  Result := False;
end;

procedure SetBuildsWasm(const Project: IOTAProject; Value: Boolean);
var
  List: IOTAProjectOptionsConfigurations;
  Config, Base: IOTABuildConfiguration;
  Event, Dpr: string;
begin
  if not Supports(Project.ProjectOptions, IOTAProjectOptionsConfigurations, List) then
    raise Exception.Create('The build configurations of the project could not be read.');
  Base := List.BaseConfiguration;
  Dpr := ChangeFileExt(ExtractFileName(Project.FileName), '.dpr');
  if Value then
    Base.SetValue(sPostBuildEvent, AddWasmCommand(OwnEvent(Base), Dpr));
  for Config in AllConfigurations(Project) do
  begin
    Event := OwnEvent(Config);
    // Kendi komutu olan yapılandırma Base'dekini görmez: ona da eklenir
    // ($(PostBuildEvent) yazıyorsa Base'dekini zaten çalıştırır)
    if (Event <> '') and (Config <> Base) and Value and not Event.Contains('$(PostBuildEvent)') then
      Config.SetValue(sPostBuildEvent, AddWasmCommand(Event, Dpr))
    else if not Value and HasWasmCommand(Event) then
    begin
      Event := RemoveWasmCommand(Event);
      if (Event.Trim = '') or (Event.Trim = '$(PostBuildEvent)') then
        Config.Remove(sPostBuildEvent)
      else
        Config.SetValue(sPostBuildEvent, Event);
    end;
  end;
  Project.MarkModified;
end;

{ TSettingsMenu }

constructor TSettingsMenu.Create(AOwner: TComponent);
var
  Item: TMenuItem;
begin
  inherited;
  Item := TMenuItem.Create(Self); // menüyle birlikte kalkar
  Item.Name := 'WasmBuilderSettingsItem';
  Item.Caption := 'WASM Settings...';
  Item.OnClick := Click;
  (BorlandIDEServices as INTAServices).AddActionMenu('ProjectOptionsItem', nil, Item, True);
end;

procedure TSettingsMenu.Click(Sender: TObject);
var
  Project: IOTAProject;
  Options: TWasmOptions;
  Build, Before: Boolean;
begin
  Project := GetActiveProject;
  if (Project = nil) or not TFile.Exists(Project.FileName) or
     not TFile.Exists(ChangeFileExt(Project.FileName, '.dpr')) then
  begin
    MessageDlg('First open a Delphi program or library (.dpr) that has been saved to disk.', mtInformation, [mbOK], 0);
    Exit;
  end;
  Before := BuildsWasm(Project);
  Build := Before;
  Options := TWasmOptions.Load(Project.FileName);
  if EditWasmOptions(TPath.GetFileNameWithoutExtension(Project.FileName), Options, Build, True) then
    try
      // Eski komutta -config yoktur: Release'te de kaynak yazılırdı
      if (Build <> Before) or Build and Options.DebugInfo then
        SetBuildsWasm(Project, Build);
      if Build then
        Options.Save(Project.FileName);
    except
      on E: Exception do
        MessageDlg('The settings could not be saved: ' + E.Message, mtError, [mbOK], 0);
    end;
end;

procedure Register;
begin
  // Üretilen projeler aracı bu değişkenle bulur
  SetEnvironmentVariable('WASMBUILDER', PChar(ToolDir));
  RegisterPackageWizard(TWasmLibraryWizard.Create);
  SettingsMenu := TSettingsMenu.Create(nil);
end;

initialization

finalization
  SettingsMenu.Free;

end.
