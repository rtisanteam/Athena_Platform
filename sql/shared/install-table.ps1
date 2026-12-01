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
-- the views built on the table see its new columns: a view written as SELECT t.*, ... keeps the columns it had when it was
-- made, so a column added to the table shifts the ones after it (1 Dec 2026: Portal_Playbook_Rules broke every playbook page)
DECLARE @v nvarchar(300);
DECLARE rv CURSOR LOCAL FAST_FORWARD FOR
    SELECT DISTINCT QUOTENAME(OBJECT_SCHEMA_NAME(d.referencing_id)) + '.' + QUOTENAME(OBJECT_NAME(d.referencing_id))
    FROM   sys.sql_expression_dependencies d JOIN sys.views v ON v.object_id = d.referencing_id
    WHERE  d.referenced_id = OBJECT_ID('$Schema.$name') AND OBJECTPROPERTYEX(v.object_id, 'IsSchemaBound') = 0;
OPEN rv; FETCH rv INTO @v;
WHILE @@FETCH_STATUS = 0 BEGIN
    BEGIN TRY EXEC sp_refreshview @v; END TRY BEGIN CATCH PRINT CONCAT('Could not refresh ', @v, ': ', ERROR_MESSAGE()); END CATCH
    FETCH rv INTO @v;
END
CLOSE rv; DEALLOCATE rv;
"@
$f = Join-Path ([IO.Path]::GetTempPath()) "install-table-$Schema-$name.sql"
[IO.File]::WriteAllText($f, $sql, (New-Object Text.UTF8Encoding $true))
sqlcmd -S $Server -d $Database -E -C -b -f 65001 -i $f
if ($LASTEXITCODE -ne 0) { throw "$name failed for schema $Schema." }
Remove-Item $f
