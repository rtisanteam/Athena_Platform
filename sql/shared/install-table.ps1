<#
.SYNOPSIS
  Stores one table definition in <Schema>.CodeStore and creates the table, or gives it the columns it has gained
  (<Schema>.CodeStore_InstallTable), without rebuilding the rest of the engine (as build_cfgc.ps1 does for every table).

.DESCRIPTION
  The definition file is as in sql\cfgc\tables: a header line "-- Table: <Name>  v<version>  <description>", then a
  CREATE TABLE with {[SchemaName]}.{@TableName}, {@KeyColumns}, {@AuditColumns}, and backticks for quotes. Safe to run again.

      .\install-table.ps1 -Schema ACE -File ..\cfgc\tables\105_Playbooks_Rules.sql
#>
param(
  [Parameter(Mandatory)][string]$Schema,
  [Parameter(Mandatory)][string]$File,
  [string]$Server   = 'localhost\SQLEXPRESS',
  [string]$Database = 'Rtisan_Live'
)
$ErrorActionPreference = 'Stop'
$text = Get-Content $File -Raw
if ($text -notmatch '(?m)^-- Table:\s+(\S+)\s+v([\d\.]+)\s+(.*)$') { throw "${File}: no '-- Table: <Name>  v<version>  <description>' header." }
$name = $Matches[1]; $ver = $Matches[2]; $desc = $Matches[3].Trim()
if ($desc.Length -gt 100) { $desc = $desc.Substring(0, 100) }
$code = $text.Substring($text.IndexOf('CREATE TABLE'))
if (($code -replace '(?m)--.*$', '') -match "'") { throw "${File}: use backticks, not single quotes, in the definition." }
$q = { param($s) "N'" + $s.Replace("'", "''") + "'" }
$sql = @"
SET NOCOUNT ON;
DECLARE @Sys nvarchar(20) = $Schema.GETOrganisationID('GETID', '/System'),
        @Active nvarchar(20) = $Schema.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
        @Code nvarchar(max) = $(& $q $code);
IF EXISTS (SELECT 1 FROM $Schema.CodeStore WHERE OrganisationsID = @Sys AND CSCategory = 'Table' AND CSName = '$name' AND CSVersion = $ver)
    UPDATE $Schema.CodeStore SET CSCodeString = @Code, CSDescription = $(& $q $desc), Modified = GETDATE(), ModifiedBy = 'install-table'
    WHERE  OrganisationsID = @Sys AND CSCategory = 'Table' AND CSName = '$name' AND CSVersion = $ver AND CSCodeString <> @Code;
ELSE
    INSERT INTO $Schema.CodeStore (OrganisationsID, StatusID, CSCategory, CSName, CSVersion, CSDescription, CSCodeString, Created, CreatedBy)
    VALUES (@Sys, @Active, 'Table', '$name', $ver, $(& $q $desc), @Code, GETDATE(), 'install-table');
EXEC $Schema.CodeStore_InstallTable '$name';
"@
$f = Join-Path ([IO.Path]::GetTempPath()) "install-table-$Schema-$name.sql"
[IO.File]::WriteAllText($f, $sql, (New-Object Text.UTF8Encoding $true))
sqlcmd -S $Server -d $Database -E -C -b -f 65001 -i $f
if ($LASTEXITCODE -ne 0) { throw "$name failed for schema $Schema." }
Remove-Item $f
