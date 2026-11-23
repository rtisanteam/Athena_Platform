<#
.SYNOPSIS
  Publishes the portal to the local run folder used by start-portal.ps1 (default %USERPROFILE%\CFGC\Portal).

.DESCRIPTION
  Run it after a release is merged into main. It stops a running copy first, publishes, then starts it again.
  Uploaded documents (App_Data) in the run folder are kept.
#>
param(
  [string]$Folder = (Join-Path $env:USERPROFILE 'CFGC\Portal'),
  [int]$Port      = 5232,
  [string]$EngineSchema,                 # the restructure: run against the new engine's schema (e.g. CFGC); empty = as before
  [switch]$NoWorker                      # leave the task queue to the main portal (a second portal must not run it too)
)
$ErrorActionPreference = 'Stop'
$project = Join-Path $PSScriptRoot '..\CFGC.Portal\CFGC.Portal.csproj'

# stop the running copy: one started from this folder, or the dotnet process serving the port (a copy started
# another way, e.g. from an older script with a relative path, is not recognised by its command line)
$ids = @(Get-CimInstance Win32_Process -Filter "Name = 'dotnet.exe'" |
         Where-Object { $_.CommandLine -like "*$Folder*CFGC.Portal.dll*" } | ForEach-Object { $_.ProcessId })
$ids += @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue | ForEach-Object { $_.OwningProcess } |
          Where-Object { (Get-Process -Id $_ -ErrorAction SilentlyContinue).ProcessName -eq 'dotnet' })
foreach ($id in ($ids | Sort-Object -Unique)) {
  "Stopping the running portal (process $id)."
  Stop-Process -Id $id -Force
}
if ($ids) { Start-Sleep -Seconds 2 }       # let Windows release the files

dotnet publish $project -c Release -o $Folder --nologo -v q
if ($LASTEXITCODE -ne 0) { throw 'Publish failed.' }

& (Join-Path $PSScriptRoot 'start-portal.ps1') -Folder $Folder -Port $Port -EngineSchema $EngineSchema -NoWorker:$NoWorker
