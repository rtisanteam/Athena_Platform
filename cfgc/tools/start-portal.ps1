<#
.SYNOPSIS
  Starts the published CFGC portal in the background on http://localhost:5232 (used by the Startup-folder shortcut).

.DESCRIPTION
  Runs the copy published by publish-local.ps1 (default %USERPROFILE%\CFGC\Portal), so the startup copy is always
  a released version and does not change while a new release is being worked on.
  Uses the Development settings on this machine, so the database connection comes from .NET user secrets.
  Does nothing if something is already listening on the port (e.g. the portal is already running).
  Output goes to <folder>\logs\portal_<date>.log.
#>
param(
  [string]$Folder = (Join-Path $env:USERPROFILE 'CFGC\Portal'),
  [int]$Port      = 5232,
  [string]$EngineSchema,                 # the restructure: run against the new engine's schema (e.g. CFGC); empty = as before
  [switch]$NoWorker                      # leave the task queue to the main portal (a second portal must not run it too)
)
$ErrorActionPreference = 'Stop'
$logs     = Join-Path $Folder 'logs'
$startLog = Join-Path $logs 'start-portal.log'
function Note([string]$Text) { try { Add-Content -Path $startLog -Value ('{0:yyyy-MM-dd HH:mm:ss}  {1}' -f (Get-Date), $Text) } catch { } }

try {
  New-Item -ItemType Directory -Force $logs | Out-Null
  if (Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue) { Note "Port $Port is already in use - not started."; return }
  $dll = Join-Path $Folder 'CFGC.Portal.dll'
  if (-not (Test-Path $dll)) { throw "The portal is not published to $Folder - run portal\tools\publish-local.ps1 first." }

  # the database connection: %USERPROFILE%\CFGC\connection.json ({ "Portal": "...", "Worker": "..." }) when present
  # (written by reset-applogin.ps1; it wins over user secrets), otherwise the user secrets
  $connFile = Join-Path $env:USERPROFILE 'CFGC\connection.json'
  $secrets  = Join-Path $env:APPDATA 'Microsoft\UserSecrets\cfgc-portal-4e7a\secrets.json'
  if (Test-Path $connFile) {
    $conn = Get-Content $connFile -Raw | ConvertFrom-Json
    $env:ConnectionStrings__Portal = $conn.Portal
    $env:ConnectionStrings__Worker = $conn.Worker
  }
  elseif (-not (Test-Path $secrets)) { Note "WARNING: no $connFile and no user secrets - the portal will start but cannot reach the database." }

  $log = Join-Path $logs ("portal_{0:yyyyMMdd}.log" -f (Get-Date))
  $env:ASPNETCORE_ENVIRONMENT = 'Development'      # user secrets hold the connection strings on this machine
  $env:ASPNETCORE_URLS        = "http://localhost:$Port"
  $env:Worker__Enabled        = $(if ($NoWorker) { 'false' } else { 'true' })   # the always-on copy runs the task queue (a second portal leaves it to the first)
  if ($EngineSchema) { $env:Portal__EngineSchema = $EngineSchema } else { Remove-Item Env:Portal__EngineSchema -ErrorAction SilentlyContinue }
  $p = Start-Process -FilePath 'dotnet' -ArgumentList "`"$dll`"" -WorkingDirectory $Folder -WindowStyle Hidden -PassThru `
                     -RedirectStandardOutput $log -RedirectStandardError "$log.err"
  Note "Started, process $($p.Id) (output in $log)."
}
catch { Note "FAILED: $($_.Exception.Message)"; throw }
