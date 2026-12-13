$ErrorActionPreference = 'Stop'
$package = $env:ZUOYETIE_PACKAGE
if (!(Test-Path -LiteralPath $package -PathType Leaf)) { throw 'Missing installer' }
$owner = Get-Process -Id ([int]$env:ZUOYETIE_PARENT)
[Console]::WriteLine('READY')
if (!$owner.WaitForExit(90000)) { exit 2 }
Start-Process -FilePath $package -WorkingDirectory (Split-Path -Parent $package)
