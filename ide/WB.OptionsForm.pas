unit WB.OptionsForm;

{ "WASM Settings" penceresi. Dili sağ üstteki kutudan seçilir (EN, TR);
  seçim IDE'nin kayıt defteri anahtarında saklanır, seçilmemişse İngilizcedir. }

interface

uses
  WB.Options;

/// <summary>Ayarları gösterir. Tamam'a basılırsa Options ve Build güncellenir.</summary>
/// <param name="Build">Proje derlenince WASM da üretilsin mi</param>
/// <param name="CanChange">False: Build değiştirilemez (yeni WASM projesi)</param>
function EditWasmOptions(const ProjectName: string; var Options: TWasmOptions; var Build: Boolean;
  CanChange: Boolean): Boolean;

implementation

uses
  System.SysUtils, System.Classes, System.UITypes, System.Win.Registry, Vcl.Forms, Vcl.StdCtrls,
  Vcl.Controls, ToolsAPI;

{$SCOPEDENUMS ON}
type
  TLanguage = (English, Turkish);
  TText = (Title, Build, MakeJs, EmbedWasm, MakeTestPage, OpenAfterBuild, DebugInfo, Hint, Ok, Cancel);

const
  LANGUAGE_CODES: array[TLanguage] of string = ('EN', 'TR');

  TEXTS: array[TLanguage, TText] of string = (
    ('WASM Settings',
     'Also build for &WASM',
     'Create the .wasm.&js file',
     '&Embed the .wasm in the .js file (works without a web server)',
     'Create the &test page (.test.html)',
     '&Open in the browser after building',
     '&Debug the .pas source in the browser (not in Release builds)',
     'Put [JSExport] before the functions to expose to JavaScript. Changes take effect ' +
       'with the next Build (Shift+F9).',
     'OK',
     'Cancel'),
    ('WASM Ayarları',
     '&WASM için de derle',
     '.wasm.&js dosyasını oluştur',
     '.wasm dosyasını .js içine &göm (web sunucusu olmadan çalışır)',
     '&Deneme sayfasını oluştur (.test.html)',
     'Derledikten sonra &tarayıcıda aç',
     '.&pas kaynağında tarayıcıda hata ayıkla (Release hariç)',
     'JavaScript''e açılacak fonksiyonların önüne [JSExport] yazın. Değişiklikler ' +
       'bir sonraki Build (Shift+F9) ile geçerli olur.',
     'Tamam',
     'İptal'));

type
  TWasmOptionsForm = class(TForm)
  private
    FBuild: TCheckBox;
    FMakeJs: TCheckBox;
    FEmbedWasm: TCheckBox;
    FMakeTestPage: TCheckBox;
    FOpenAfterBuild: TCheckBox;
    FDebugInfo: TCheckBox;
    FHint: TLabel;
    FOk: TButton;
    FCancel: TButton;
    FLanguage: TComboBox;
    FVersion: TLabel;
    FProjectName: string;
    function AddCheckBox(ATop, AIndent: Integer): TCheckBox;
    function AddButton(ALeft: Integer; AResult: TModalResult): TButton;
    procedure ShowTexts;
    procedure LanguageChange(Sender: TObject);
    procedure UpdateEnabled(Sender: TObject);
  public
    constructor CreateFor(const ProjectName: string; const Options: TWasmOptions;
      Build, CanChange: Boolean);
    function GetOptions: TWasmOptions;
  end;

/// Pencere dilinin saklandığı anahtar; IDE dışında boştur
function LanguageKey: string;
var
  Services: IOTAServices;
begin
  if Supports(BorlandIDEServices, IOTAServices, Services) then
    Result := Services.GetBaseRegistryKey + '\WasmBuilder'
  else
    Result := '';
end;

function LoadLanguage: TLanguage;
var
  Reg: TRegistry;
  Key: string;
begin
  Result := TLanguage.English;
  Key := LanguageKey;
  if Key = '' then
    Exit;
  Reg := TRegistry.Create;
  try
    if Reg.OpenKeyReadOnly(Key) and Reg.ValueExists('Language') and
       SameText(Reg.ReadString('Language'), LANGUAGE_CODES[TLanguage.Turkish]) then
      Result := TLanguage.Turkish;
  finally
    Reg.Free;
  end;
end;

procedure SaveLanguage(Value: TLanguage);
var
  Reg: TRegistry;
  Key: string;
begin
  Key := LanguageKey;
  if Key = '' then
    Exit;
  Reg := TRegistry.Create;
  try
    if Reg.OpenKey(Key, True) then
      Reg.WriteString('Language', LANGUAGE_CODES[Value]);
  finally
    Reg.Free;
  end;
end;

constructor TWasmOptionsForm.CreateFor(const ProjectName: string; const Options: TWasmOptions;
  Build, CanChange: Boolean);
var
  Code: string;
begin
  inherited CreateNew(nil);
  FProjectName := ProjectName;
  BorderStyle := bsDialog;
  Position := poScreenCenter;
  Font.Name := 'Segoe UI';
  Font.Size := 9;
  ClientWidth := 430;
  ClientHeight := 278;

  FBuild := AddCheckBox(16, 0);
  FBuild.Width := 330; // sağında dil kutusu var
  FBuild.Checked := Build;
  FBuild.Enabled := CanChange;
  FBuild.OnClick := UpdateEnabled;
  FMakeJs := AddCheckBox(44, 20);
  FMakeJs.Checked := Options.MakeJs;
  FMakeJs.OnClick := UpdateEnabled;
  FEmbedWasm := AddCheckBox(70, 40);
  FEmbedWasm.Checked := Options.EmbedWasm;
  FMakeTestPage := AddCheckBox(96, 20);
  FMakeTestPage.Checked := Options.MakeTestPage;
  FMakeTestPage.OnClick := UpdateEnabled;
  FOpenAfterBuild := AddCheckBox(122, 40);
  FOpenAfterBuild.Checked := Options.OpenAfterBuild;
  FDebugInfo := AddCheckBox(148, 20);
  FDebugInfo.Checked := Options.DebugInfo;
  UpdateEnabled(nil);

  FHint := TLabel.Create(Self);
  FHint.Parent := Self;
  FHint.AutoSize := False;
  FHint.WordWrap := True;
  FHint.SetBounds(16, 182, 398, 48);

  FVersion := TLabel.Create(Self);
  FVersion.Parent := Self;
  FVersion.SetBounds(16, 244, 200, 15);
  FVersion.Caption := 'WasmBuilder ' + WASMBUILDER_VERSION;

  FOk := AddButton(248, mrOk);
  FOk.Default := True;
  FCancel := AddButton(334, mrCancel);
  FCancel.Cancel := True;

  FLanguage := TComboBox.Create(Self);
  FLanguage.Parent := Self;
  FLanguage.Style := csDropDownList;
  FLanguage.SetBounds(364, 12, 50, 23);
  for Code in LANGUAGE_CODES do
    FLanguage.Items.Add(Code);
  FLanguage.ItemIndex := Ord(LoadLanguage);
  FLanguage.OnChange := LanguageChange;
  ShowTexts;
end;

procedure TWasmOptionsForm.ShowTexts;
var
  Language: TLanguage;
begin
  Language := TLanguage(FLanguage.ItemIndex);
  Caption := TEXTS[Language, TText.Title] + ' - ' + FProjectName;
  FBuild.Caption := TEXTS[Language, TText.Build];
  FMakeJs.Caption := TEXTS[Language, TText.MakeJs];
  FEmbedWasm.Caption := TEXTS[Language, TText.EmbedWasm];
  FMakeTestPage.Caption := TEXTS[Language, TText.MakeTestPage];
  FOpenAfterBuild.Caption := TEXTS[Language, TText.OpenAfterBuild];
  FDebugInfo.Caption := TEXTS[Language, TText.DebugInfo];
  FHint.Caption := TEXTS[Language, TText.Hint];
  FOk.Caption := TEXTS[Language, TText.Ok];
  FCancel.Caption := TEXTS[Language, TText.Cancel];
end;

/// Dil hemen değişir ve saklanır; Cancel yalnızca proje ayarlarını geri alır
procedure TWasmOptionsForm.LanguageChange(Sender: TObject);
begin
  ShowTexts;
  SaveLanguage(TLanguage(FLanguage.ItemIndex));
end;

function TWasmOptionsForm.AddButton(ALeft: Integer; AResult: TModalResult): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := Self;
  Result.SetBounds(ALeft, 238, 80, 26);
  Result.ModalResult := AResult;
end;

function TWasmOptionsForm.AddCheckBox(ATop, AIndent: Integer): TCheckBox;
begin
  Result := TCheckBox.Create(Self);
  Result.Parent := Self;
  Result.SetBounds(16 + AIndent, ATop, 398 - AIndent, 19);
end;

procedure TWasmOptionsForm.UpdateEnabled(Sender: TObject);
begin
  FMakeJs.Enabled := FBuild.Checked;
  FMakeTestPage.Enabled := FBuild.Checked;
  FEmbedWasm.Enabled := FBuild.Checked and FMakeJs.Checked;
  FOpenAfterBuild.Enabled := FBuild.Checked and FMakeTestPage.Checked;
  FDebugInfo.Enabled := FBuild.Checked;
end;

function TWasmOptionsForm.GetOptions: TWasmOptions;
begin
  Result.MakeJs := FMakeJs.Checked;
  Result.EmbedWasm := FEmbedWasm.Checked and FMakeJs.Checked;
  Result.MakeTestPage := FMakeTestPage.Checked;
  Result.OpenAfterBuild := FOpenAfterBuild.Checked and FMakeTestPage.Checked;
  Result.DebugInfo := FDebugInfo.Checked;
end;

function EditWasmOptions(const ProjectName: string; var Options: TWasmOptions; var Build: Boolean;
  CanChange: Boolean): Boolean;
var
  Form: TWasmOptionsForm;
  Theming: IOTAIDEThemingServices;
begin
  Form := TWasmOptionsForm.CreateFor(ProjectName, Options, Build, CanChange);
  try
    if Supports(BorlandIDEServices, IOTAIDEThemingServices, Theming) and
       Theming.IDEThemingEnabled then
    begin
      Theming.RegisterFormClass(TWasmOptionsForm);
      Theming.ApplyTheme(Form);
    end;
    Form.ScaleForPPI(Screen.PixelsPerInch);
    Result := Form.ShowModal = mrOk;
    if Result then
    begin
      Options := Form.GetOptions;
      Build := Form.FBuild.Checked;
    end;
  finally
    Form.Free;
  end;
end;

end.
