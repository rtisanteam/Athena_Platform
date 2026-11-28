<#
.SYNOPSIS
  Installs (or refreshes) the data import engine in a schema: the Data Harvester and the data import, the same code CFGC runs.

.DESCRIPTION
  For a schema that has the playbook engine already (sql\cfgc\build_cfgc.ps1). In order:
    the setup script (ACE: sql\55_ACE_import_engine.sql - tables, staged lines type, keywords, Choices_View, permissions)
    sql\shared\dhs\1_code    the harvester's functions and procedures ({[SchemaName]} templates)
    sql\cfg\code             the data import (Data_Sources_View ... Data_Upload, Data_Check, Data_Process)
    Data_Rows_View_Build     the rows view over every data set
    sql\shared\dhs\2_views   the harvester's views and the portal's
  Safe to run again.
      .\install-dhs.ps1 -Schema ACE
      .\install-dhs.ps1 -Schema ACE -Server "tcp:192.168.4.3,50176"
#>
param(
  [ValidateSet('ACE', 'CFG')] [string]$Schema = 'ACE',
  [string]$Server   = 'localhost\SQLEXPRESS',
  [string]$Database = 'Rtisan_Live'
)
$ErrorActionPreference = 'Stop'
$sql   = Resolve-Path (Join-Path $PSScriptRoot '..\..')
$code  = Join-Path $sql 'shared\install-code.ps1'
if ($Schema -eq 'ACE') {
  "== $Schema : setup (55_ACE_import_engine.sql)"
  sqlcmd -S $Server -d $Database -E -C -b -f 65001 -i (Join-Path $sql '55_ACE_import_engine.sql')
  if ($LASTEXITCODE -ne 0) { throw 'the setup script failed.' }
}
"== $Schema : the harvester's code";   & $code -Schema $Schema -Folder (Join-Path $PSScriptRoot '1_code') -Server $Server -Database $Database
"== $Schema : the data import";        & $code -Schema $Schema -Folder (Join-Path $sql 'cfg\code') -Server $Server -Database $Database
"== $Schema : the rows view";          sqlcmd -S $Server -d $Database -E -C -b -Q "EXEC $Schema.Data_Rows_View_Build"
if ($LASTEXITCODE -ne 0) { throw 'Data_Rows_View_Build failed.' }
"== $Schema : the views";              & $code -Schema $Schema -Folder (Join-Path $PSScriptRoot '2_views') -Server $Server -Database $Database
"Done: the data import engine is in $Schema ($Server)."
