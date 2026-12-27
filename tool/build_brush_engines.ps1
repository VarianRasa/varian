param(
    [switch]$SkipNative,
    [switch]$SkipWasm,
    [switch]$SkipTests
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

$crates = @(
    @{
        Dir = "native\varian_hokusai_bridge"
        Lib = "varian_hokusai_bridge"
        WasmOut = "web\engines\hokusai\hokusai_bridge.wasm"
        DllOut = "windows\engines\varian_hokusai_bridge.dll"
    },
    @{
        Dir = "native\varian_saier_wasm"
        Lib = "saier_wasm"
        WasmOut = "web\engines\saier\saier_wasm.wasm"
        DllOut = "windows\engines\saier_wasm.dll"
    },
    @{
        Dir = "native\varian_capycanvas_bridge"
        Lib = "varian_capycanvas_bridge"
        WasmOut = "web\engines\capycanvas\capycanvas_bridge.wasm"
        DllOut = "windows\engines\varian_capycanvas_bridge.dll"
    }
)

foreach ($crate in $crates) {
    $crateDir = Join-Path $root $crate.Dir
    if (-not (Test-Path $crateDir)) {
        Write-Host "Skipping missing crate: $($crate.Dir)" -ForegroundColor Yellow
        continue
    }
    Push-Location $crateDir
    try {
        if (-not $SkipTests) {
            Write-Host "[TEST] $($crate.Dir)" -ForegroundColor Cyan
            cargo test --release
            if ($LASTEXITCODE -ne 0) { throw "cargo test failed in $($crate.Dir)" }
        }
        if (-not $SkipWasm) {
            Write-Host "[WASM] $($crate.Dir)" -ForegroundColor Cyan
            cargo build --release --target wasm32-unknown-unknown
            if ($LASTEXITCODE -ne 0) { throw "wasm build failed in $($crate.Dir)" }
            $wasmDst = Join-Path $root $crate.WasmOut
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $wasmDst) | Out-Null
            Copy-Item "target\wasm32-unknown-unknown\release\$($crate.Lib).wasm" $wasmDst -Force
        }
        if (-not $SkipNative -and $IsWindows -or (-not $SkipNative -and $env:OS -eq 'Windows_NT')) {
            Write-Host "[DLL]  $($crate.Dir)" -ForegroundColor Cyan
            cargo build --release --target x86_64-pc-windows-msvc
            if ($LASTEXITCODE -ne 0) { throw "native DLL build failed in $($crate.Dir)" }
            $dllDst = Join-Path $root $crate.DllOut
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dllDst) | Out-Null
            Copy-Item "target\x86_64-pc-windows-msvc\release\$($crate.Lib).dll" $dllDst -Force
        }
    } finally {
        Pop-Location
    }
}

Write-Host "All native brush engines built successfully." -ForegroundColor Green
