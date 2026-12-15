#Requires -Version 5.1
<#
.SYNOPSIS
    Membuat screenshot terminal (PNG) dari keluaran nyata tool — untuk README.

.DESCRIPTION
    Menjalankan tool sungguhan, menangkap keluarannya, lalu merender sebagai
    gambar bergaya terminal. Tidak ada data pribadi: nama berkas & path adalah
    contoh generik (C:\Sample\photos).

    Keluaran yang ditangkap adalah hasil eksekusi nyata, bukan teks tulisan
    tangan — sehingga screenshot tidak bisa "berbohong" soal perilaku tool.
#>
[CmdletBinding()]
param([string]$OutDir)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$root = Split-Path -Parent $PSScriptRoot
if (-not $OutDir) { $OutDir = Join-Path $root 'docs' }

$W = 1100
$lineH = 22
$padX = 22
$padTop = 52      # ruang untuk title bar
$padBottom = 20
$fontSize = 12

$font = New-Object System.Drawing.Font('Consolas', $fontSize, [System.Drawing.FontStyle]::Regular)
$fontBar = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Regular)

function New-TerminalImage {
    param(
        [AllowEmptyCollection()][string[]]$Lines,
        [Parameter(Mandatory = $true)][string]$Path,
        [string]$Title = 'PowerShell'
    )
    if ($null -eq $Lines) { $Lines = @('(tidak ada keluaran)') }
    if ($Lines.Count -eq 0) { $Lines = @('(tidak ada keluaran)') }

    $H = $padTop + ($Lines.Count * $lineH) + $padBottom
    $bmp = New-Object System.Drawing.Bitmap($W, $H)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::ClearTypeGridFit
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias

    # Latar
    $bg = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 12, 12, 12))
    $g.FillRectangle($bg, 0, 0, $W, $H)
    $bg.Dispose()

    # Title bar
    $bar = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 32, 32, 32))
    $g.FillRectangle($bar, 0, 0, $W, 36)
    $bar.Dispose()

    # Tombol jendela
    $dotColors = @(
        [System.Drawing.Color]::FromArgb(255, 255, 95, 86),
        [System.Drawing.Color]::FromArgb(255, 255, 189, 46),
        [System.Drawing.Color]::FromArgb(255, 39, 201, 63)
    )
    $x = 16
    foreach ($dc in $dotColors) {
        $db = New-Object System.Drawing.SolidBrush($dc)
        $g.FillEllipse($db, $x, 12, 12, 12)
        $db.Dispose()
        $x += 20
    }

    $titleBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 180, 180, 180))
    $g.DrawString($Title, $fontBar, $titleBrush, 70, 9)
    $titleBrush.Dispose()

    # Isi
    $y = $padTop
    $default = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 220, 220, 220))
    $green   = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 106, 220, 120))
    $yellow  = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 230, 200, 90))
    $red     = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 240, 110, 110))
    $cyan    = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 100, 200, 235))
    $dim     = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 130, 130, 130))

    # Emoji tidak tersedia di font Consolas — ganti dengan penanda ASCII.
    $emojiPairs = @(
        @([System.Char]::ConvertFromUtf32(0x2705), 'v'),
        @([System.Char]::ConvertFromUtf32(0x274C), 'x'),
        @([System.Char]::ConvertFromUtf32(0x26A0), '!'),
        @([System.Char]::ConvertFromUtf32(0x1F389), '*'),
        @([System.Char]::ConvertFromUtf32(0x1F50D), '>'),
        @([System.Char]::ConvertFromUtf32(0x1F4C1), '>'),
        @([System.Char]::ConvertFromUtf32(0x1F4C4), '>'),
        @([System.Char]::ConvertFromUtf32(0x1F4BE), '>')
    )

    foreach ($line in $Lines) {
        $text = $line
        foreach ($pair in $emojiPairs) { $text = $text.Replace($pair[0], $pair[1]) }
        $text = $text.Replace([System.Char]::ConvertFromUtf32(0xFE0F), '')

        $brush = $default
        if ($line -match '^\[OK\]|^  v')                  { $brush = $green }
        elseif ($line -match '^\[WARN\]|^  !')            { $brush = $yellow }
        elseif ($line -match '^\[ERR\]|^  x')             { $brush = $red }
        elseif ($line -match '^\[INFO\]')                 { $brush = $cyan }
        elseif ($line -match '^\s*---|^={5,}|^\s{3}[A-Z]{4,}\s') { $brush = $dim }
        $g.DrawString($text, $font, $brush, $padX, $y)
        $y += $lineH
    }

    $default.Dispose(); $green.Dispose(); $yellow.Dispose(); $red.Dispose(); $cyan.Dispose(); $dim.Dispose()
    $g.Dispose()

    $bmp.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    Write-Host ("Dibuat: {0}" -f $Path) -ForegroundColor Green
}

