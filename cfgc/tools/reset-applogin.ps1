<#
.SYNOPSIS
  Deletes and recreates the AppLogin_CFG login with a new generated password, saves the CFGC portal's connection,
  and restarts the portal - all in one go.

.DESCRIPTION
  Run from your own PowerShell window (not the terminal inside the Claude app), signed in to Windows as the SQL Server
  administrator:
      powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\rabba\Downloads\Claude-working\cfgc\tools\reset-applogin.ps1

  1. stops the CFGC portal (so nothing keeps trying the old password and locks the login)
  2. drops the AppLogin_CFG login and creates it again with a new random password (letters and digits only)
  3. re-attaches the existing database user AppLogin_CFG to the new login - the CFG schema, its owner, permissions
     and all data are untouched; the default schema is CFG and the ACE schema stays denied
  4. tests the new login, then saves the Portal and Worker connections in %USERPROFILE%\CFGC\connection.json (read by start-portal.ps1)
  5. starts the portal and checks http://localhost:5232
  The password is not shown; it is added to C:\Users\<you>\CFGC\CFGC-first-sign-in.txt for your password manager.
#>
param(
  [string]$Server   = 'localhost\SQLEXPRESS',
  [string]$Database = 'Rtisan_Live',
  [string]$Login    = 'AppLogin_CFG',
  [int]   $Port     = 5232
)
$ErrorActionPreference = 'Stop'
$tools   = $PSScriptRoot
$project = Join-Path $tools '..\CFGC.Portal'
function Say($text, $colour = 'Gray') { Write-Host $text -ForegroundColor $colour }

# ---------------------------------------------------------------- 1. stop the portal
Get-CimInstance Win32_Process -Filter "Name = 'dotnet.exe'" |
  Where-Object { $_.CommandLine -like '*CFGC\Portal*CFGC.Portal.dll*' -or $_.CommandLine -like '*CFGC.Portal*' } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force; Say "Stopped CFGC portal (process $($_.ProcessId))." }

# ---------------------------------------------------------------- 2-3. recreate the login, re-attach the user
$chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789'
$bytes = New-Object byte[] 24; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
$password = 'Cfg' + (-join ($bytes | ForEach-Object { $chars[$_ % $chars.Length] })) + '9'   # upper, lower and digits for the password policy

$admin = New-Object System.Data.SqlClient.SqlConnection "Data Source=$Server;Initial Catalog=master;Integrated Security=True;TrustServerCertificate=True"
$admin.Open()
function Run($sql) { $c = $admin.CreateCommand(); $c.CommandText = $sql; [void]$c.ExecuteNonQuery() }

# close any connections the old login still has
$c = $admin.CreateCommand(); $c.CommandText = "select session_id from sys.dm_exec_sessions where login_name = '$Login'"
$r = $c.ExecuteReader(); $sessions = @(); while ($r.Read()) { $sessions += $r.GetInt16(0) }; $r.Close()
foreach ($s in $sessions) { Run "KILL $s" }

Run "IF EXISTS (SELECT 1 FROM sys.sql_logins WHERE name = '$Login') DROP LOGIN [$Login];"
Run "CREATE LOGIN [$Login] WITH PASSWORD = N'$password', DEFAULT_DATABASE = [$Database], CHECK_POLICY = ON, CHECK_EXPIRATION = OFF;"
Say "Login $Login recreated with a new password." Green

Run @"
USE [$Database];
IF USER_ID('$Login') IS NULL
    CREATE USER [$Login] FOR LOGIN [$Login] WITH DEFAULT_SCHEMA = CFG;
ELSE
    ALTER USER [$Login] WITH LOGIN = [$Login], DEFAULT_SCHEMA = CFG;
GRANT CONNECT, CREATE TABLE, CREATE VIEW, CREATE PROCEDURE, CREATE FUNCTION, CREATE TYPE, CREATE SCHEMA TO [$Login];
IF SCHEMA_ID('CFG') IS NULL EXEC (N'CREATE SCHEMA CFG AUTHORIZATION [$Login]');
ELSE IF (SELECT USER_NAME(principal_id) FROM sys.schemas WHERE name = 'CFG') <> '$Login' ALTER AUTHORIZATION ON SCHEMA::CFG TO [$Login];
IF SCHEMA_ID('ACE') IS NOT NULL
    DENY SELECT, INSERT, UPDATE, DELETE, EXECUTE, ALTER, REFERENCES, VIEW DEFINITION ON SCHEMA::ACE TO [$Login];
"@
Say "Database user $Login attached to the new login (schema CFG kept as it was)." Green
$admin.Close()

# ---------------------------------------------------------------- 4. test, then save the connections
function New-ConnectionString([string]$appName) {
  $b = New-Object System.Data.SqlClient.SqlConnectionStringBuilder
  $b['Data Source'] = $Server; $b['Initial Catalog'] = $Database; $b['User ID'] = $Login; $b['Password'] = $password
  $b['TrustServerCertificate'] = $true; $b['Application Name'] = $appName
  $b.ConnectionString
}
$portal = New-ConnectionString 'CFGC Portal'
$worker = New-ConnectionString 'CFGC Worker'

$t = New-Object System.Data.SqlClient.SqlConnection $portal; $t.Open()
$q = $t.CreateCommand(); $q.CommandText = 'select schema_name()'; $schema = $q.ExecuteScalar(); $t.Close()
Say "Test sign-in as $Login worked (default schema $schema)." Green

# saved where the CFGC start script reads it (outside AppData, so it is the same file whoever writes it)
$connFile = Join-Path $env:USERPROFILE 'CFGC\connection.json'
New-Item -ItemType Directory -Force (Split-Path $connFile) | Out-Null
[ordered]@{ Portal = $portal; Worker = $worker } | ConvertTo-Json | Set-Content $connFile -Encoding utf8
Say "Saved the Portal and Worker connections in $connFile." Green

$file = Join-Path $env:USERPROFILE 'CFGC\CFGC-first-sign-in.txt'
New-Item -ItemType Directory -Force (Split-Path $file) | Out-Null
Add-Content -Path $file -Value @"

-----------------------------------------------------------------------------------------------------
SQL login $Login (the CFGC portal's database connection) - reset $(Get-Date -Format 'd MMM yyyy HH:mm'):

  $password

Also saved in $connFile, which the CFGC start script reads. Keep a copy in your password manager.
"@
$password = $null; $portal = $null; $worker = $null
Say "The new password is in $file (for your password manager)."

# ---------------------------------------------------------------- 5. start and check
& (Join-Path $tools 'start-portal.ps1')
$ok = $false
for ($i = 0; $i -lt 20 -and -not $ok; $i++) {
  Start-Sleep -Seconds 2
  try { $ok = (Invoke-WebRequest "http://localhost:$Port/account/signin" -UseBasicParsing -TimeoutSec 5).StatusCode -eq 200 } catch { }
}
if ($ok) { Say "CFGC is running: http://localhost:$Port  (company code CFGAdmin)" Green }
else     { Say "CFGC did not answer on port $Port - see $env:USERPROFILE\CFGC\Portal\logs" Red }
