param(
  [int]$Port = 9333,
  [string]$Token = ""
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$bridgeDir = Join-Path $repoRoot "tool\chrome_browser_bridge"
$containerName = "varian-chrome-engine"
$imageName = "varian-chrome-engine:local"
$volumeName = "varian_chrome_profile"

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
  Write-Error "Docker is not installed or not in PATH."
  exit 1
}

try {
  docker info --format '{{.ServerVersion}}' | Out-Null
} catch {
  Write-Error "Docker daemon is not running. Start Docker Desktop and retry."
  exit 1
}

if ([string]::IsNullOrWhiteSpace($Token)) {
  $bytes = New-Object byte[] 24
  [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
  $Token = ([Convert]::ToBase64String($bytes)).Replace('+', 'A').Replace('/', 'B').Replace('=', '')
}

Write-Host "[1/3] Building Docker image $imageName ..." -ForegroundColor Cyan
docker build -t $imageName $bridgeDir
if ($LASTEXITCODE -ne 0) {
  Write-Error "Docker build failed."
  exit $LASTEXITCODE
}

Write-Host "[2/3] Starting container $containerName on 127.0.0.1:$Port ..." -ForegroundColor Cyan
docker rm -f $containerName 2>$null | Out-Null
docker run -d `
  --name $containerName `
  --shm-size=1g `
  -p "127.0.0.1:$Port`:9333" `
  -e "HOST=0.0.0.0" `
  -e "PORT=9333" `
  -e "CDP_PORT=9222" `
  -e "PROFILE_DIR=/data/chrome-profile" `
  -e "BRIDGE_TOKEN=$Token" `
  -v "${volumeName}:/data/chrome-profile" `
  $imageName | Out-Null

Start-Sleep -Seconds 3
Write-Host ""
Write-Host "=== Varian Chrome Engine is LIVE locally ===" -ForegroundColor Green
Write-Host "Local URL    : http://127.0.0.1:$Port"
Write-Host "Access Token : $Token"
Write-Host ""

if (Get-Command cloudflared -ErrorAction SilentlyContinue) {
  Write-Host "[3/3] Opening FREE Cloudflare Quick Tunnel (copy the https://*.trycloudflare.com URL below)..." -ForegroundColor Cyan
  Write-Host "Paste that URL + the Access Token above into Varian Web > Browser > Remote Chrome Engine." -ForegroundColor Yellow
  Write-Host "Press Ctrl+C to stop the tunnel. Stop container with: docker stop $containerName"
  & cloudflared tunnel --url "http://127.0.0.1:$Port"
} else {
  Write-Host "[3/3] cloudflared is not installed yet." -ForegroundColor Yellow
  Write-Host "To get a FREE public HTTPS URL (no account or credit card required):"
  Write-Host "  winget install --id Cloudflare.cloudflared -e"
  Write-Host "Then run:"
  Write-Host "  cloudflared tunnel --url http://127.0.0.1:$Port"
}
