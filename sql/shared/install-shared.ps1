<#
.SYNOPSIS
  Installs the shared playbook engine (v2) into a product schema: ACE, CFG or a premium schema.

.DESCRIPTION
  The shared scripts are templates written with {[SchemaName]} (backticks for quotes in table definitions):
    00_CodeStore_InstallTable.sql   the installer procedure (placeholder replaced here, as for any module)
    01_Playbooks_keywords.sql       the lists the engine uses
    tables\*.sql                    one table definition each; the header line names it and gives its version:
                                    -- Table: <Name>  v<version>  <description>
  Each table definition is stored in <Schema>.CodeStore (category Table; a new version is added, the same version is
  updated), then <Schema>.CodeStore_InstallTable creates the table, its Transactions_ archive and MasterTrigger, or adds
  the columns it has gained. Safe to run again.

      .\install-shared.ps1 -Schema ACE
      .\install-shared.ps1 -Schema CFG
#>
param(
  [Parameter(Mandatory)][string]$Schema,
  [string]$Server   = 'localhost\SQLEXPRESS',
  [string]$Database = 'Rtisan_Live',
  [string]$LibraryOwner                 # company code of the library's owner (default ACE: ACEADMIN, CFG: CFGCLUB)
)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$tmp  = Join-Path ([IO.Path]::GetTempPath()) "install-shared-$Schema"
New-Item -ItemType Directory -Force $tmp | Out-Null

function Invoke-Sql([string]$Text, [string]$Label) {
  $f = Join-Path $tmp ($Label -replace '[^\w\.-]', '_')
  [IO.File]::WriteAllText($f, $Text, [Text.Encoding]::ASCII)
  sqlcmd -S $Server -d $Database -E -C -b -i $f
  if ($LASTEXITCODE -ne 0) { throw "$Label failed for schema $Schema." }
}
function Expand([string]$Text) { $Text.Replace('{[SchemaName]}', $Schema) }

"== $Schema : installer and keywords"
Invoke-Sql (Expand (Get-Content (Join-Path $here '00_CodeStore_InstallTable.sql') -Raw)) '00_installer.sql'
Invoke-Sql (Expand (Get-Content (Join-Path $here '00_CodeStore_InstallCode.sql') -Raw)) '00_code_installer.sql'
Invoke-Sql (Expand (Get-Content (Join-Path $here '01_Playbooks_keywords.sql') -Raw)) '01_keywords.sql'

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
    UPDATE $Schema.CodeStore SET CSCodeString = @Code, CSDescription = $(& $q $desc), Modified = GETDATE(), ModifiedBy = 'install-shared'
    WHERE  OrganisationsID = @Sys AND CSCategory = 'Table' AND CSName = '$name' AND CSVersion = $ver AND CSCodeString <> @Code;
ELSE
    INSERT INTO $Schema.CodeStore (OrganisationsID, StatusID, CSCategory, CSName, CSVersion, CSDescription, CSCodeString, Created, CreatedBy)
    VALUES (@Sys, @Active, 'Table', '$name', $ver, $(& $q $desc), @Code, GETDATE(), 'install-shared');
EXEC $Schema.CodeStore_InstallTable '$name';
"@
  Invoke-Sql $sql "$($file.BaseName).sql"
}
"== $Schema : modules"
foreach ($file in Get-ChildItem (Join-Path $here 'modules') -Filter *.sql | Sort-Object Name) {
  Invoke-Sql (Expand (Get-Content $file.FullName -Raw)) $file.Name
}

# the library's owner (System setting Library / Owner = its company code)
if (-not $LibraryOwner) { $LibraryOwner = @{ ACE = 'ACEADMIN'; CFG = 'CFGCLUB' }[$Schema] }
if ($LibraryOwner) {
  Invoke-Sql @"
SET NOCOUNT ON;
DECLARE @Sys nvarchar(20) = $Schema.GETOrganisationID('GETID', '/System');
IF $Schema.GETOrganisationID('GETID', '$LibraryOwner') IS NULL RAISERROR('Library owner $LibraryOwner not found in $Schema.', 16, 1);
ELSE IF EXISTS (SELECT 1 FROM $Schema.Keywords WHERE OrganisationsID = @Sys AND kCategoryName = 'Library' AND kName = 'Owner')
    UPDATE $Schema.Keywords SET kDescription = '$LibraryOwner', Modified = GETDATE(), ModifiedBy = 'install-shared'
    WHERE  OrganisationsID = @Sys AND kCategoryName = 'Library' AND kName = 'Owner' AND kDescription <> '$LibraryOwner';
ELSE
    INSERT INTO $Schema.Keywords (OrganisationsID, StatusID, kFieldName, kCategoryName, kName, kDescription, kOrder, Created, CreatedBy)
    VALUES (@Sys, $Schema.GETKeywordID('GETID', '/System', 'RecordState', 'Active'), 'Playbooks', 'Library', 'Owner', '$LibraryOwner', 1, GETDATE(), 'install-shared');
"@ 'library_owner.sql'
}
Remove-Item $tmp -Recurse -Force
"Done: shared playbook engine installed in $Schema."
