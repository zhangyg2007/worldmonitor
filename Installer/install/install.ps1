# =============================================================================
# WorldMonitor 2.10.0-zh - Offline Self-Contained Install (Windows PowerShell)
# =============================================================================
# Req: Docker Desktop (20.10.24+) or Podman. Compose v2+.
# Usage:
#   powershell -ExecutionPolicy Bypass -File install\install.ps1
#   powershell -ExecutionPolicy Bypass -File install\install.ps1 -Action status
#   powershell -ExecutionPolicy Bypass -File install\install.ps1 -Action down
#   powershell -ExecutionPolicy Bypass -File install\install.ps1 -Action cleanup
# =============================================================================
param(
  [ValidateSet("install","status","down","cleanup")]
  [string]$Action = "install",
  [switch]$SkipImages
)

$ErrorActionPreference = "Stop"
$PkgRoot  = Split-Path -Parent $PSScriptRoot
$Deploy   = Join-Path $PkgRoot "deploy"
$Images   = Join-Path $PkgRoot "images"

function Log($m) { Write-Host "[WM] $m" -ForegroundColor Cyan }
function Errx($m) { Write-Host "[WM!] $m" -ForegroundColor Red }

$Docker = Get-Command docker -ErrorAction SilentlyContinue
if (-not $Docker) { $Docker = Get-Command podman -ErrorAction SilentlyContinue }
if (-not $Docker) { Errx "docker / podman not found. Install Docker Desktop first."; exit 1 }
$Compose = @($Docker.Source, "compose")

Log "Found $($Docker.Source)"

foreach ($f in @("$Deploy\docker-compose.offline.yml","$Deploy\docker-compose.zh.offline.yml","$PkgRoot\.env.example")) {
  if (-not (Test-Path $f)) { Errx "missing: $f"; exit 1 }
}

# --- .env ---
$EnvFile = Join-Path $PkgRoot ".env"
if (-not (Test-Path $EnvFile)) {
  Log ".env does not exist - generating from template"
  Copy-Item "$PkgRoot\.env.example" $EnvFile
  $Keys = @("RELAY_SHARED_SECRET","REDIS_PASSWORD","REDIS_TOKEN","WM_SESSION_SECRET",
            "WORLDMONITOR_API_KEY","VECTOR_PG_PASSWORD","POSTGRES_PASSWORD")
  foreach ($k in $Keys) {
    $re = "^$k=(.*)$"
    if ((Select-String -Path $EnvFile -Pattern $re) -eq $null) {
      $v = -join ((1..64) | ForEach-Object { "{0:x}" -f (Get-Random -Max 16) })
      Add-Content $EnvFile "$k=$v"
      Log "  generated: $k"
    } else {
      $cur = (Select-String -Path $EnvFile -Pattern $re).Matches[0].Groups[1].Value
      if ($cur -eq "" -or $cur -like "<REDACTED*") {
        $v = -join ((1..64) | ForEach-Object { "{0:x}" -f (Get-Random -Max 16) })
        (Get-Content $EnvFile) -replace "^$k=.*", "$k=$v" | Set-Content $EnvFile
        Log "  replaced: $k (was placeholder)"
      }
    }
  }
  Log "  WARNING: check other <REDACTED:...> placeholders; features degrade without those keys"
}

# --- images ---
if (-not $SkipImages) {
  Log "Loading offline images..."
  Get-ChildItem "$Images\*.tar" | ForEach-Object {
    Log "   loading: $($_.Name)  ($([math]::Round($_.Length/1MB)) MB)"
    & $Docker.Source load -i $_.FullName | Out-Null
  }
  Log "images loaded"
} else {
  Log "skip image load (-SkipImages)"
}

# --- actions ---
Set-Location $Deploy
$f1 = "docker-compose.offline.yml"
$f2 = "docker-compose.zh.offline.yml"

switch ($Action) {
  "status"  { & $Compose -f $f1 -f $f2 ps; exit 0 }
  "down"    { Log "stopping..."; & $Compose -f $f1 -f $f2 down; exit 0 }
  "cleanup" {
    Write-Host "!! cleanup removes containers AND data volumes !!" -ForegroundColor Yellow
    $c = Read-Host "Type YES to confirm"
    if ($c -ne "YES") { Log "aborte"; exit 0 }
    & $Compose -f $f1 -f $f2 down -v
    exit 0
  }
}

Log "starting stack (first run may take 30-90s to initialize source DB)..."
try {
  & $Compose -f $f1 -f $f2 up -d --remove-orphans
} catch {
  Errx "startup failed. log: & $Compose -f $f1 -f $f2 logs"
  & $Compose -f $f1 -f $f2 ps
  exit 1
}

Log "waiting for health..."
for ($i = 1; $i -le 30; $i++) {
  $s = & $Docker.Source ps --filter name=worldmonitor --format "{{.Status}}" 2>&1
  if ("$s" -match "healthy") { Log "   worldmonitor: $s"; break }
  if ($i -eq 30) { Log "   worldmonitor: $s (still warming)" }
  Start-Sleep -Seconds 5
}
& $Compose -f $f1 -f $f2 ps

Log "OK installed!" -ForegroundColor Green
Log "   visit: http://127.0.0.1:3000  (or your WM_PORT)"
Log "   redis-rest: http://127.0.0.1:8079"
Log "   zh-collector: http://127.0.0.1:8081"
Log "   source DB: 127.0.0.1:15432   vector DB: 127.0.0.1:5433"
