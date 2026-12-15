#Requires -Version 5.1
<#
.SYNOPSIS
    Membuat gambar komparasi berdampingan (sebelum/sesudah) untuk README.
#>
[CmdletBinding()]
param([string]$OutDir)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$root = Split-Path -Parent $PSScriptRoot
if (-not $OutDir) { $OutDir = Join-Path $root 'docs' }

$before = Join-Path $OutDir 'sample-with-ai-metadata.png'
$after  = Join-Path $OutDir 'sample-cleaned.png'
$out    = Join-Path $OutDir 'sample-comparison.png'

$imgB = [System.Drawing.Image]::FromFile($before)
$imgA = [System.Drawing.Image]::FromFile($after)

$gap = 24
$labelH = 44
$W = $imgB.Width + $imgA.Width + ($gap * 3)
$H = [Math]::Max($imgB.Height, $imgA.Height) + $labelH + ($gap * 2)

$bmp = New-Object System.Drawing.Bitmap($W, $H)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::ClearTypeGridFit

$bg = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 16, 18, 28))
$g.FillRectangle($bg, 0, 0, $W, $H)
$bg.Dispose()

$font = New-Object System.Drawing.Font('Segoe UI', 15, [System.Drawing.FontStyle]::Bold)
$red   = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 240, 110, 110))
$green = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 106, 220, 120))

$x1 = $gap
$x2 = $gap * 2 + $imgB.Width
$yImg = $gap + $labelH

$g.DrawString('SEBELUM  -  17 tag metadata AI', $font, $red, $x1, $gap)
$g.DrawString('SESUDAH  -  0 penanda AI', $font, $green, $x2, $gap)

$g.DrawImage($imgB, $x1, $yImg, $imgB.Width, $imgB.Height)
$g.DrawImage($imgA, $x2, $yImg, $imgA.Width, $imgA.Height)

$font.Dispose(); $red.Dispose(); $green.Dispose(); $g.Dispose()
$bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose(); $imgB.Dispose(); $imgA.Dispose()

Write-Host ("Dibuat: {0}" -f $out) -ForegroundColor Green
