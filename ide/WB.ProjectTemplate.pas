unit WB.ProjectTemplate;

{ Yeni bir "WASM Library" projesinin .dpr ve .dproj dosyalarını yazar. }

interface

uses
  System.SysUtils;

type
  EProjectTemplate = class(Exception);

/// <summary>Projeyi oluşturur. Var olan dosyaların üzerine yazmaz.</summary>
/// <param name="ProjectFile">Oluşturulacak .dproj dosyasının tam yolu</param>
/// <param name="ToolDir">WasmBuild.exe dosyasının klasörü</param>
procedure CreateWasmProject(const ProjectFile, ToolDir: string);

implementation

uses
  System.Classes, System.IOUtils, System.NetEncoding;

const
  DPR_TEMPLATE =
'''
library %NAME%;

{ WASM Library: every build also creates a .wasm file next to the DLL.
  Result: output\%NAME%.wasm, %NAME%.wasm.js and %NAME%.test.html

  You can add your own units to the uses clause. Wrap the parts that do not exist
  in the browser (VCL, database, Windows API) in IFNDEF WASM ... ENDIF.

  [JSExport]               exposes the function to JavaScript: wasm.methods.Add(2, 3)
  [JSImport('alert')]      calls a function of the browser from Pascal }

uses
  WasmBuilder.JavaScript;

[JSExport]
function Add(A, B: Integer): Integer;
begin
  Result := A + B;
end;

begin
end.

''';

  DPROJ_TEMPLATE =
'''
<Project xmlns="http://schemas.microsoft.com/developer/msbuild/2003">
    <PropertyGroup>
        <ProjectGuid>%GUID%</ProjectGuid>
        <MainSource>%NAME%.dpr</MainSource>
        <ProjectVersion>20.5</ProjectVersion>
        <FrameworkType>None</FrameworkType>
        <Base>True</Base>
        <AppType>Library</AppType>
        <Config Condition="'$(Config)'==''">Debug</Config>
        <Platform Condition="'$(Platform)'==''">Win64</Platform>
        <TargetedPlatforms>3</TargetedPlatforms>
        <WASMBUILDER Condition="'$(WASMBUILDER)'==''">%TOOLDIR%</WASMBUILDER>
    </PropertyGroup>
    <PropertyGroup Condition="'$(Config)'=='Base' or '$(Base)'!=''">
        <Base>true</Base>
    </PropertyGroup>
    <PropertyGroup Condition="'$(Config)'=='Debug' or '$(Cfg_1)'!=''">
        <Cfg_1>true</Cfg_1>
        <CfgParent>Base</CfgParent>
        <Base>true</Base>
    </PropertyGroup>
    <PropertyGroup Condition="'$(Config)'=='Release' or '$(Cfg_2)'!=''">
        <Cfg_2>true</Cfg_2>
        <CfgParent>Base</CfgParent>
        <Base>true</Base>
    </PropertyGroup>
    <PropertyGroup Condition="'$(Base)'!=''">
        <GenDll>true</GenDll>
        <SanitizedProjectName>%NAME%</SanitizedProjectName>
        <DCC_Namespace>System;Winapi;$(DCC_Namespace)</DCC_Namespace>
        <DCC_UnitSearchPath>$(WASMBUILDER)\..\lib\delphi;$(DCC_UnitSearchPath)</DCC_UnitSearchPath>
        <DCC_ExeOutput>.\output</DCC_ExeOutput>
        <DCC_DcuOutput>.\output\dcu\$(Platform)\$(Config)</DCC_DcuOutput>
        <PostBuildEvent>"$(WASMBUILDER)\WasmBuild.exe" "%NAME%.dpr" -o output -config "$(Config)"</PostBuildEvent>
        <PostBuildEventIgnoreExitCode>false</PostBuildEventIgnoreExitCode>
    </PropertyGroup>
    <PropertyGroup Condition="'$(Cfg_1)'!=''">
        <DCC_Define>DEBUG;$(DCC_Define)</DCC_Define>
        <DCC_DebugDCUs>true</DCC_DebugDCUs>
        <DCC_Optimize>false</DCC_Optimize>
        <DCC_GenerateStackFrames>true</DCC_GenerateStackFrames>
    </PropertyGroup>
    <PropertyGroup Condition="'$(Cfg_2)'!=''">
        <DCC_Define>RELEASE;$(DCC_Define)</DCC_Define>
        <DCC_DebugInformation>0</DCC_DebugInformation>
        <DCC_LocalDebugSymbols>false</DCC_LocalDebugSymbols>
        <DCC_SymbolReferenceInfo>0</DCC_SymbolReferenceInfo>
    </PropertyGroup>
    <ItemGroup>
        <DelphiCompile Include="$(MainSource)">
            <MainSource>MainSource</MainSource>
        </DelphiCompile>
        <BuildConfiguration Include="Base"><Key>Base</Key></BuildConfiguration>
        <BuildConfiguration Include="Debug"><Key>Cfg_1</Key><CfgParent>Base</CfgParent></BuildConfiguration>
        <BuildConfiguration Include="Release"><Key>Cfg_2</Key><CfgParent>Base</CfgParent></BuildConfiguration>
    </ItemGroup>
    <ProjectExtensions>
        <Borland.Personality>Delphi.Personality.12</Borland.Personality>
        <Borland.ProjectType>Library</Borland.ProjectType>
        <BorlandProject>
            <Delphi.Personality><Source><Source Name="MainSource">%NAME%.dpr</Source></Source></Delphi.Personality>
            <Platforms><Platform value="Win32">True</Platform><Platform value="Win64">True</Platform></Platforms>
        </BorlandProject>
        <ProjectFileVersion>12</ProjectFileVersion>
    </ProjectExtensions>
    <Import Project="$(BDS)\Bin\CodeGear.Delphi.Targets" Condition="Exists('$(BDS)\Bin\CodeGear.Delphi.Targets')"/>
</Project>

''';

procedure CreateWasmProject(const ProjectFile, ToolDir: string);
var
  Name, SourceFile: string;

  procedure Save(const FileName, Template: string);
  var
    Text: string;
  begin
    Text := Template
      .Replace('%NAME%', Name)
      .Replace('%GUID%', TGUID.NewGuid.ToString)
      .Replace('%TOOLDIR%', TNetEncoding.HTML.Encode(ExcludeTrailingPathDelimiter(ToolDir)));
    TFile.WriteAllText(FileName, Text, TEncoding.UTF8);
  end;

begin
  Name := TPath.GetFileNameWithoutExtension(ProjectFile);
  if not IsValidIdent(Name) then
    raise EProjectTemplate.CreateFmt(
      '"%s" is not a valid project name. It must start with a letter and contain only letters, digits and _.',
      [Name]);
  if SameText(Name, 'Add') then
    raise EProjectTemplate.Create('The project cannot have the same name as the sample function "Add".');
  SourceFile := TPath.ChangeExtension(ProjectFile, '.dpr');
  if TFile.Exists(ProjectFile) or TFile.Exists(SourceFile) then
    raise EProjectTemplate.CreateFmt('This folder already contains a project named "%s".', [Name]);

  TDirectory.CreateDirectory(TPath.GetDirectoryName(ProjectFile));
  Save(SourceFile, DPR_TEMPLATE);
  Save(ProjectFile, DPROJ_TEMPLATE);
end;

end.
