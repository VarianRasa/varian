param(
  [int]$Port = 9333,
  [int]$CdpPort = 9222,
  [switch]$Visible
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$scriptPath = Join-Path $repoRoot "tool\chrome_browser_bridge\server.mjs"

if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
  Write-Error "Node.js 20+ is required to run the Varian Chrome Browser Bridge."
  exit 1
}

$argsList = @($scriptPath, "--port", "$Port", "--cdp-port", "$CdpPort")
if ($Visible) {
  $argsList += "--visible"
}

Write-Host "Starting Varian Chrome Browser Bridge on http://127.0.0.1:$Port ..." -ForegroundColor Cyan
& node @argsList
