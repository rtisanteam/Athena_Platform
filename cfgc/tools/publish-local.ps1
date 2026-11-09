<#
.SYNOPSIS
  Publishes the portal to the local run folder used by start-portal.ps1 (default %USERPROFILE%\CFGC\Portal).

.DESCRIPTION
  Run it after a release is merged into main. It stops a running copy first, publishes, then starts it again.
  Uploaded documents (App_Data) in the run folder are kept.
#>
param(
  [string]$Folder = (Join-Path $env:USERPROFILE 'CFGC\Portal'),
  [int]$Port      = 5232
)
$ErrorActionPreference = 'Stop'
$project = Join-Path $PSScriptRoot '..\CFGC.Portal\CFGC.Portal.csproj'

# stop the running copy (only the one started from this folder)
Get-CimInstance Win32_Process -Filter "Name = 'dotnet.exe'" |
  Where-Object { $_.CommandLine -like "*$Folder*CFGC.Portal.dll*" } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force }

dotnet publish $project -c Release -o $Folder --nologo -v q
if ($LASTEXITCODE -ne 0) { throw 'Publish failed.' }

& (Join-Path $PSScriptRoot 'start-portal.ps1') -Folder $Folder -Port $Port
