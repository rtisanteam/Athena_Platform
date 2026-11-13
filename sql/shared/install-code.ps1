<#
.SYNOPSIS
  Stores a folder of procedures, views and functions in <Schema>.CodeStore and installs each into that schema.

.DESCRIPTION
  Each file holds one object, written for any schema with {[SchemaName]}, and starts with a header line:
      -- Code: <Procedure|View|Function>  <Name>  v<version>  <description>
  followed by a single CREATE OR ALTER statement (no GO). The code is stored in CodeStore (a new version is added, the
  same version is updated) and <Schema>.CodeStore_InstallCode creates it, replacing {[SchemaName]} with the schema.
  Files are installed in name order, so number them when one depends on another. Safe to run again.

      .\install-code.ps1 -Schema CFG -Folder ..\cfg\code
#>
param(
  [Parameter(Mandatory)][string]$Schema,
  [Parameter(Mandatory)][string]$Folder,
  [string]$Server   = 'localhost\SQLEXPRESS',
  [string]$Database = 'Rtisan_Live'
)
$ErrorActionPreference = 'Stop'
$tmp = Join-Path ([IO.Path]::GetTempPath()) "install-code-$Schema"
New-Item -ItemType Directory -Force $tmp | Out-Null
$utf8 = New-Object Text.UTF8Encoding $true

foreach ($file in Get-ChildItem $Folder -Filter *.sql | Sort-Object Name) {
  $text = [IO.File]::ReadAllText($file.FullName)
  if ($text -notmatch '(?m)^-- Code:\s+(Procedure|View|Function)\s+(\S+)\s+v([\d\.]+)\s+(.*)$') {
    throw "$($file.Name): no '-- Code: <Procedure|View|Function>  <Name>  v<version>  <description>' header."
  }
  $cat = $Matches[1]; $name = $Matches[2]; $ver = $Matches[3]; $desc = $Matches[4].Trim()
  if ($desc.Length -gt 100) { $desc = $desc.Substring(0, 100) }
  $start = $text.IndexOf('CREATE OR ALTER')
  if ($start -lt 0) { throw "$($file.Name): the code must be a CREATE OR ALTER statement." }
  if ($text -match '(?m)^\s*GO\s*$') { throw "$($file.Name): one statement per file, no GO." }
  $code = $text.Substring($start)
  $q = { param($s) "N'" + $s.Replace("'", "''") + "'" }
  $sql = @"
SET NOCOUNT ON;
DECLARE @Sys nvarchar(20) = $Schema.GETOrganisationID('GETID', '/System'),
        @Active nvarchar(20) = $Schema.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
        @Code nvarchar(max) = $(& $q $code);
IF EXISTS (SELECT 1 FROM $Schema.CodeStore WHERE OrganisationsID = @Sys AND CSCategory = '$cat' AND CSName = '$name' AND CSVersion = $ver)
    UPDATE $Schema.CodeStore SET CSCodeString = @Code, CSDescription = $(& $q $desc), Modified = GETDATE(), ModifiedBy = 'install-code'
    WHERE  OrganisationsID = @Sys AND CSCategory = '$cat' AND CSName = '$name' AND CSVersion = $ver AND CSCodeString <> @Code;
ELSE
    INSERT INTO $Schema.CodeStore (OrganisationsID, StatusID, CSCategory, CSName, CSVersion, CSDescription, CSCodeString, Created, CreatedBy)
    VALUES (@Sys, @Active, '$cat', '$name', $ver, $(& $q $desc), @Code, GETDATE(), 'install-code');
EXEC $Schema.CodeStore_InstallCode '$name', '$cat';
"@
  $f = Join-Path $tmp $file.Name
  [IO.File]::WriteAllText($f, $sql, $utf8)
  sqlcmd -S $Server -d $Database -E -C -b -f 65001 -i $f
  if ($LASTEXITCODE -ne 0) { throw "$($file.Name) failed for schema $Schema." }
}
Remove-Item $tmp -Recurse -Force
"Done: code from $Folder installed in $Schema."
