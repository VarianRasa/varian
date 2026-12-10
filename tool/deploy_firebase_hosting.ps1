param(
    [string]$CommitMessage = "",
    [string[]]$CommitPaths = @("lib", "test", "tool"),
    [switch]$SkipChecks,
    [switch]$SkipDeploy
)

$ErrorActionPreference = 'Stop'
$repositoryRoot = Split-Path -Parent $PSScriptRoot
Push-Location $repositoryRoot

try {
    $firebaseConfigPath = Join-Path $repositoryRoot "firebase.json"
    if (-not (Test-Path $firebaseConfigPath)) {
        throw "firebase.json tidak ditemukan di root repository ($repositoryRoot)."
    }

    $firebaseConfig = Get-Content $firebaseConfigPath -Raw | ConvertFrom-Json
    # Hosting may be a single object or an array of multi-site targets;
    # every target shares the same build output (build/web).
    $hostingConfig = $firebaseConfig.hosting
    if ($hostingConfig -is [System.Array]) {
        $hostingConfig = $hostingConfig[0]
    }
    $hostingPublicRelative = $hostingConfig.public
    if ([string]::IsNullOrWhiteSpace($hostingPublicRelative)) {
        $hostingPublicRelative = "varian-capture-build-diag/web"
    }
    $hostingPublicPath = Join-Path $repositoryRoot $hostingPublicRelative

    if (-not $SkipChecks) {
        Write-Host "[1/4] Checking Dart formatting..." -ForegroundColor Cyan
        dart format --output=none --set-exit-if-changed lib test tool
        if ($LASTEXITCODE -ne 0) {
            throw "dart format check gagal dengan exit code $LASTEXITCODE."
        }
    }

    Write-Host "[2/4] Building Flutter web release -> $hostingPublicPath" -ForegroundColor Cyan
    flutter build web --release -o $hostingPublicPath
    if ($LASTEXITCODE -ne 0) {
        throw "flutter build web gagal dengan exit code $LASTEXITCODE."
    }

    if (-not $SkipDeploy) {
        Write-Host "[3/4] Deploying to Firebase Hosting..." -ForegroundColor Cyan
        firebase deploy --only hosting
        if ($LASTEXITCODE -ne 0) {
            throw "firebase deploy --only hosting gagal dengan exit code $LASTEXITCODE."
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($CommitMessage)) {
        Write-Host "[4/4] Committing tracked source paths..." -ForegroundColor Cyan
        $existingPaths = $CommitPaths | Where-Object { Test-Path (Join-Path $repositoryRoot $_) }
        if ($existingPaths.Count -eq 0) {
            Write-Host "Tidak ada path commit yang ditemukan; melewati git commit." -ForegroundColor Yellow
        } else {
            git add -- $existingPaths
            if ($LASTEXITCODE -ne 0) {
                throw "git add gagal dengan exit code $LASTEXITCODE."
            }
            git diff --cached --quiet -- $existingPaths
            if ($LASTEXITCODE -eq 0) {
                Write-Host "Tidak ada perubahan baru pada path target untuk di-commit." -ForegroundColor Yellow
            } else {
                git commit --only -m $CommitMessage -- $existingPaths
                if ($LASTEXITCODE -ne 0) {
                    throw "git commit gagal dengan exit code $LASTEXITCODE."
                }
            }
        }
    }

    Write-Host "Selesai." -ForegroundColor Green
}
finally {
    Pop-Location
}
