$ErrorActionPreference = 'Stop'
$package = $env:ZUOYETIE_PACKAGE
if (!(Test-Path -LiteralPath $package -PathType Leaf)) { throw 'Missing installer' }
$owner = Get-Process -Id ([int]$env:ZUOYETIE_PARENT)
[Console]::WriteLine('READY')
if (!$owner.WaitForExit(90000)) { exit 2 }

$appDir = $env:ZUOYETIE_APP_DIR
$isZip = $package.ToLowerInvariant().EndsWith('.zip')
if ($isZip -and $appDir -and (Test-Path -LiteralPath $appDir -PathType Container)) {
  try {
    $parent = Split-Path -Parent $appDir
    $stage = Join-Path $parent ('.zuoyetie-next-' + $PID)
    $prev = Join-Path $parent 'zuoyetie.prev'
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
    Expand-Archive -LiteralPath $package -DestinationPath $stage -Force
    $subDirs = Get-ChildItem -LiteralPath $stage -Directory
    $srcRoot = if ($subDirs.Count -eq 1 -and !(Test-Path -LiteralPath (Join-Path $stage 'zuoyetie.exe'))) { $subDirs[0].FullName } else { $stage }
    if (Test-Path -LiteralPath $prev) { Remove-Item -LiteralPath $prev -Recurse -Force }
    Move-Item -LiteralPath $appDir -Destination $prev -Force
    Move-Item -LiteralPath $srcRoot -Destination $appDir -Force
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
    $exe = Join-Path $appDir 'zuoyetie.exe'
    if (Test-Path -LiteralPath $exe) {
      Start-Process -FilePath $exe -WorkingDirectory $appDir
      exit 0
    }
  } catch {
    if ((Test-Path -LiteralPath $prev) -and !(Test-Path -LiteralPath $appDir)) {
      Move-Item -LiteralPath $prev -Destination $appDir -Force
    }
    throw
  }
}

Start-Process -FilePath $package -WorkingDirectory (Split-Path -Parent $package)
