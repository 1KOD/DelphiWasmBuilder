unit WB.Options;

{ Proje ayarları. Projenin yanındaki Proje.wasm.ini dosyasında saklanır;
  hem derleyici (WasmBuild.exe) hem IDE eklentisi kullanır. }

interface

const
  /// <summary>WasmBuilder'ın sürümü. CHANGELOG.md ile aynı olmalıdır; kurulum programı da buradan okur</summary>
  WASMBUILDER_VERSION = '1.0.0';

type
  TWasmOptions = record
    MakeJs: Boolean;
    /// <summary>.wasm, .js dosyasına gömülür: sayfa sunucusuz, çift tıklanarak da çalışır</summary>
    EmbedWasm: Boolean;
    MakeTestPage: Boolean;
    OpenAfterBuild: Boolean;
    /// <summary>Tarayıcıda .pas ile hata ayıklama. Release derlemesinde uygulanmaz</summary>
    DebugInfo: Boolean;
    /// <summary>Yeni projelere önerilen ayarlar</summary>
    class function ForNewProject: TWasmOptions; static;
    /// <summary>Dosya yoksa: .js ve deneme sayfası açık</summary>
    class function Load(const ProjectFile: string): TWasmOptions; static;
    procedure Save(const ProjectFile: string);
  end;

implementation

uses
  System.SysUtils, System.IniFiles;

const
  SECTION = 'WASM';

function OptionsFile(const ProjectFile: string): string;
begin
  Result := ChangeFileExt(ProjectFile, '.wasm.ini');
end;

class function TWasmOptions.ForNewProject: TWasmOptions;
begin
  Result.MakeJs := True;
  Result.EmbedWasm := False;
  Result.MakeTestPage := True;
  Result.OpenAfterBuild := False;
  Result.DebugInfo := False;
end;

class function TWasmOptions.Load(const ProjectFile: string): TWasmOptions;
var
  Ini: TMemIniFile;
begin
  Ini := TMemIniFile.Create(OptionsFile(ProjectFile));
  try
    // Parantez içindekiler eski, Türkçe adlar
    Result.MakeJs := Ini.ReadBool(SECTION, 'MakeJs', Ini.ReadBool(SECTION, 'JsOlustur', True));
    Result.EmbedWasm := Ini.ReadBool(SECTION, 'EmbedWasm', Ini.ReadBool(SECTION, 'WasmGom', False));
    Result.MakeTestPage := Ini.ReadBool(SECTION, 'MakeTestPage', Ini.ReadBool(SECTION, 'DenemeSayfasi', True));
    Result.OpenAfterBuild := Ini.ReadBool(SECTION, 'OpenAfterBuild', Ini.ReadBool(SECTION, 'TarayicidaAc', False));
    Result.DebugInfo := Ini.ReadBool(SECTION, 'DebugInfo', False);
  finally
    Ini.Free;
  end;
end;

procedure TWasmOptions.Save(const ProjectFile: string);
var
  Ini: TMemIniFile;
  Old: string;
begin
  Ini := TMemIniFile.Create(OptionsFile(ProjectFile));
  try
    for Old in TArray<string>.Create('Kucultme', 'JsOlustur', 'WasmGom', 'DenemeSayfasi', 'TarayicidaAc') do
      Ini.DeleteKey(SECTION, Old); // eski sürümden
    Ini.WriteBool(SECTION, 'MakeJs', MakeJs);
    Ini.WriteBool(SECTION, 'EmbedWasm', EmbedWasm);
    Ini.WriteBool(SECTION, 'MakeTestPage', MakeTestPage);
    Ini.WriteBool(SECTION, 'OpenAfterBuild', OpenAfterBuild);
    Ini.WriteBool(SECTION, 'DebugInfo', DebugInfo);
    Ini.UpdateFile;
  finally
    Ini.Free;
  end;
end;

end.
