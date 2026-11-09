<#
.SYNOPSIS
  Saves the CFGC portal's database connection (AppLogin_CFG) in %USERPROFILE%\CFGC\connection.json, tests it, and restarts the portal.

.DESCRIPTION
  Run from your own PowerShell window (not the terminal inside the Claude app):
      powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\rabba\Downloads\Claude-working\cfgc\tools\set-connection.ps1
  The password is asked for with the typing hidden, never shown or written to the console, and the connection strings
  are built with SqlConnectionStringBuilder, so characters such as $ ; ' " in the password are handled correctly.
  Nothing is saved unless the password works.
#>
param(
  [string]$Server   = 'localhost\SQLEXPRESS',
  [string]$Database = 'Rtisan_Live',
  [string]$User     = 'AppLogin_CFG'
)
$ErrorActionPreference = 'Stop'
$project = Join-Path $PSScriptRoot '..\CFGC.Portal'

$secure = Read-Host "Password for $User" -AsSecureString
$plain  = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))

function New-ConnectionString([string]$appName) {
  $b = New-Object System.Data.SqlClient.SqlConnectionStringBuilder
  $b['Data Source'] = $Server; $b['Initial Catalog'] = $Database; $b['User ID'] = $User; $b['Password'] = $plain
  $b['TrustServerCertificate'] = $true; $b['Application Name'] = $appName
  $b.ConnectionString
}
$portal = New-ConnectionString 'CFGC Portal'
$worker = New-ConnectionString 'CFGC Worker'

# test before saving
try {
  $c = New-Object System.Data.SqlClient.SqlConnection $portal
  $c.Open()
  $cmd = $c.CreateCommand(); $cmd.CommandText = 'select schema_name()'; $schema = $cmd.ExecuteScalar(); $c.Close()
  Write-Host "Connected as $User (default schema $schema)." -ForegroundColor Green
} catch {
  Write-Host "That password did not work: $($_.Exception.Message)" -ForegroundColor Red
  Write-Host 'Nothing was saved.'
  exit 1
}

# saved where the CFGC start script reads it (outside AppData, so it is the same file whoever writes it)
$connFile = Join-Path $env:USERPROFILE 'CFGC\connection.json'
New-Item -ItemType Directory -Force (Split-Path $connFile) | Out-Null
try {
  [ordered]@{ Portal = $portal; Worker = $worker } | ConvertTo-Json | Set-Content $connFile -Encoding utf8
  Write-Host "Saved the Portal and Worker connections in $connFile." -ForegroundColor Green
} finally { $plain = $null; $portal = $null; $worker = $null }

# restart the always-on copy so it reads the new connection
Get-CimInstance Win32_Process -Filter "Name = 'dotnet.exe'" |
  Where-Object { $_.CommandLine -like '*CFGC\Portal*CFGC.Portal.dll*' } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
Start-Sleep -Seconds 2
& (Join-Path $PSScriptRoot 'start-portal.ps1')
Write-Host 'CFGC restarted. Open http://localhost:5232 in about 10 seconds.' -ForegroundColor Green
