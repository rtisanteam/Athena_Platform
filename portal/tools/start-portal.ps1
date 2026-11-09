<#
.SYNOPSIS
  Starts the published Athena-CE portal in the background on http://localhost:5222 (used by the Startup-folder shortcut).

.DESCRIPTION
  Runs the copy published by publish-local.ps1 (default %USERPROFILE%\AthenaCE\Portal), so the startup copy is always
  a released version and does not change while a new release is being worked on.
  Uses the Development settings on this machine, so the database connection comes from .NET user secrets.
  Does nothing if something is already listening on the port (e.g. the portal is already running).
  Output goes to <folder>\logs\portal_<date>.log.
#>
param(
  [string]$Folder = (Join-Path $env:USERPROFILE 'AthenaCE\Portal'),
  [int]$Port      = 5222
)
$ErrorActionPreference = 'Stop'
$logs     = Join-Path $Folder 'logs'
$startLog = Join-Path $logs 'start-portal.log'
function Note([string]$Text) { try { Add-Content -Path $startLog -Value ('{0:yyyy-MM-dd HH:mm:ss}  {1}' -f (Get-Date), $Text) } catch { } }

try {
  New-Item -ItemType Directory -Force $logs | Out-Null
  if (Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue) { Note "Port $Port is already in use - not started."; return }
  $dll = Join-Path $Folder 'AthenaCE.Portal.dll'
  if (-not (Test-Path $dll)) { throw "The portal is not published to $Folder - run portal\tools\publish-local.ps1 first." }

  $secrets = Join-Path $env:APPDATA 'Microsoft\UserSecrets\athenace-portal-6c33\secrets.json'
  if (-not (Test-Path $secrets)) { Note "WARNING: no user secrets at $secrets - the portal will start but cannot reach the database." }

  $log = Join-Path $logs ("portal_{0:yyyyMMdd}.log" -f (Get-Date))
  $env:ASPNETCORE_ENVIRONMENT = 'Development'      # user secrets hold the connection strings on this machine
  $env:ASPNETCORE_URLS        = "http://localhost:$Port"
  $env:Worker__Enabled        = 'true'         # the always-on copy runs the task queue (development previews do not)
  $p = Start-Process -FilePath 'dotnet' -ArgumentList "`"$dll`"" -WorkingDirectory $Folder -WindowStyle Hidden -PassThru `
                     -RedirectStandardOutput $log -RedirectStandardError "$log.err"
  Note "Started, process $($p.Id) (output in $log)."
}
catch { Note "FAILED: $($_.Exception.Message)"; throw }
