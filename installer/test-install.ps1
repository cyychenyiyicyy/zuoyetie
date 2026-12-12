$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted') {
  throw 'Only run the lifecycle test on disposable GitHub-hosted runners'
}
$root = Split-Path $PSScriptRoot -Parent
$setup = Get-Item (Join-Path $root 'build/distribution/*-Setup-x64.exe')
$install = Join-Path $env:RUNNER_TEMP 'Zuoyetie Install Test'
$argsList = @('/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART',"/DIR=`"$install`"")
function Invoke-SetupCheck([string]$Binary,[string[]]$Options) {
  $proc = Start-Process -FilePath $Binary -ArgumentList $Options -WindowStyle Hidden -Wait -PassThru
  if ($proc.ExitCode -ne 0) { throw "Installer process failed with exit $($proc.ExitCode)" }
}
$reg = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{482D90DD-2815-4CA4-AA6C-A42DCB69B298}_is1'
foreach ($round in 1,2) {
  Invoke-SetupCheck $setup.FullName $argsList
  foreach ($path in 'zuoyetie.exe','flutter_windows.dll','msvcp140.dll','data/app.so','unins000.exe') {
    if (!(Test-Path -LiteralPath (Join-Path $install $path))) { throw "Missing $path" }
  }
  if (!(Test-Path -LiteralPath $reg)) { throw 'Missing uninstall registration' }
  Write-Output "PASS Install round $round"
}
Invoke-SetupCheck (Join-Path $install 'unins000.exe') @('/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART')
if ((Test-Path -LiteralPath (Join-Path $install 'zuoyetie.exe')) -or (Test-Path -LiteralPath $reg)) {
  throw 'Uninstall left the runner or registration behind'
}
Write-Output 'PASS Standard user uninstall'
