<#
.SYNOPSIS
  Starts the QwikWins portal for local testing on http://localhost:5252.

.DESCRIPTION
  Runs the copy published by publish-local.ps1 (default %USERPROFILE%\QwikWins\Portal).
  Local testing connects with your Windows sign-in (Integrated Security), named "QwikWins Portal" so the database treats
  it as the portal and applies the portal's own security. The AppLogin_QWS connection (SQL login and password) is for
  hosting; set it later through user secrets or the server's settings, never in this file.
  Does nothing if something is already listening on the port. Output goes to <folder>\logs\portal_<date>.log.
#>
param(
  [string]$Folder = (Join-Path $env:USERPROFILE 'QwikWins\Portal'),
  [int]$Port      = 5252
)
$ErrorActionPreference = 'Stop'
$logs = Join-Path $Folder 'logs'
New-Item -ItemType Directory -Force $logs | Out-Null
if (Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue) { "Port $Port is already in use - not started."; return }
$dll = Join-Path $Folder 'QWS.Portal.dll'
if (-not (Test-Path $dll)) { throw "The portal is not published to $Folder - run qws\tools\publish-local.ps1 first." }

$log = Join-Path $logs ("portal_{0:yyyyMMdd}.log" -f (Get-Date))
$env:ASPNETCORE_ENVIRONMENT        = 'Development'
$env:ASPNETCORE_URLS               = "http://localhost:$Port"
$env:ConnectionStrings__Portal     = 'Server=localhost\SQLEXPRESS;Database=Rtisan_Live;Integrated Security=True;TrustServerCertificate=True;Application Name=QwikWins Portal'
$env:ConnectionStrings__Worker     = 'Server=localhost\SQLEXPRESS;Database=Rtisan_Live;Integrated Security=True;TrustServerCertificate=True;Application Name=QwikWins Worker'
$env:Portal__DirectorySchema       = 'QWS'
$env:Portal__ShowTwoFactorCodeOnScreen = 'true'
$env:Worker__Enabled               = 'true'
$p = Start-Process -FilePath 'dotnet' -ArgumentList "`"$dll`"" -WorkingDirectory $Folder -WindowStyle Hidden -PassThru `
                   -RedirectStandardOutput $log -RedirectStandardError "$log.err"
"Started QwikWins on http://localhost:$Port (process $($p.Id), output in $log)."
