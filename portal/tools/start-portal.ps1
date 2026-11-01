<#
.SYNOPSIS
  Starts the published Athena-CE portal in the background on http://localhost:5222 (used by the Startup-folder shortcut).

.DESCRIPTION
  Runs the copy published by publish-local.ps1 (default %LOCALAPPDATA%\AthenaCE\Portal), so the startup copy is always
  a released version and does not change while a new release is being worked on.
  Uses the Development settings on this machine, so the database connection comes from .NET user secrets.
  Does nothing if something is already listening on the port (e.g. the portal is already running).
  Output goes to <folder>\logs\portal_<date>.log.
#>
param(
  [string]$Folder = (Join-Path $env:LOCALAPPDATA 'AthenaCE\Portal'),
  [int]$Port      = 5222
)
$ErrorActionPreference = 'Stop'

if (Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue) { return }
$dll = Join-Path $Folder 'AthenaCE.Portal.dll'
if (-not (Test-Path $dll)) { throw "The portal is not published to $Folder - run portal\tools\publish-local.ps1 first." }

$logs = Join-Path $Folder 'logs'
New-Item -ItemType Directory -Force $logs | Out-Null
$log = Join-Path $logs ("portal_{0:yyyyMMdd}.log" -f (Get-Date))

$env:ASPNETCORE_ENVIRONMENT = 'Development'      # user secrets hold the connection strings on this machine
$env:ASPNETCORE_URLS        = "http://localhost:$Port"
Start-Process -FilePath 'dotnet' -ArgumentList "`"$dll`"" -WorkingDirectory $Folder -WindowStyle Hidden `
              -RedirectStandardOutput $log -RedirectStandardError "$log.err"
