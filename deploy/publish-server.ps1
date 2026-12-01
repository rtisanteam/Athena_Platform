<#
.SYNOPSIS
  Builds a portal on this laptop and stages it on the server share, ready for the server to install.

.DESCRIPTION
  Publishes the portal (Release, self-contained for 64-bit Windows, so the server needs no .NET install) and copies it to
      <Runtime>\_staging\<Portal>      e.g. R:\Athena\Runtime\_staging\ACE
  with a version.txt saying which branch and commit it came from. It also refreshes the server scripts in
      <Runtime>\_tools
  Nothing running on the server is touched: the live copy (<Runtime>\<Portal>) is swapped in on the server by
  _tools\install-portal.ps1, which stops the portal's service, copies the staged files over, and starts it again.

      .\deploy\publish-server.ps1 -Portal ACE
      .\deploy\publish-server.ps1 -Portal ACE, CFG, QWS
  Then on the server, as administrator:  <Runtime>\_tools\install-portal.ps1 -Portal ACE
#>
param(
  [Parameter(Mandatory)][ValidateSet('ACE', 'CFG', 'QWS')][string[]]$Portal,
  [string]$Runtime = 'R:\Athena\Runtime'
)
$ErrorActionPreference = 'Stop'
$repo  = Split-Path $PSScriptRoot
$defs  = Import-PowerShellDataFile (Join-Path $PSScriptRoot 'portals.psd1')
if (-not (Test-Path $Runtime)) { throw "The server folder $Runtime is not reachable (is the R: drive connected?)." }

$branch = (git -C $repo rev-parse --abbrev-ref HEAD).Trim()
$commit = (git -C $repo rev-parse --short HEAD).Trim()
$dirty  = [bool](git -C $repo status --porcelain --untracked-files=no)
"Publishing from branch $branch, commit $commit$(if ($dirty) { ' (with uncommitted changes)' })."

# the server scripts travel with every publish, so the server always has the matching version
$tools = Join-Path $Runtime '_tools'
New-Item -ItemType Directory -Force $tools | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'portals.psd1') $tools -Force
Copy-Item (Join-Path $PSScriptRoot 'server\*.ps1') $tools -Force

foreach ($p in $Portal) {
  $d     = $defs[$p]
  $local = Join-Path $env:TEMP "rtisan-publish\$p"
  $stage = Join-Path $Runtime "_staging\$p"
  "`n== $p ($($d.Name)): building"
  if (Test-Path $local) { Remove-Item $local -Recurse -Force }
  dotnet publish (Join-Path $repo $d.Project) -c Release -r win-x64 --self-contained true -o $local --nologo -v q
  if ($LASTEXITCODE -ne 0) { throw "Publish of $p failed." }
  # development-only settings are not needed on the server
  Remove-Item (Join-Path $local 'appsettings.Development.json') -ErrorAction SilentlyContinue

  @"
Portal:    $p ($($d.Name))
Branch:    $branch
Commit:    $commit$(if ($dirty) { ' + uncommitted changes' })
Published: $(Get-Date -Format 'yyyy-MM-dd HH:mm') by $env:USERNAME on $env:COMPUTERNAME
"@ | Set-Content (Join-Path $local 'version.txt') -Encoding utf8

  "== $p : copying to $stage"
  New-Item -ItemType Directory -Force $stage | Out-Null
  robocopy $local $stage /MIR /NFL /NDL /NJH /NJS /NP /R:2 /W:2 | Out-Null
  if ($LASTEXITCODE -ge 8) { throw "Copying $p to $stage failed (robocopy code $LASTEXITCODE)." }
  $mb = [math]::Round(((Get-ChildItem $stage -Recurse -File | Measure-Object Length -Sum).Sum / 1MB), 0)
  "== $p : staged ($mb MB). On the server, as administrator:  powershell -ExecutionPolicy Bypass -File C:\AllData\Athena\Runtime\_tools\install-portal.ps1 -Portal $p"   # the server's own path (R: is the laptop's mapping)
}
