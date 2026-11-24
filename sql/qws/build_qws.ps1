<#
.SYNOPSIS
  Builds (or refreshes) QwikWins in the QWS schema: identity, the restructured playbook engine, the demo and its content.

.DESCRIPTION
  Once per server, an administrator runs sql\admin\create_AppLogin_QWS.sql (login, schema, rights). Then, in order:
    00_QWS_base.sql                 the base copied from CFG: Organisations, Keywords, CodeStore, base functions
    01_QWS_identity_tables.sql      sign-in, people, groups and task queue tables
    02_QWS_identity_modules.sql     their functions, views and procedures (Password_Hash from QWS_PASSWORD_PEPPER)
    03_QWS_identity_seed.sql        settings, permissions, QWS_Admin and the super admin
    ..\cfgc\build_cfgc.ps1 -Schema QWS   the playbook engine (Store / Library / Workbook)
    04_QWS_demo_organisations.sql   QwikWins Public Share (Wayfinder), QwikWins Public Community and Acme Cafes Ltd, and their people
    05_QWS_seed_tea.sql             the tea diagnostic, course and brew planner, published and downloaded
    06_QWS_portal_gaps.sql          views the portal reads that QWS does not have yet (Partner access, empty for now)
  Windows sign-in (sqlcmd -E). Safe to run again. Output to the console and ..\logs\build_qws_<timestamp>.log.

  The password secret word is read from QWS_PASSWORD_PEPPER and passed to script 02, which builds QWS.Password_Hash
  with it; it is never written to a file here. Without it, an existing Password_Hash is kept. Set it from your own
  PowerShell window:
      $env:QWS_PASSWORD_PEPPER = '<QwikWins secret word from your password manager>'
      .\build_qws.ps1
      Remove-Item Env:QWS_PASSWORD_PEPPER
  It must differ from Athena-CE's and CFGC's. Changing or losing it means resetting every QwikWins password.
#>
param(
  [string]$Server         = 'localhost\SQLEXPRESS',
  [string]$Database       = 'Rtisan_Live',
  [string]$PasswordPepper = $env:QWS_PASSWORD_PEPPER
)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$logs = Join-Path $here '..\logs'
New-Item -ItemType Directory -Force $logs | Out-Null
$log  = Join-Path $logs ("build_qws_{0:yyyyMMdd_HHmmss}.log" -f (Get-Date))

function Invoke-Step([string]$File, [string[]]$Vars = @()) {
  "== $File" | Tee-Object -FilePath $log -Append
  sqlcmd -S $Server -d $Database -E -C -b -f 65001 @Vars -i (Join-Path $here $File) 2>&1 | Tee-Object -FilePath $log -Append
  if ($LASTEXITCODE -ne 0) { throw "$File failed - see $log" }
}

Invoke-Step '00_QWS_base.sql'
Invoke-Step '01_QWS_identity_tables.sql'
$old = $env:PasswordPepper
try {
  $env:PasswordPepper = if ($PasswordPepper) { $PasswordPepper } else { '-' }   # sqlcmd reads it as $(PasswordPepper)
  Invoke-Step '02_QWS_identity_modules.sql'
} finally { $env:PasswordPepper = $old }
Invoke-Step '03_QWS_identity_seed.sql'
"== playbook engine" | Tee-Object -FilePath $log -Append
& (Join-Path $here '..\cfgc\build_cfgc.ps1') -Schema QWS -Server $Server -Database $Database 2>&1 | Tee-Object -FilePath $log -Append
Invoke-Step '04_QWS_demo_organisations.sql'
Invoke-Step '05_QWS_seed_tea.sql'
Invoke-Step '06_QWS_portal_gaps.sql'
"Done. Log: $log"
