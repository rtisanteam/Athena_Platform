<#
.SYNOPSIS
  Public pages, phase 1 (docs/public-offer-design.md): the three tables, the procedures and views, and the permissions,
  in ACE, CFG and QWS. Safe to run again.
      .\77_public_offers.ps1                                    # the laptop
      .\77_public_offers.ps1 -Server "tcp:192.168.4.3,50176"    # the server
  Keep this file ASCII.
#>
param(
  [string]$Server   = 'localhost\SQLEXPRESS',
  [string]$Database = 'Rtisan_Live',
  [string[]]$Schemas = @('ACE', 'CFG', 'QWS')
)
$ErrorActionPreference = 'Stop'
$here   = $PSScriptRoot
$tables = '114_Public_Pages.sql', '115_Public_Workbooks.sql', '116_Public_Feedback.sql', '117_Public_Groups.sql'
$code   = '29_Session_Manage.sql', '41_Portal_Journeys.sql', '59_Public_Visit.sql', '60_Public_Manage.sql',
          '61_Portal_Public_Pages.sql', '62_Portal_Public_Workbooks.sql', '63_Portal_Public_Feedback.sql', '64_Portal_Public_Groups.sql'
$tmp = Join-Path ([IO.Path]::GetTempPath()) 'public-offers-code'

foreach ($s in $Schemas) {
    "== $s on $Server"
    foreach ($t in $tables) {
        & (Join-Path $here 'shared\install-table.ps1') -Schema $s -File (Join-Path $here "cfgc\tables\$t") -Server $Server -Database $Database
    }
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    New-Item -ItemType Directory -Force $tmp | Out-Null
    foreach ($c in $code) { Copy-Item (Join-Path $here "cfgc\code\$c") $tmp }
    & (Join-Path $here 'shared\install-code.ps1') -Schema $s -Folder $tmp -Server $Server -Database $Database
    Remove-Item $tmp -Recurse -Force
}
sqlcmd -S $Server -d $Database -E -C -b -i (Join-Path $here '77_public_offers.sql')
if ($LASTEXITCODE -ne 0) { throw 'The permissions failed.' }
