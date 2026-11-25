<#
.SYNOPSIS
  ON THE SERVER, as administrator: saves a portal's database connection, tests it, and (re)starts the portal.

.DESCRIPTION
  Asks for the app login's password (typing hidden), tests it against Rtisan_Live, and only then writes
      <Athena>\Runtime\<Portal>\appsettings.Connection.json
  The file is readable only by Administrators, SYSTEM and the portal's own service account, is never in the repo or
  the laptop's publish, and is kept when a new version is installed. Run it again to change the password.

      .\set-connection.ps1 -Portal ACE
      .\set-connection.ps1 -Portal QWS -SqlServer 'tcp:127.0.0.1,50176'
#>
param(
  [Parameter(Mandatory)][ValidateSet('ACE', 'CFG', 'CFGC', 'QWS')][string]$Portal,
  [string]$SqlServer = 'tcp:127.0.0.1,50176',
  [string]$Database  = 'Rtisan_Live'
)
$ErrorActionPreference = 'Stop'
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')) {
  throw 'Run this in PowerShell opened as Administrator.'
}
$tools   = $PSScriptRoot
$d       = (Import-PowerShellDataFile (Join-Path $tools 'portals.psd1'))[$Portal]
$app     = Join-Path (Split-Path $tools) $Portal
$service = "Rtisan-$Portal"
$file    = Join-Path $app 'appsettings.Connection.json'
if (-not (Test-Path $app)) { throw "$app does not exist - run install-portal.ps1 -Portal $Portal first." }

$secure = Read-Host "Password for $($d.Login)" -AsSecureString
$plain  = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
try {
  function New-ConnectionString([string]$appName) {
    $b = New-Object System.Data.SqlClient.SqlConnectionStringBuilder
    $b['Data Source'] = $SqlServer; $b['Initial Catalog'] = $Database; $b['User ID'] = $d.Login; $b['Password'] = $plain
    $b['Encrypt'] = $true; $b['TrustServerCertificate'] = $true; $b['Application Name'] = $appName
    $b.ConnectionString
  }
  # the application name tells the database which portal is connecting (its own security applies)
  $portalCs = New-ConnectionString "$($d.AppName) Portal"
  $workerCs = New-ConnectionString "$($d.AppName) Worker"

  try {
    $c = New-Object System.Data.SqlClient.SqlConnection $portalCs
    $c.Open(); $cmd = $c.CreateCommand(); $cmd.CommandText = 'select schema_name()'; $schema = $cmd.ExecuteScalar(); $c.Close()
    Write-Host "Connected as $($d.Login) (default schema $schema)." -ForegroundColor Green
  } catch {
    Write-Host "That did not work: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host 'Nothing was saved.'
    exit 1
  }

  [ordered]@{ ConnectionStrings = [ordered]@{ Portal = $portalCs; Worker = $workerCs } } |
    ConvertTo-Json -Depth 3 | Set-Content $file -Encoding utf8
} finally { $plain = $null; $portalCs = $null; $workerCs = $null }

# lock the file down: no inherited rights; Administrators and SYSTEM full, the portal's service account read
icacls $file /inheritance:r /grant:r "*S-1-5-32-544:F" "*S-1-5-18:F" /C /Q | Out-Null
if (Get-Service $service -ErrorAction SilentlyContinue) { icacls $file /grant "NT SERVICE\${service}:R" /C /Q | Out-Null }
Write-Host "Saved $file (Administrators, SYSTEM and $service only)." -ForegroundColor Green

if (Get-Service $service -ErrorAction SilentlyContinue) {
  "Restarting $service ..."
  Restart-Service $service -Force
  Write-Host "Started. Open http://$($env:COMPUTERNAME):$($d.Port) in about 15 seconds." -ForegroundColor Green
}
