param(
  [int]$Port = 20130,
  [string]$HostAddress = "127.0.0.1",
  [ValidateSet("demo", "triposr", "trellis", "hunyuan3d", "comfyui")]
  [string]$Provider = "demo",
  [string]$PythonExecutable = "python",
  [string]$TripoSRRoot = "",
  [string]$TripoSRModel = "",
  [string]$BlenderBin = ""
)

$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Join-Path $PSScriptRoot "../..")).Path
$env:PYTHONPATH = if ($env:PYTHONPATH) { "$root;$env:PYTHONPATH" } else { $root }
$env:AI_3D_DEFAULT_PROVIDER = $Provider
# Fail closed unless the bind is loopback. Demo/local runs bind
# 127.0.0.1 by default and may opt into unauthenticated loopback use;
# any non-loopback bind without a token is refused by the worker.
$isLoopbackBind = $HostAddress -in @("127.0.0.1", "::1", "localhost")
if ($isLoopbackBind -and -not $env:VARIAN_3D_WORKER_TOKEN) {
  $env:AI_3D_ALLOW_INSECURE_NO_AUTH = "true"
  Write-Warning "AI_3D_ALLOW_INSECURE_NO_AUTH=true (loopback demo). Set VARIAN_3D_WORKER_TOKEN for any non-loopback bind."
}
if (-not $isLoopbackBind -and -not $env:VARIAN_3D_WORKER_TOKEN) {
  throw "Refusing non-loopback bind without VARIAN_3D_WORKER_TOKEN. Set a token or bind to 127.0.0.1."
}
if ($TripoSRRoot) { $env:TRIPOSR_ROOT = $TripoSRRoot }
if ($TripoSRModel) { $env:TRIPOSR_MODEL = $TripoSRModel }
if ($BlenderBin) { $env:BLENDER_BIN = $BlenderBin }
& $PythonExecutable -m uvicorn tool.ai_3d_worker.app:app --host $HostAddress --port $Port --no-access-log
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
