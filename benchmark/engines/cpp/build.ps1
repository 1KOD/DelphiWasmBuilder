# calculator.cpp dosyasını WebAssembly'e derler ve prebuilt/cpp/calculator.wasm olarak yazar.
# Ayrı bir kurulum gerekmez: .NET'in wasm-tools paketiyle gelen clang++ kullanılır.
# Kendi Emscripten / LLVM kurulumunuz varsa $env:WASM_CLANG ile clang++ yolunu verebilirsiniz.

$ErrorActionPreference = 'Stop'

$clang = $env:WASM_CLANG
if (-not $clang) {
    $clang = Get-ChildItem "$env:ProgramFiles\dotnet\packs\Microsoft.NET.Runtime.Emscripten.*.Sdk.win-x64\*\tools\bin\clang++.exe" -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
}
if (-not $clang) { throw "clang++ was not found. Run 'dotnet workload install wasm-tools' or set the WASM_CLANG environment variable." }

# new/delete için Emscripten'in bellek yöneticisi
$malloc = $env:WASM_MALLOC
if (-not $malloc) {
    $malloc = Get-ChildItem "$env:ProgramFiles\dotnet\packs\Microsoft.NET.Runtime.Emscripten.*.Cache.win-x64\*\tools\emscripten\cache\sysroot\lib\wasm32-emscripten\libdlmalloc.a" -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
}
if (-not $malloc) { throw "libdlmalloc.a was not found. Run 'dotnet workload install wasm-tools' or set the WASM_MALLOC environment variable." }

$src = Join-Path $PSScriptRoot 'calculator.cpp'
$outDir = Join-Path $PSScriptRoot '..\..\prebuilt\cpp'
New-Item -ItemType Directory -Force $outDir | Out-Null
$out = Join-Path $outDir 'calculator.wasm'

& $clang --target=wasm32 -O3 -nostdlib -fno-exceptions -fno-rtti `
    "-Wl,--no-entry" "-Wl,--strip-all" "-Wl,--lto-O3" `
    -o $out $src $malloc
if ($LASTEXITCODE -ne 0) { throw "Build failed." }

"Created: $((Resolve-Path $out).Path) ($((Get-Item $out).Length) bytes)"
