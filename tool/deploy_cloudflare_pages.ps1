param(
    [string]$CanvasProject = "varian-app",
    [string]$LandingProject = "plus-varian",
    [string]$Branch = "main",
    [switch]$SkipChecks,
    [switch]$SkipBuild,
    [switch]$SkipDeploy,
    [switch]$OnlyCanvas,
    [switch]$OnlyLanding
)

$ErrorActionPreference = 'Stop'
$repositoryRoot = Split-Path -Parent $PSScriptRoot
$hostingPublicPath = Join-Path $repositoryRoot "build\web"
$maxAssetBytes = 25 * 1024 * 1024

Push-Location $repositoryRoot

try {
    if ($OnlyCanvas -and $OnlyLanding) {
        throw "Jangan aktifkan -OnlyCanvas dan -OnlyLanding secara bersamaan."
    }

    if (-not $SkipChecks) {
        Write-Host "[1/4] Checking Dart formatting..." -ForegroundColor Cyan
        dart format --output=none --set-exit-if-changed lib test tool
        if ($LASTEXITCODE -ne 0) {
            throw "dart format check gagal dengan exit code $LASTEXITCODE."
        }
    }

    if (-not $SkipBuild) {
        Write-Host "[2/4] Building Flutter web release -> $hostingPublicPath" -ForegroundColor Cyan
        flutter build web --release -o $hostingPublicPath
        if ($LASTEXITCODE -ne 0) {
            throw "flutter build web gagal dengan exit code $LASTEXITCODE."
        }
    }

    # Deploy-completeness guard (matches deploy_firebase_hosting.ps1 plus
    # Cloudflare Pages _headers and _redirects).
    $requiredBuildFiles = @(
        "index.html",
        "_headers",
        "_redirects",
        "app_shell.js",
        "viewport_zoom.js",
        "flutter_bootstrap.js",
        "flutter.js",
        "main.dart.js",
        "version.json",
        "flutter_service_worker.js",
        "manifest.json",
        "assets/AssetManifest.bin.json",
        "assets/assets/image/Logo.png",
        "assets/assets/mermaid/mermaid.min.js",
        "icons/Icon-192.png",
        "feature-videos/landing-canvas-basics.mp4"
    )
    $missingBuildFiles = @()
    foreach ($requiredFile in $requiredBuildFiles) {
        $candidate = Join-Path $hostingPublicPath $requiredFile
        if (-not (Test-Path $candidate) -or (Get-Item $candidate).Length -eq 0) {
            $missingBuildFiles += $requiredFile
        }
    }
    $allFiles = Get-ChildItem -Recurse -File $hostingPublicPath
    $buildFileCount = $allFiles.Count
    if ($missingBuildFiles.Count -gt 0 -or $buildFileCount -lt 100) {
        throw "Hasil build tidak lengkap ($buildFileCount file). Hilang/kosong: $($missingBuildFiles -join ', '). Deploy DIBATALKAN."
    }
    if ($buildFileCount -gt 20000) {
        throw "Jumlah file ($buildFileCount) melebihi batas Cloudflare Pages Free (20.000 file)."
    }

    # Cloudflare Pages strictly enforces a 25 MiB per-file limit.
    $oversizedFiles = $allFiles | Where-Object { $_.Length -gt $maxAssetBytes }
    if ($oversizedFiles) {
        $names = ($oversizedFiles | ForEach-Object {
            "$($_.FullName) ($([math]::Round($_.Length / 1MB, 2)) MB)"
        }) -join ', '
        throw "File melebihi batas 25 MiB Cloudflare Pages: $names"
    }

    $largest = $allFiles | Sort-Object Length -Descending | Select-Object -First 1
    $largestMb = [math]::Round($largest.Length / 1MB, 2)
    Write-Host "    Build lengkap: $buildFileCount file, aset terbesar $largestMb MB ($($largest.Name))." -ForegroundColor Green

    if (-not $SkipDeploy) {
        $wrangler = Get-Command wrangler -ErrorAction SilentlyContinue
        if (-not $wrangler) {
            throw "wrangler CLI tidak ditemukan. Jalankan: npm install -g wrangler; wrangler login"
        }

        $targets = @()
        if (-not $OnlyLanding) { $targets += $CanvasProject }
        if (-not $OnlyCanvas) { $targets += $LandingProject }

        Write-Host "[3/4] Deploying to Cloudflare Pages: $($targets -join ', ') (branch: $Branch)" -ForegroundColor Cyan
        foreach ($project in $targets) {
            Write-Host "    -> Deploying $project..." -ForegroundColor Cyan
            wrangler pages deploy $hostingPublicPath --project-name $project --branch $Branch --commit-dirty=true
            if ($LASTEXITCODE -ne 0) {
                throw "wrangler pages deploy gagal untuk '$project' (exit code $LASTEXITCODE)."
            }
        }
        Write-Host "[4/4] Deploy Cloudflare Pages selesai." -ForegroundColor Green
    }
}
finally {
    Pop-Location
}
