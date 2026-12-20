$env:PSModulePath = Join-Path $PSHOME 'Modules'
Import-Module Microsoft.PowerShell.Utility,Microsoft.PowerShell.Management
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false } catch {}
$dir = [IO.Path]::GetFullPath($env:ZUOYETIE_APP_DIR)
$base = Split-Path -Parent $dir
$prev = "$dir.prev"
$stage = Join-Path $base ('.zyt-' + [guid]::NewGuid().ToString('N'))
$health = "$stage.healthy"
$status = Join-Path $env:APPDATA 'zuoyetie\update-status'
$utf = New-Object System.Text.UTF8Encoding $false
function Write-UpdateStatus([string]$Message) {
  $parentDir = Split-Path -Parent $status
  if ($parentDir -and !(Test-Path -LiteralPath $parentDir)) {
    [IO.Directory]::CreateDirectory($parentDir) | Out-Null
  }
  [IO.File]::WriteAllText($status, $Message, $utf)
}
function Write-Ready([string]$Line) {
  if ($env:ZUOYETIE_READY_FILE) {
    $tmp = "$env:ZUOYETIE_READY_FILE.tmp"
    [IO.File]::WriteAllText($tmp, "$Line`n", $utf)
    if (Test-Path -LiteralPath $env:ZUOYETIE_READY_FILE) {
      [IO.File]::Delete($env:ZUOYETIE_READY_FILE)
    }
    [IO.File]::Move($tmp, $env:ZUOYETIE_READY_FILE)
  } else {
    [Console]::WriteLine($Line)
  }
}
function Test-UpdateBundle([string]$Folder) {
  foreach ($item in 'zuoyetie.exe','flutter_windows.dll','msvcp140.dll','data\app.so','data\icudtl.dat','data\flutter_assets\AssetManifest.bin') {
    $file = Join-Path $Folder $item
    if (!(Test-Path -LiteralPath $file -PathType Leaf) -or (Get-Item -LiteralPath $file).Length -eq 0) {return $false}
  }
  return $true
}
$swapped = $false
$ready = $false
$lock = $null
try {
  $parentProcess = Get-Process -Id ([int]$env:ZUOYETIE_PARENT)
  $lock = [IO.File]::Open("$dir.update-lock",'OpenOrCreate','ReadWrite','None')
  if ($env:ZUOYETIE_ROLLBACK -eq '1' -and (Test-UpdateBundle $prev) -and
      (Test-Path -LiteralPath "$prev\.version") -and [IO.File]::ReadAllText("$prev\.version") -eq $env:ZUOYETIE_TARGET) {
    Copy-Item -LiteralPath $prev -Destination $stage -Recurse
  } else {
    $package = $env:ZUOYETIE_PACKAGE
    if (!$package.EndsWith('.zip') -or (Get-FileHash -LiteralPath $package -Algorithm SHA256).Hash -ne $env:ZUOYETIE_SHA256) {
      throw 'Invalid Windows ZIP or SHA-256'
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($package,$stage)
  }
  if (!(Test-UpdateBundle $stage)) { throw 'Incomplete Flutter Windows bundle' }
  if (!(Test-UpdateBundle $dir)) { throw 'Current Windows app directory is incomplete; please reinstall via setup or install.ps1' }
  [IO.File]::WriteAllText("$stage\.version",$env:ZUOYETIE_TARGET)
  [IO.File]::WriteAllText("$dir\.version",$env:ZUOYETIE_CURRENT)
  Get-ChildItem -LiteralPath $dir -Filter 'unins*' -File | Copy-Item -Destination $stage
  Write-Ready 'READY'
  $ready = $true
  if (!$parentProcess.WaitForExit(90000)) { throw 'Timed out waiting for previous instance' }
  if (Test-Path -LiteralPath $prev) { [IO.Directory]::Move($prev,"$stage.obsolete") }
  [IO.Directory]::Move($dir,$prev)
  $swapped = $true
  [IO.Directory]::Move($stage,$dir)
  $env:ZUOYETIE_HEALTH = $health
  $env:ZUOYETIE_EXPECTED_VERSION = $env:ZUOYETIE_TARGET
  $child = Start-Process -FilePath "$dir\zuoyetie.exe" -WorkingDirectory $dir -PassThru
  for ($i=0; $i -lt 180; $i++) {
    if ($child.HasExited) { throw 'New version exited before board was ready' }
    if (Test-Path -LiteralPath $health) {
      Write-UpdateStatus "Updated $env:ZUOYETIE_TARGET"
      try { if ([IO.Directory]::Exists("$stage.obsolete")) { [IO.Directory]::Delete("$stage.obsolete",$true) } } catch {}
      exit 0
    }
    Start-Sleep -Milliseconds 500
  }
  $child.Kill()
  $child.WaitForExit()
  throw 'No board health signal after 90 seconds'
} catch {
  $reason = $_.Exception.Message
  if ($swapped) {
    if (Test-Path -LiteralPath $dir) { [IO.Directory]::Move($dir,"$stage.failed") }
    [IO.Directory]::Move($prev,$dir)
    try { if ([IO.Directory]::Exists("$stage.failed")) { [IO.Directory]::Delete("$stage.failed",$true) } } catch {}
  }
  $env:ZUOYETIE_HEALTH = ''
  $env:ZUOYETIE_RECOVERED = $env:ZUOYETIE_TARGET
  try {
    if ($swapped) {
      Write-UpdateStatus "Rolled back $env:ZUOYETIE_TARGET - $reason"
    } else {
      Write-UpdateStatus "Failed $env:ZUOYETIE_TARGET - $reason"
    }
  } catch {}
  if ($ready -and $parentProcess -and $parentProcess.HasExited) {
    Start-Process -FilePath "$dir\zuoyetie.exe" -WorkingDirectory $dir
  } else { Write-Ready "ERROR $reason" }
  if ($swapped) {exit 3}
  exit 1
} finally {
  if ($lock) { $lock.Dispose() }
  if ([IO.Directory]::Exists($stage)) { try { [IO.Directory]::Delete($stage,$true) } catch {} }
  if ([IO.File]::Exists($health)) { try { [IO.File]::Delete($health) } catch {} }
  if ($ready -and $env:ZUOYETIE_SELF_DIR -and [IO.Directory]::Exists($env:ZUOYETIE_SELF_DIR)) {
    try { [IO.Directory]::Delete($env:ZUOYETIE_SELF_DIR,$true) } catch {}
  }
}
