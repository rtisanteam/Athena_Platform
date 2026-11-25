<#
.SYNOPSIS
  Builds (or refreshes) the restructured playbook engine in the CFGC schema, alongside the CFG demo (which it does not touch).
.DESCRIPTION
  In order:
    00_CFGC_bridge.sql      CFGC's own CodeStore and Session_Resume; synonyms for everything shared with CFG
    the installers          sql\shared\00_CodeStore_InstallTable / InstallCode, for CFGC
    01_CFGC_keywords.sql    the new lists (PlaybookLevel, PlaybookType, PublishStatus, RuleKind ...)
    tables\*.sql            one definition each ("-- Table: <Name>  v<version>  <description>", backticks for quotes),
                            stored in CFGC.CodeStore, then created (or given the columns they gained) by CodeStore_InstallTable
    code\*.sql              procedures, views and functions ({[SchemaName]} templates) via sql\shared\install-code.ps1
    the bridge again        so a name CFGC now builds itself is no longer a synonym
  Windows sign-in (sqlcmd -E). Safe to run again. Output to the console and ..\logs\build_cfgc_<timestamp>.log.
      .\build_cfgc.ps1                  (CFGC)
      .\build_cfgc.ps1 -Schema ACE      (Athena-CE; run sql\48_ACE_restructure_retire_v2.sql once before the first build)
      .\build_cfgc.ps1 -Schema CFG      (CFGC in place; run sql\cfg\40 first, then 41 and 42)
      .\build_cfgc.ps1 -Schema QWS      (QwikWins; sql\qws\build_qws.ps1 runs it after the QWS identity)
  ACE has its own identity, keywords and settings, so it has no bridge.
#>
param(
  [ValidateSet('CFGC', 'CFG', 'ACE', 'QWS')] [string]$Schema = 'CFGC',
  [string]$Server   = 'localhost\SQLEXPRESS',
  [string]$Database = 'Rtisan_Live'
)
$ErrorActionPreference = 'Stop'
$here   = $PSScriptRoot
$shared = Join-Path $here '..\shared'
$logs   = Join-Path $here '..\logs'
New-Item -ItemType Directory -Force $logs | Out-Null
$log  = Join-Path $logs ("build_{1}_{0:yyyyMMdd_HHmmss}.log" -f (Get-Date), $Schema.ToLower())
$tmp  = Join-Path ([IO.Path]::GetTempPath()) 'build-cfgc'
New-Item -ItemType Directory -Force $tmp | Out-Null

function Invoke-SqlFile([string]$Path, [string]$Label) {
  "== $Label" | Tee-Object -FilePath $log -Append
  sqlcmd -S $Server -d $Database -E -C -b -f 65001 -i $Path 2>&1 | Tee-Object -FilePath $log -Append
  if ($LASTEXITCODE -ne 0) { throw "$Label failed - see $log" }
}
function Invoke-SqlText([string]$Text, [string]$Label) {
  $f = Join-Path $tmp ($Label -replace '[^\w\.-]', '_')
  [IO.File]::WriteAllText($f, $Text, (New-Object Text.UTF8Encoding $false))
  Invoke-SqlFile $f $Label
}
function Expand([string]$Text) { $Text.Replace('{[SchemaName]}', $Schema) }

if ($Schema -eq 'CFGC') { Invoke-SqlFile (Join-Path $here '00_CFGC_bridge.sql') 'bridge' }
Invoke-SqlText (Expand (Get-Content (Join-Path $shared '00_CodeStore_InstallTable.sql') -Raw)) 'installer_table.sql'
Invoke-SqlText (Expand (Get-Content (Join-Path $shared '00_CodeStore_InstallCode.sql') -Raw)) 'installer_code.sql'
Invoke-SqlText (Expand (Get-Content (Join-Path $here '01_CFGC_keywords.sql') -Raw)) 'keywords.sql'

foreach ($file in Get-ChildItem (Join-Path $here 'tables') -Filter *.sql | Sort-Object Name) {
  $text = Get-Content $file.FullName -Raw
  if ($text -notmatch '(?m)^-- Table:\s+(\S+)\s+v([\d\.]+)\s+(.*)$') { throw "$($file.Name): no '-- Table: <Name>  v<version>  <description>' header." }
  $name = $Matches[1]; $ver = $Matches[2]; $desc = $Matches[3].Trim()
  if ($desc.Length -gt 100) { $desc = $desc.Substring(0, 100) }
  $code = $text.Substring($text.IndexOf('CREATE TABLE'))
  if (($code -replace '(?m)--.*$', '') -match "'") { throw "$($file.Name): use backticks, not single quotes, in the definition." }
  $q = { param($s) "N'" + $s.Replace("'", "''") + "'" }
  $sql = @"
SET NOCOUNT ON;
DECLARE @Sys nvarchar(20) = $Schema.GETOrganisationID('GETID', '/System'),
        @Active nvarchar(20) = $Schema.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
        @Code nvarchar(max) = $(& $q $code);
IF EXISTS (SELECT 1 FROM $Schema.CodeStore WHERE OrganisationsID = @Sys AND CSCategory = 'Table' AND CSName = '$name' AND CSVersion = $ver)
    UPDATE $Schema.CodeStore SET CSCodeString = @Code, CSDescription = $(& $q $desc), Modified = GETDATE(), ModifiedBy = 'build_cfgc'
    WHERE  OrganisationsID = @Sys AND CSCategory = 'Table' AND CSName = '$name' AND CSVersion = $ver AND CSCodeString <> @Code;
ELSE
    INSERT INTO $Schema.CodeStore (OrganisationsID, StatusID, CSCategory, CSName, CSVersion, CSDescription, CSCodeString, Created, CreatedBy)
    VALUES (@Sys, @Active, 'Table', '$name', $ver, $(& $q $desc), @Code, GETDATE(), 'build_cfgc');
EXEC $Schema.CodeStore_InstallTable '$name';
"@
  Invoke-SqlText $sql "table_$name.sql"
}

"== code" | Tee-Object -FilePath $log -Append
& (Join-Path $shared 'install-code.ps1') -Schema $Schema -Folder (Join-Path $here 'code') -Server $Server -Database $Database 2>&1 | Tee-Object -FilePath $log -Append
if ($Schema -eq 'CFGC') { Invoke-SqlFile (Join-Path $here '00_CFGC_bridge.sql') 'bridge (again)' }
"Done. Log: $log"
