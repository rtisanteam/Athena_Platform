<#
.SYNOPSIS
  Publishes the portal to the local run folder used by start-portal.ps1 (default %LOCALAPPDATA%\AthenaCE\Portal).

.DESCRIPTION
  Run it after a release is merged into main. It stops a running copy first, publishes, then starts it again.
  Uploaded documents (App_Data) in the run folder are kept.
#>
param(
  [string]$Folder = (Join-Path $env:LOCALAPPDATA 'AthenaCE\Portal'),
  [int]$Port      = 5222
)
$ErrorActionPreference = 'Stop'
$project = Join-Path $PSScriptRoot '..\AthenaCE.Portal\AthenaCE.Portal.csproj'

# stop the running copy (only the one started from this folder)
Get-CimInstance Win32_Process -Filter "Name = 'dotnet.exe'" |
  Where-Object { $_.CommandLine -like "*$Folder*AthenaCE.Portal.dll*" } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force }

dotnet publish $project -c Release -o $Folder --nologo -v q
if ($LASTEXITCODE -ne 0) { throw 'Publish failed.' }

& (Join-Path $PSScriptRoot 'start-portal.ps1') -Folder $Folder -Port $Port
