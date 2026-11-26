<#
.SYNOPSIS
  Installs (or refreshes) Help & support in a product schema: keywords and permissions, the two tables, the procedure
  and the views. The same module in every product.
.DESCRIPTION
  In order: 01_Support_keywords.sql, tables\*.sql (stored in <Schema>.CodeStore, created or extended by
  CodeStore_InstallTable), code\*.sql (via sql\shared\install-code.ps1). Windows sign-in (sqlcmd -E). Safe to run again;
  existing tickets are kept.
      .\build_support.ps1 -Schema ACE
      .\build_support.ps1 -Schema CFG -Server "tcp:192.168.4.3,50176"
      foreach ($s in 'ACE','CFG','QWS') { .\build_support.ps1 -Schema $s }
#>
param(
  [Parameter(Mandatory)][ValidateSet('ACE', 'CFG', 'QWS')][string]$Schema,
  [string]$Server   = 'localhost\SQLEXPRESS',
  [string]$Database = 'Rtisan_Live'
)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$tmp  = Join-Path ([IO.Path]::GetTempPath()) "build-support-$Schema"
New-Item -ItemType Directory -Force $tmp | Out-Null

function Invoke-SqlText([string]$Text, [string]$Label) {
  $f = Join-Path $tmp ($Label -replace '[^\w\.-]', '_')
  [IO.File]::WriteAllText($f, $Text, (New-Object Text.UTF8Encoding $false))
  "== $Label"
  sqlcmd -S $Server -d $Database -E -C -b -f 65001 -i $f
  if ($LASTEXITCODE -ne 0) { throw "$Label failed for $Schema." }
}
$q = { param($s) "N'" + $s.Replace("'", "''") + "'" }

Invoke-SqlText ((Get-Content (Join-Path $here '01_Support_keywords.sql') -Raw).Replace('{[SchemaName]}', $Schema)) 'keywords.sql'

foreach ($file in Get-ChildItem (Join-Path $here 'tables') -Filter *.sql | Sort-Object Name) {
  $text = Get-Content $file.FullName -Raw
  if ($text -notmatch '(?m)^-- Table:\s+(\S+)\s+v([\d\.]+)\s+(.*)$') { throw "$($file.Name): no '-- Table: <Name>  v<version>  <description>' header." }
  $name = $Matches[1]; $ver = $Matches[2]; $desc = $Matches[3].Trim()
  if ($desc.Length -gt 100) { $desc = $desc.Substring(0, 100) }
  $code = $text.Substring($text.IndexOf('CREATE TABLE'))
  if (($code -replace '(?m)--.*$', '') -match "'") { throw "$($file.Name): use backticks, not single quotes, in the definition." }
  Invoke-SqlText @"
SET NOCOUNT ON;
DECLARE @Sys nvarchar(20) = $Schema.GETOrganisationID('GETID', '/System'),
        @Active nvarchar(20) = $Schema.GETKeywordID('GETID', '/System', 'RecordState', 'Active'),
        @Code nvarchar(max) = $(& $q $code);
IF EXISTS (SELECT 1 FROM $Schema.CodeStore WHERE OrganisationsID = @Sys AND CSCategory = 'Table' AND CSName = '$name' AND CSVersion = $ver)
    UPDATE $Schema.CodeStore SET CSCodeString = @Code, CSDescription = $(& $q $desc), Modified = GETDATE(), ModifiedBy = 'build_support'
    WHERE  OrganisationsID = @Sys AND CSCategory = 'Table' AND CSName = '$name' AND CSVersion = $ver AND CSCodeString <> @Code;
ELSE
    INSERT INTO $Schema.CodeStore (OrganisationsID, StatusID, CSCategory, CSName, CSVersion, CSDescription, CSCodeString, Created, CreatedBy)
    VALUES (@Sys, @Active, 'Table', '$name', $ver, $(& $q $desc), @Code, GETDATE(), 'build_support');
EXEC $Schema.CodeStore_InstallTable '$name';
"@ "table_$name.sql"
}

& (Join-Path $here '..\install-code.ps1') -Schema $Schema -Folder (Join-Path $here 'code') -Server $Server -Database $Database
if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { throw "Code install failed for $Schema." }
Remove-Item $tmp -Recurse -Force
"Help & support installed in $Schema on $Server."
