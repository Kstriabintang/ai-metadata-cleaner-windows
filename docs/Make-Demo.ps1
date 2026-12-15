#Requires -Version 5.1
<#
.SYNOPSIS
    Membuat gambar contoh sintetis untuk dokumentasi (docs/).

.DESCRIPTION
    Menghasilkan gambar abstrak murni yang dibuat secara programatik — bukan
    foto siapa pun, tidak memuat data pribadi. Lalu menempelkan metadata AI
    palsu yang realistis agar dapat dipakai mendemokan pembersihan.

    Dipakai untuk membuat screenshot di README. Aman dijalankan ulang.

.PARAMETER OutDir
    Folder keluaran. Default: docs/ di akar repo.
#>
[CmdletBinding()]
param(
    [string]$OutDir
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $OutDir) { $OutDir = Join-Path $root 'docs' }
if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }

Add-Type -AssemblyName System.Drawing

$W = 800; $H = 600

# ---------------------------------------------------------------------------
# Gambar sintetis: gradien gelap + bentuk geometris + label SAMPLE
# ---------------------------------------------------------------------------
$bmp = New-Object System.Drawing.Bitmap($W, $H)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic

$rect = New-Object System.Drawing.Rectangle(0, 0, $W, $H)
$grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, [System.Drawing.Color]::FromArgb(255, 18, 22, 38), [System.Drawing.Color]::FromArgb(255, 42, 20, 60), 45.0)
$g.FillRectangle($grad, $rect)
$grad.Dispose()

# Lingkaran dekoratif
$circles = @(
    @{ X = 150; Y = 140; R = 110; C = [System.Drawing.Color]::FromArgb(90, 90, 200, 255) },
    @{ X = 640; Y = 180; R = 140; C = [System.Drawing.Color]::FromArgb(70, 220, 90, 180) },
    @{ X = 420; Y = 470; R = 160; C = [System.Drawing.Color]::FromArgb(60, 120, 255, 190) }
)
foreach ($c in $circles) {
    $brush = New-Object System.Drawing.SolidBrush($c.C)
    $g.FillEllipse($brush, ($c.X - $c.R), ($c.Y - $c.R), ($c.R * 2), ($c.R * 2))
    $brush.Dispose()
}

# Kotak bergaris
$pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(160, 255, 255, 255), 2)
$g.DrawRectangle($pen, 40, 40, ($W - 80), ($H - 80))
$pen.Dispose()

# Teks
$fontTitle = New-Object System.Drawing.Font('Segoe UI', 46, [System.Drawing.FontStyle]::Bold)
$fontSub   = New-Object System.Drawing.Font('Segoe UI', 18, [System.Drawing.FontStyle]::Regular)
$white = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
$soft  = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(220, 210, 220, 255))
$g.DrawString('SAMPLE IMAGE', $fontTitle, $white, 62, 250)
$g.DrawString('Gambar sintetis untuk demonstrasi - bukan foto siapa pun', $fontSub, $soft, 64, 325)
$g.DrawString('Dibuat oleh docs\Make-Demo.ps1', $fontSub, $soft, 64, 360)

$fontTitle.Dispose(); $fontSub.Dispose(); $white.Dispose(); $soft.Dispose()
$g.Dispose()

$beforePath = Join-Path $OutDir 'sample-with-ai-metadata.png'
$bmp.Save($beforePath, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Host ("Dibuat: {0}" -f $beforePath) -ForegroundColor Green

# ---------------------------------------------------------------------------
# Tempel metadata AI palsu (meniru keluaran generator AI)
# ---------------------------------------------------------------------------
. (Join-Path $root 'windows\lib\Common.ps1')
$exe = Assert-CleanerExifTool

$null = Invoke-CleanerExifTool -Arguments @(
    '-overwrite_original',
    '-XMP-dc:Creator=SAMPLE-DEMO',
    '-XMP-dc:Description=Generated with AI - demo sample image',
    '-XMP-xmp:CreatorTool=Demo Image Generator 1.0',
    '-XMP-iptcExt:DigitalSourceType=http://cv.iptc.org/newscodes/digitalsourcetype/trainedAlgorithmicMedia',
    '-EXIF:Software=Demo AI Image API',
    '-EXIF:UserComment=prompt: abstract gradient sample for documentation',
    '-EXIF:Artist=SAMPLE-DEMO',
    $beforePath
)
Write-Host 'Metadata AI demo ditambahkan.' -ForegroundColor Green

# ---------------------------------------------------------------------------
# Bersihkan salinannya
# ---------------------------------------------------------------------------
$afterPath = Join-Path $OutDir 'sample-cleaned.png'
$null = Invoke-CleanerExifTool -Arguments @('-all=', '-o', $afterPath, $beforePath)
Write-Host ("Dibuat: {0}" -f $afterPath) -ForegroundColor Green

# ---------------------------------------------------------------------------
# Laporan
# ---------------------------------------------------------------------------
$beforeMeta = & $exe -G1 -a -s -u "-charset" "FileName=utf8" $beforePath 2>&1
$afterMeta  = & $exe -G1 -a -s -u "-charset" "FileName=utf8" $afterPath 2>&1

Write-Host ''
Write-Host '--- SEBELUM ---'
$beforeMeta | Select-String -Pattern 'XMP|EXIF|IFD0' | ForEach-Object { $_.Line }
Write-Host ''
Write-Host '--- SESUDAH ---'
$afterMeta | Select-String -Pattern 'XMP|EXIF|IFD0' | ForEach-Object { $_.Line }
Write-Host ''
Write-Host 'Selesai.' -ForegroundColor Green
