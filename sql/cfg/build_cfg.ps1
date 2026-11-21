<#
.SYNOPSIS
  Builds (or refreshes) the CFGC foundation in the CFG schema: scripts 01-03 in sql\cfg, in order.

.DESCRIPTION
  Safe to run again. Like rebuild.ps1 for Athena-CE, it signs in as the application login (AppLogin_CFG) when the
  CFG_SQL_PASSWORD environment variable is set (passed to sqlcmd through SQLCMDPASSWORD, never on the command line);
  otherwise it uses your Windows sign-in (sqlcmd -E).
  The password secret word is read from the CFG_PASSWORD_PEPPER environment variable and passed to script 02,
  which builds CFG.Password_Hash with it; it is never written to a file. Without it, an existing Password_Hash is kept.
  Set it from your own PowerShell window (not from inside the Claude app, whose environment is separate):

      $env:CFG_PASSWORD_PEPPER = '<CFGC secret word from your password manager>'
      .\build_cfg.ps1
      Remove-Item Env:CFG_PASSWORD_PEPPER

  Keep the secret word safe: every CFGC password hash depends on it, so changing or losing it means resetting
  every password. It must differ from Athena-CE's (ACE_PASSWORD_PEPPER).
  Output goes to the console and to ..\logs\build_cfg_<timestamp>.log.
#>
param(
  [string]$Server         = 'localhost\SQLEXPRESS',
  [string]$Database       = 'Rtisan_Live',
  [string]$User           = 'AppLogin_CFG',
  [string]$Password       = $env:CFG_SQL_PASSWORD,
  [string]$PasswordPepper = $env:CFG_PASSWORD_PEPPER
)
$ErrorActionPreference = 'Stop'
[string[]]$auth = if ($Password) { '-U', $User } else { '-E' }
$here  = $PSScriptRoot
$logs  = Join-Path $here '..\logs'
New-Item -ItemType Directory -Force $logs | Out-Null
$log   = Join-Path $logs ("build_cfg_{0:yyyyMMdd_HHmmss}.log" -f (Get-Date))
$steps = '01_CFG_identity_tables.sql', '02_CFG_identity_modules.sql', '03_CFG_identity_seed.sql', '04_CFG_demo_people.sql', '05_CFG_cfgc_structure.sql', '10_CFG_dhs_validation.sql',
          '20_CFG_playbooks_tables.sql', '21_CFG_playbooks_modules.sql', '22_CFG_load_ar_model.sql', '23_CFG_portal_data_views.sql'

$oldPwd = $env:SQLCMDPASSWORD
if ($Password) { $env:SQLCMDPASSWORD = $Password }
try {
  foreach ($f in $steps) {
    $path = Join-Path $here $f
    if (-not (Test-Path $path)) { throw "Missing script: $f" }
    "== $f" | Tee-Object -FilePath $log -Append
    $vars = @('-v', "PasswordPepper=$(if ($PasswordPepper) { $PasswordPepper } else { '-' })")
    sqlcmd -S $Server -d $Database @auth -C -b @vars -i $path 2>&1 | Tee-Object -FilePath $log -Append
    if ($LASTEXITCODE -ne 0) { throw "$f failed - see $log" }
  }
  # the shared playbook engine (sql\shared), then what needs it: 24 app settings (its table is a CodeStore definition),
  # 25 the v2 library and Nova Forge (read from the v1 tables 20-22 just loaded) and 26 the switch-over (v1 data cleared)
  "== shared playbook engine" | Tee-Object -FilePath $log -Append
  & (Join-Path $here '..\shared\install-shared.ps1') -Schema CFG -Server $Server -Database $Database 2>&1 | Tee-Object -FilePath $log -Append
  foreach ($f in '24_CFG_app_settings.sql', '25_CFG_engine_v2_seed.sql', '26_CFG_engine_v2_switchover.sql', '27_CFG_file_storage.sql', '28_CFG_data_upload.sql', '29_CFG_data_import_v2.sql') {
    "== $f" | Tee-Object -FilePath $log -Append
    sqlcmd -S $Server -d $Database @auth -C -b -i (Join-Path $here $f) 2>&1 | Tee-Object -FilePath $log -Append
    if ($LASTEXITCODE -ne 0) { throw "$f failed - see $log" }
  }
  # procedures and views kept in CodeStore as {[SchemaName]} templates (sql/cfg/code)
  & (Join-Path $here '..\shared\install-code.ps1') -Schema CFG -Folder (Join-Path $here 'code') -Server $Server -Database $Database 2>&1 | Tee-Object -FilePath $log -Append
  # the rows view the Data tab reads is built from the data sets: build it again so it has the installed version's columns
  sqlcmd -S $Server -d $Database @auth -C -b -Q "EXEC CFG.Data_Rows_View_Build" 2>&1 | Tee-Object -FilePath $log -Append
} finally { $env:SQLCMDPASSWORD = $oldPwd }
"Done. Log: $log"
