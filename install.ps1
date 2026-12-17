# WasmBuilder eklentisini Delphi 13'e (32 ve 64 bit IDE) kaydeder. Kaldirmak icin: .\install.ps1 -Uninstall
param([switch]$Uninstall)
$ErrorActionPreference = 'Stop'
if (Get-Process bds -ErrorAction Ignore) { Write-Host 'ERROR: Close Delphi first.'; exit 1 }
$kok = 'HKCU:\Software\Embarcadero\BDS\37.0'
$paketler = @{
  'Known Packages'     = Join-Path $PSScriptRoot 'bin\WasmBuilderIDE.bpl'
  'Known Packages x64' = Join-Path $PSScriptRoot 'bin\Win64\WasmBuilderIDE.bpl'
}
foreach ($ad in $paketler.Keys) {
  $anahtar = "$kok\$ad"; $bpl = $paketler[$ad]
  if (-not (Test-Path $anahtar)) { Write-Host "Skipped (not found): $ad"; continue }
  if ($Uninstall) {
    Remove-ItemProperty $anahtar -Name $bpl -ErrorAction Ignore
    Write-Host "Removed: $ad"
  } else {
    if (-not (Test-Path $bpl)) { Write-Host "ERROR: $bpl not found, run build.cmd first."; exit 1 }
    New-ItemProperty $anahtar -Name $bpl -Value 'WasmBuilder - WASM Library project' -PropertyType String -Force | Out-Null
    Write-Host "Installed: $ad = $((Get-Item $anahtar).GetValue($bpl)) | total $((Get-Item $anahtar).ValueCount) packages"
  }
}
Write-Host 'DONE'