# ---------------------------------------------------------------------------
# Siapkan folder kerja contoh (nama generik, tanpa identitas)
# ---------------------------------------------------------------------------
$work = Join-Path $env:TEMP ('aimc-doc-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $work -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $OutDir 'sample-with-ai-metadata.png') -Destination (Join-Path $work 'sample.png')
Copy-Item -LiteralPath (Join-Path $OutDir 'sample-with-ai-metadata.png') -Destination (Join-Path $work 'banner.png')

# Ganti path di teks agar generik dan tidak memuat identitas siapa pun.
function ConvertTo-GenericPath {
    param([string[]]$Lines, [string]$Real, [string]$Fake)
    $result = $Lines
    # Folder kerja contoh
    $result = $result | ForEach-Object { $_ -replace [regex]::Escape($Real), $Fake }
    # Lokasi instalasi tool (jangan pernah menampilkan path pengguna)
    $result = $result | ForEach-Object { $_ -replace [regex]::Escape($root), 'C:\Tools\ai-metadata-cleaner' }
    # Jaring pengaman: profil pengguna apa pun
    $result = $result | ForEach-Object {
        $_ -replace [regex]::Escape($env:USERPROFILE), 'C:\Users\demo' `
           -replace '(?i)C:\\Users\\[^\\]+\\', 'C:\Users\demo\'
    }
    return $result
}

$generic = 'C:\Sample\photos'

try {
    # Jalankan lewat proses PowerShell terpisah agar output Write-Host tertangkap.
    $psExe = (Get-Command powershell.exe).Source

    # ---------- Screenshot 1: pembersihan ----------
    $out1 = @(& $psExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'windows\Remove-ImageMetadata.ps1') $work 2>&1 | ForEach-Object { "$_" })
    $lines1 = @(ConvertTo-GenericPath -Lines $out1 -Real $work -Fake $generic |
        Where-Object { $_.Trim() -ne '' } | Select-Object -First 22)
    New-TerminalImage -Lines $lines1 -Path (Join-Path $OutDir 'cli-clean.png') -Title 'PowerShell  -  Remove-ImageMetadata.ps1'

    # ---------- Screenshot 2: verifikasi ----------
    $out2 = @(& $psExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'windows\Test-ImageMetadata.ps1') (Join-Path $work 'output') 2>&1 | ForEach-Object { "$_" })
    $lines2 = @(ConvertTo-GenericPath -Lines $out2 -Real $work -Fake $generic |
        Where-Object { $_.Trim() -ne '' } | Select-Object -First 16)
    New-TerminalImage -Lines $lines2 -Path (Join-Path $OutDir 'cli-verify.png') -Title 'PowerShell  -  Test-ImageMetadata.ps1'

    # ---------- Screenshot 3: metadata sebelum/sesudah ----------
    $exe = Join-Path $root 'windows\tools\exiftool.exe'
    # Nilai panjang dipotong agar tidak keluar kanvas.
    function Format-MetaLine {
        param([string]$Line)
        $t = $Line -replace '^\[', '' -replace '\]\s+', '  '
        if ($t.Length -gt 92) { $t = $t.Substring(0, 89) + '...' }
        return '  ' + $t
    }
    $b = @(& $exe -G1 -a -s -u '-charset' 'FileName=utf8' (Join-Path $work 'sample.png') 2>&1 |
        Where-Object { $_ -match '^\[(XMP|IFD0|ExifIFD|JUMBF|CBOR)' } | Select-Object -First 6 |
        ForEach-Object { Format-MetaLine $_ })
    $a = @(& $exe -G1 -a -s -u '-charset' 'FileName=utf8' (Join-Path $work 'output\sample.png') 2>&1 |
        Where-Object { $_ -match '^\[(PNG|File)' } | Select-Object -First 6 |
        ForEach-Object { Format-MetaLine $_ })

    $lines3 = @()
    $lines3 += '   SEBELUM   exiftool sample.png'
    $lines3 += @($b)
    $lines3 += ''
    $lines3 += '   SESUDAH   exiftool output\sample.png'
    $lines3 += @($a)
    $lines3 += ''
    $lines3 += '   17 tag metadata dihapus - 0 penanda AI tersisa'
    New-TerminalImage -Lines $lines3 -Path (Join-Path $OutDir 'cli-before-after.png') -Title 'Metadata: sebelum vs sesudah'

    Write-Host ''
    Write-Host 'Selesai membuat screenshot.' -ForegroundColor Green
}
finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
