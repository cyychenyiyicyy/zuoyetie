param([Parameter(Mandatory)][string]$Version, [Parameter(Mandatory)][string]$BuildName)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$art = Join-Path $root 'build/installer-art'
$dist = Join-Path $root 'build/distribution'
$release = Join-Path $root 'build/windows/x64/runner/Release'
New-Item -Path $dist,$art -ItemType Directory -Force | Out-Null
if ($Version -notmatch '^\d+\.\d+\.\d+$' -or $BuildName -notmatch '^[0-9.-]+$') { throw 'Invalid build name' }

# Carry the release CRT beside the Flutter runner on clean classroom machines.
$vswhere = Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
$runtime = Get-ChildItem -Path (Join-Path $vs 'VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT') -Directory |
    Sort-Object FullName -Descending | Select-Object -First 1
if (!$runtime) { throw 'No release CRT found' }
Get-ChildItem -LiteralPath $runtime.FullName -Filter '*.dll' | Copy-Item -Destination $release
if (!(Test-Path (Join-Path $release 'msvcp140.dll'))) { throw 'Missing Visual C++ runtime' }

Add-Type -AssemblyName System.Drawing
$mark = [Drawing.Image]::FromFile((Join-Path $root 'assets/icons/icon512.png'))
function New-WizardArtwork([string]$FileName,[int]$CanvasWidth,[int]$CanvasHeight) {
  $bmp = [Drawing.Bitmap]::new($CanvasWidth,$CanvasHeight,[Drawing.Imaging.PixelFormat]::Format24bppRgb)
  $g = [Drawing.Graphics]::FromImage($bmp)
  $mint = [Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml('#C4EBD5'))
  $green = [Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml('#007649'))
  $muted = [Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml('#90D0B0'))
  try {
    $g.SmoothingMode = 'AntiAlias'
    $g.InterpolationMode = 'HighQualityBicubic'
    $g.Clear([Drawing.ColorTranslator]::FromHtml('#E4F7EE'))
    if ($FileName -eq 'mark') {
      $g.Clear([Drawing.Color]::White)
      $g.DrawImage($mark,0,0,$CanvasWidth,$CanvasHeight)
    } elseif ($FileName -eq 'side') {
      $g.FillEllipse($mint,-240,470,600,600)
      $g.FillEllipse($green,70,590,480,480)
      $g.DrawImage($mark,62,146,204,204)
    } else {
      $g.FillEllipse($mint,-80,-134,520,520)
      $g.FillEllipse($mint,1000,60,420,420)
      $g.DrawImage($mark,116,31,178,178)
      foreach($x in 530,738,946) {
        $offset = if ($x -eq 738) {24} else {50}
        $g.FillRectangle([Drawing.Brushes]::White,$x,$offset,180,145)
        $g.FillEllipse($green,($x+20),($offset+20),26,26)
        $g.FillRectangle($green,($x+58),($offset+27),77,10)
        $g.FillRectangle($muted,($x+20),($offset+70),130,8)
        $g.FillRectangle($muted,($x+20),($offset+96),90,8)
      }
    }
    $bmp.Save((Join-Path $art "$FileName.bmp"),[Drawing.Imaging.ImageFormat]::Bmp)
  } finally {
    $mint.Dispose(); $green.Dispose(); $muted.Dispose(); $g.Dispose(); $bmp.Dispose()
  }
}
try {
  New-WizardArtwork 'hero' 1200 240
  New-WizardArtwork 'mark' 112 112
  New-WizardArtwork 'side' 328 628
} finally { $mark.Dispose() }

$iscc = Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'Inno Setup 6/ISCC.exe'
if (!(Test-Path -LiteralPath $iscc)) {
  if (!$env:GITHUB_ACTIONS) { throw 'Inno Setup 6 is required' }
  choco install innosetup --version=6.4.3 -y --no-progress --allow-downgrade
  if ($LASTEXITCODE -ne 0) { throw 'Inno Setup installation failed' }
}
& $iscc "/DProductVersion=$Version" "/DBuildName=$BuildName" (Join-Path $PSScriptRoot 'zuoyetie.iss')
if ($LASTEXITCODE -ne 0) { throw 'ISCC failed' }
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = Join-Path $dist "Zuoyetie-$BuildName-windows-x64.zip"
if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip }
[IO.Compression.ZipFile]::CreateFromDirectory($release,$zip)
$sha = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
"$sha  $(Split-Path -Leaf $zip)" | Set-Content -LiteralPath "$zip.sha256" -Encoding ascii
$package = Get-Item -LiteralPath (Join-Path $dist "Zuoyetie-$BuildName-Setup-x64.exe")
$digest = (Get-FileHash -LiteralPath $package.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
"$digest  $($package.Name)" | Set-Content -LiteralPath "$($package.FullName).sha256" -Encoding ascii
