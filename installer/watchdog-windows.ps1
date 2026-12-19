# Zuoyetie Windows Crash Watchdog (M20)
# Launches zuoyetie.exe in foreground and automatically recovers from mid-session crashes
# with a bounded sliding window (max 5 restarts per 10 minutes; exit code 0 never restarts).
param(
  [string]$ExePath = (Join-Path $PSScriptRoot 'zuoyetie.exe'),
  [string[]]$AppArgs = @()
)

$ErrorActionPreference = 'Stop'
if (!(Test-Path -LiteralPath $ExePath -PathType Leaf)) {
  Write-Error "Zuoyetie executable not found: $ExePath"
  exit 1
}

$maxRestarts = 5
$windowSeconds = 600
$crashTimestamps = New-Object System.Collections.Generic.List[datetime]

while ($true) {
  $startedAt = Get-Date
  $proc = Start-Process -FilePath $ExePath -ArgumentList $AppArgs -WorkingDirectory (Split-Path -Parent $ExePath) -PassThru
  $proc.WaitForExit()
  $code = $proc.ExitCode

  # Clean user exit or OS shutdown signals must never respawn
  if ($code -eq 0 -or $code -eq 143 -or $code -eq -1073741510) {
    exit $code
  }

  $now = Get-Date
  $elapsedSec = ($now - $startedAt).TotalSeconds
  # Keep only crash timestamps inside the 10-minute sliding window
  for ($i = $crashTimestamps.Count - 1; $i -ge 0; $i--) {
    if (($now - $crashTimestamps[$i]).TotalSeconds -ge $windowSeconds) {
      $crashTimestamps.RemoveAt($i)
    }
  }
  $crashTimestamps.Add($now)

  if ($elapsedSec -lt 10 -and $crashTimestamps.Count -ge 3) {
    Write-Error "Zuoyetie exited repeatedly during startup (code=$code). Stopping watchdog."
    exit $code
  }
  if ($crashTimestamps.Count -gt $maxRestarts) {
    Write-Error "Zuoyetie crashed more than $maxRestarts times in 10 minutes (code=$code). Stopping watchdog."
    exit $code
  }

  Start-Sleep -Seconds 2
}
