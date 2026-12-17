@echo off
rem WasmBuild.exe ve IDE eklentisini (32 ve 64 bit) derler. Once Delphi'yi kapatin.
setlocal
cd /d "%~dp0"
set "DELPHI="
for /f "tokens=2,*" %%a in ('reg query "HKCU\Software\Embarcadero\BDS\37.0" /v RootDir 2^>nul ^| findstr RootDir') do set "DELPHI=%%b"
if not exist "%DELPHI%bin\rsvars.bat" (
  echo ERROR: Delphi 13 was not found.
  exit /b 1
)
call "%DELPHI%bin\rsvars.bat"
set NS=-NSSystem;Winapi;Vcl
mkdir src\dcu ide\dcu\win32 ide\dcu\win64 bin\Win64 2>nul

rem Derleyici Win32 olmali: ondalik sabitler 80 bit hesaplanir
pushd src
"%BDS%\bin\dcc32.exe" -B -Q -$O+ "-E..\bin" "-NUdcu" "-U%BDS%\lib\win32\release" "-NSSystem;Winapi;System.Win" WasmBuild.dpr || exit /b 1
popd

pushd ide
"%BDS%\bin\dcc32.exe" -B -Q "-LE..\bin" "-LNdcu\win32" "-NUdcu\win32" "-U%BDS%\lib\win32\release" "%NS%" WasmBuilderIDE.dpk || exit /b 1
"%BDS%\bin\dcc64.exe" -B -Q "-LE..\bin\Win64" "-LNdcu\win64" "-NUdcu\win64" "-U%BDS%\lib\win64\release" "%NS%" WasmBuilderIDE.dpk || exit /b 1
popd
echo Done.
