# docs\index.html dosyasını oluşturur: sayfayı, testleri ve motorların derlenmiş dosyalarını tek dosyada toplar.
# Sunucu gerekmez, çift tıklanarak açılır. GitHub Pages docs klasörünü yayınlar.
# Yeni test eklemek için: page\tests\_new-test.js
#
#   .\build.ps1             prebuilt klasöründeki hazır dosyalarla sayfayı yeniler
#   .\build.ps1 -Delphi     önce Delphi motorunu derler (Delphi IDE'de derlemek de aynı işi yapar)
#   .\build.ps1 -Cpp        önce C++ motorunu derler (.NET wasm-tools gerekir)
#   .\build.ps1 -CSharp     önce C# motorunu derler (.NET SDK ve wasm-tools gerekir)
#   .\build.ps1 -Demo       son sekmedeki tanıtımı (docs\demo.html) examples\Demo'dan yeniden derler
param([switch]$Delphi, [switch]$Cpp, [switch]$CSharp, [switch]$Demo)
$ErrorActionPreference = 'Stop'
$kok = $PSScriptRoot
$motor = Join-Path $kok 'prebuilt'

if ($Delphi) {
    Push-Location "$kok\engines\delphi"
    try { & "$kok\..\bin\WasmBuild.exe" 'calculator.dpr' -o output } finally { Pop-Location }
    if ($LASTEXITCODE -ne 0) { throw 'The Delphi engine could not be built.' }
    Copy-Item "$kok\engines\delphi\output\calculator.wasm.js" "$motor\delphi" -Force
}
if ($Cpp) { & "$kok\engines\cpp\build.ps1" }
if ($Demo) {
    # Release: hata ayıklama bilgisi, yani Pascal kaynağı sayfaya girmez
    Push-Location "$kok\..\examples\Demo"
    try { & "$kok\..\bin\WasmBuild.exe" 'DelphiWasmDemo.dpr' -o output\web -config Release } finally { Pop-Location }
    if ($LASTEXITCODE -ne 0) { throw 'The demo could not be built.' }
    New-Item -ItemType Directory -Force "$kok\..\docs" | Out-Null
    Copy-Item "$kok\..\examples\Demo\output\web\DelphiWasmDemo.test.html" "$kok\..\docs\demo.html" -Force
}
if ($CSharp) {
    $yayin = "$kok\engines\csharp\bin\publish"
    if (Test-Path $yayin) { Remove-Item $yayin -Recurse -Force }
    dotnet publish "$kok\engines\csharp\Wasm.Calculator.csproj" -c Release -o $yayin --nologo
    if ($LASTEXITCODE -ne 0) { throw 'The C# engine could not be built.' }
    New-Item -ItemType Directory -Force "$motor\csharp" | Out-Null
    Get-ChildItem "$motor\csharp" -File | Remove-Item -Force
    Get-ChildItem "$yayin\wwwroot\_framework\*" -File -Include *.js, *.wasm | Copy-Item -Destination "$motor\csharp"
}

if (-not (Test-Path "$motor\csharp\dotnet.js")) { throw 'The C# engine is not built yet. Run: .\build.ps1 -CSharp' }

if (-not (Test-Path "$kok\..\docs\demo.html")) { throw 'The demo page is not built yet. Run: .\build.ps1 -Demo' }

$oku = { param($yol) [IO.File]::ReadAllText($yol, [Text.Encoding]::UTF8) }
$html = & $oku "$kok\page\template.html"
$koy = {
    param($ad, $yol)
    $isaret = "/*{{$ad}}*/"
    if (-not $html.Contains($isaret)) { throw "template.html has no placeholder: $isaret" }
    # gömülen metindeki </script> etiketi betiği erken kapatmasın
    $script:html = $html.Replace($isaret, (& $oku $yol).Replace('</script', '<\/script'))
}
& $koy 'css/style.css' "$kok\page\css\style.css"
& $koy 'delphi/calculator.wasm.js' "$motor\delphi\calculator.wasm.js"
foreach ($js in 'core.js', 'js-engine.js', 'engines.js') { & $koy "js/$js" "$kok\page\js\$js" }

# Testler dosya adı sırasıyla eklenir; "_" ile başlayanlar atlanır
$testler = Get-ChildItem "$kok\page\tests\*.js" | Where-Object Name -notlike '_*' | Sort-Object Name | ForEach-Object {
    '<script>' + (& $oku $_.FullName).Replace('</script', '<\/script') + '</script>'
}
$html = $html.Replace('<!--{{testler}}-->', ($testler -join "`n"))

# .wasm ve .NET dosyaları base64 olarak gömülür
$veri = New-Object Text.StringBuilder
$dosyalar = @(Get-Item "$motor\cpp\calculator.wasm") + @(Get-ChildItem "$motor\csharp" -File)
foreach ($f in $dosyalar) {
    $ad = $f.Directory.Name + '/' + $f.Name
    [void]$veri.AppendLine("<script type=`"text/plain`" data-dosya=`"$ad`">" + [Convert]::ToBase64String([IO.File]::ReadAllBytes($f.FullName)) + '</script>')
}
$html = $html.Replace('<!--{{gomulu dosyalar}}-->', $veri.ToString())

$cikti = "$kok\..\docs\index.html"
New-Item -ItemType Directory -Force "$kok\..\docs" | Out-Null
[IO.File]::WriteAllText($cikti, $html, (New-Object Text.UTF8Encoding $false))
'docs\index.html ready: {0:n1} MB' -f ((Get-Item $cikti).Length / 1MB)
