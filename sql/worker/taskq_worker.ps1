<#
.SYNOPSIS
  AthenaCE task queue worker: runs ACE.TaskQ_Manager once (up to -MaxTasks tasks or -MaxSeconds) and logs the result.

.DESCRIPTION
  Schedule it every minute with Windows Task Scheduler (SQL Server Express has no SQL Agent), e.g.

    schtasks /Create /TN "AthenaCE TaskQ worker" /SC MINUTE /MO 1 /RU "<service account>" ^
      /TR "powershell -NoProfile -ExecutionPolicy Bypass -File C:\path\to\sql\worker\taskq_worker.ps1"

  The password is taken from -Password or the ACE_SQL_PASSWORD environment variable of the account running the task.
  Premium clients have their own queue: schedule one worker per schema (-Schema ACE_RVER).
  Runs that overlap are safe: tasks are claimed with READPAST locking, so two workers never run the same task.
  Logs go to worker\logs\taskq_<yyyyMMdd>.log; only runs that did something (or failed) are logged.
#>
param(
  [string]$Server     = 'localhost\SQLEXPRESS',
  [string]$Database   = 'Rtisan_Live',
  [ValidatePattern('^[A-Za-z][A-Za-z0-9_]{1,30}$')]
  [string]$Schema     = 'ACE',                 # premium clients: one worker per schema, e.g. -Schema ACE_RVER
  [string]$User       = 'AppLogin_ACE',
  [string]$Password   = $env:ACE_SQL_PASSWORD,
  [int]$MaxTasks      = 50,
  [int]$MaxSeconds    = 50
)
$ErrorActionPreference = 'Stop'
if (-not $Password) { throw 'Set -Password or the ACE_SQL_PASSWORD environment variable.' }

$logDir = Join-Path $PSScriptRoot 'logs'
New-Item -ItemType Directory -Force $logDir | Out-Null
$log = Join-Path $logDir ("taskq_{0}_{1:yyyyMMdd}.log" -f $Schema, (Get-Date))

$env:SQLCMDPASSWORD = $Password
try {
  $worker = "$env:COMPUTERNAME / taskq_worker / $Schema"
  $out = & sqlcmd -S $Server -d $Database -U $User -C -b -W -h -1 -s '|' `
           -Q "SET NOCOUNT ON; EXEC [$Schema].TaskQ_Manager @inMaxTasks = $MaxTasks, @inMaxSeconds = $MaxSeconds, @inWorker = '$worker'" 2>&1
  $code = $LASTEXITCODE
  $line = ($out | Where-Object { $_ -and $_.Trim() }) -join ' '
  # Worker|TasksDone|TasksFailedOrRetrying|StillQueued|Seconds
  $parts = $line.Split('|')
  if ($code -ne 0 -or $parts.Count -lt 5 -or [int]$parts[1] -gt 0 -or [int]$parts[2] -gt 0) {
    Add-Content $log ("[{0:HH:mm:ss}] exit {1}: {2}" -f (Get-Date), $code, $line)
  }
  exit $code
}
finally { Remove-Item Env:SQLCMDPASSWORD -ErrorAction SilentlyContinue }

