<#
.SYNOPSIS
  ON THE SERVER, as administrator: installs (or updates) a portal staged by publish-server.ps1 and runs it as a
  Windows service.

.DESCRIPTION
  Folders (found from where this script sits, <Athena>\Runtime\_tools):
      <Athena>\Runtime\_staging\<Portal>   the new version, copied from the laptop
      <Athena>\Runtime\<Portal>            the running program (replaced on each install)
      <Athena>\Store\<Portal>              what the portal keeps: uploads, logos, keys (never replaced)
  Steps: stop the service, copy the staged files over the program folder (the server's own settings files are kept),
  write the server settings (appsettings.Production.json), create the service the first time, then start it and check
  that the sign-in page answers.

  The service runs as its own virtual account (NT SERVICE\Rtisan-<Portal>), which can read the program folder and
  change only its Store folder. It starts with Windows and restarts itself if it stops unexpectedly.

  The database connection is not set here: run set-connection.ps1 once per portal (it asks for the password).

      .\install-portal.ps1 -Portal ACE
      .\install-portal.ps1 -Portal QWS -OpenFirewall
#>
param(
  [Parameter(Mandatory)][ValidateSet('ACE', 'CFG', 'CFGC', 'QWS')][string]$Portal,
  [switch]$OpenFirewall,               # allow the portal's port through Windows Firewall (network access)
  [bool]$ShowCodeOnScreen = $true      # sign-in codes on screen: needed until email is built (see the note at the end)
)
$ErrorActionPreference = 'Stop'
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')) {
  throw 'Run this in PowerShell opened as Administrator.'
}

# ------------------------------------------------------------------ where things are (local paths, never the share)
function Get-LocalPath([string]$path) {
  if ($path -match '^\\\\[^\\]+\\([^\\]+)(.*)$') {                  # \\server\share\rest -> the share's folder on this server
    $share = Get-SmbShare -Name $Matches[1] -ErrorAction SilentlyContinue
    if (-not $share) { throw "Run this script on the server itself (share $($Matches[1]) is not on this machine)." }
    return (Join-Path $share.Path $Matches[2].TrimStart('\'))
  }
  $drive = Split-Path $path -Qualifier
  $net = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID = '$drive' AND DriveType = 4" -ErrorAction SilentlyContinue
  if ($net) { return Get-LocalPath ($path -replace "^$drive", $net.ProviderName) }
  return $path
}
$tools   = Get-LocalPath $PSScriptRoot
$runtime = Split-Path $tools
$store   = Join-Path (Split-Path $runtime) 'Store'
$d       = (Import-PowerShellDataFile (Join-Path $tools 'portals.psd1'))[$Portal]
$staged  = Join-Path $runtime "_staging\$Portal"
$app     = Join-Path $runtime $Portal
$data    = Join-Path $store $Portal
$service = "Rtisan-$Portal"
$account = "NT SERVICE\$service"
$exe     = Join-Path $app $d.Exe

"Installing $Portal ($($d.Name))"
"  program: $app"
"  store:   $data"
if (-not (Test-Path (Join-Path $staged $d.Exe))) { throw "Nothing staged in $staged - run deploy\publish-server.ps1 -Portal $Portal on the laptop first." }
Get-Content (Join-Path $staged 'version.txt') -ErrorAction SilentlyContinue | ForEach-Object { "  $_" }

# ------------------------------------------------------------------ 1. stop the running copy
$svc = Get-Service $service -ErrorAction SilentlyContinue
if ($svc -and $svc.Status -ne 'Stopped') {
  "Stopping $service ..."
  Stop-Service $service -Force
  (Get-Service $service).WaitForStatus('Stopped', [TimeSpan]::FromSeconds(60))
  Start-Sleep -Seconds 2
}

# ------------------------------------------------------------------ 2. copy the new version in (server settings kept)
New-Item -ItemType Directory -Force $app, $data, (Join-Path $data 'uploads'), (Join-Path $data 'keys') | Out-Null
robocopy $staged $app /MIR /XF appsettings.Connection.json appsettings.Production.json /NFL /NDL /NJH /NJS /NP /R:3 /W:5 | Out-Null
if ($LASTEXITCODE -ge 8) { throw "Copying the new version into $app failed (robocopy code $LASTEXITCODE). The service is stopped." }
"Copied the new version."

# ------------------------------------------------------------------ 3. the server settings (no secrets here)
$settings = [ordered]@{
  Urls          = "http://*:$($d.Port)"
  Portal        = [ordered]@{ ShowTwoFactorCodeOnScreen = $ShowCodeOnScreen }
  Worker        = [ordered]@{ Enabled = $d.Worker }
  Documents     = [ordered]@{ Root = (Join-Path $data 'uploads') }      # logos go beside it, in <Store>\<Portal>\logos
  DataProtection = [ordered]@{ KeysFolder = (Join-Path $data 'keys') }
}
if ($d.EngineSchema) { $settings.Portal.EngineSchema = $d.EngineSchema }
$settings | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $app 'appsettings.Production.json') -Encoding utf8

# ------------------------------------------------------------------ 4. the service (first time only)
if (-not $svc) {
  "Creating service $service (runs as $account) ..."
  New-Service -Name $service -DisplayName "Rtisan $($d.Name) portal" -BinaryPathName "`"$exe`"" -StartupType Automatic `
              -Description "Rtisan $($d.Name) portal on port $($d.Port). Program: $app" | Out-Null
  sc.exe config $service obj= $account | Out-Null
  sc.exe failure $service reset= 86400 actions= restart/60000/restart/60000/restart/300000 | Out-Null
}
# rights for the service's own account: read the program, change only its Store folder
icacls $app  /grant "${account}:(OI)(CI)RX" /T /C /Q | Out-Null
icacls $data /grant "${account}:(OI)(CI)M"  /T /C /Q | Out-Null

if ($OpenFirewall -and -not (Get-NetFirewallRule -DisplayName $service -ErrorAction SilentlyContinue)) {
  New-NetFirewallRule -DisplayName $service -Direction Inbound -Protocol TCP -LocalPort $d.Port -Action Allow | Out-Null
  "Firewall: port $($d.Port) opened."
}

# ------------------------------------------------------------------ 5. start and check
if (-not (Test-Path (Join-Path $app 'appsettings.Connection.json'))) {
  Write-Warning "No database connection yet. Run:  $tools\set-connection.ps1 -Portal $Portal   (it starts the portal)."
  return
}
"Starting $service ..."
Start-Service $service
$url = "http://localhost:$($d.Port)/account/signin"
$ok = $false
foreach ($i in 1..20) {
  Start-Sleep -Seconds 3
  try { $r = Invoke-WebRequest $url -UseBasicParsing -TimeoutSec 10; if ($r.StatusCode -eq 200) { $ok = $true; break } } catch { }
}
if ($ok) { Write-Host "$Portal is running: http://$($env:COMPUTERNAME):$($d.Port)" -ForegroundColor Green }
else     { Write-Warning "$Portal did not answer on $url. Check Event Viewer > Windows Logs > Application (source $($d.Exe -replace '\.exe$'))." }

if ($ShowCodeOnScreen) {
  Write-Warning 'Sign-in codes are shown on screen (no email yet). Fine for testing; not for open internet use.'
}
