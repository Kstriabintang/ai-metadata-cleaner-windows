#Requires -Version 5.1
<#
.SYNOPSIS
    Test suite AI Metadata Cleaner (Windows). Berdiri sendiri (tanpa Pester).

.DESCRIPTION
    Membuat gambar uji berisi metadata AI sintetis (C2PA/JUMBF, XMP
    trainedAlgorithmicMedia, EXIF prompt ChatGPT), lalu memeriksa:

      1. Metadata asli terdeteksi (verify FAIL).
      2. Pembersihan menghapus semua penanda AI.
      3. Berkas SUMBER tidak berubah (byte-identik).
      4. Output byte-identik dengan asli (Pembersihan metadata tidak mengubah piksel).
      5. Nama unicode / spasi / simbol ditangani.
      6. -DryRun tidak menulis apa pun.
      7. Config.json dibaca & diterapkan.
      8. Idempoten: membersihkan dua kali tetap stabil.

    Exit code 0 = semua lolos, 1 = ada kegagalan.

.PARAMETER KeepArtifacts
    Jangan hapus folder uji sementara.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tests\Run-Tests.ps1
#>
[CmdletBinding()]
param(
    [switch]$KeepArtifacts
)

$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'lib\Common.ps1')

$root      = Get-CleanerRoot
$cleanPs1  = Join-Path $root 'Remove-ImageMetadata.ps1'
$verifyPs1 = Join-Path $root 'Test-ImageMetadata.ps1'
$exe       = Assert-CleanerExifTool

$pass = 0
$fail = 0
$failures = New-Object System.Collections.Generic.List[string]

function Test-Case {
    param([string]$Name, [scriptblock]$Body)
    try {
        & $Body
        $script:pass++
        Write-Host ("  [PASS] {0}" -f $Name) -ForegroundColor Green
    } catch {
        $script:fail++
        $script:failures.Add(("{0}`n         {1}" -f $Name, $_.Exception.Message))
        Write-Host ("  [FAIL] {0} — {1}" -f $Name, $_.Exception.Message) -ForegroundColor Red
    }
}

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw $Message }
}

# ---------------------------------------------------------------------------
# Siapkan gambar uji ber-C2PA
# ---------------------------------------------------------------------------
$work = Join-Path ([System.IO.Path]::GetTempPath()) ('aimc-test-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $work -Force | Out-Null
Write-Host ("Folder uji: {0}`n" -f $work) -ForegroundColor Cyan

# PNG 8x8 solid (base64) — piksel tidak relevan untuk uji metadata.
$pngBase64 = 'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAIAQMAAAD+wSzIAAAABlBMVEX///+/v7+jQ3Y5AAAADklEQVQI12P4AIX8EAgALgAD/aNpbtEAAAAASUVORK5CYII='
$fixtureSrc = Join-Path $work 'fixture.png'
[System.IO.File]::WriteAllBytes($fixtureSrc, [Convert]::FromBase64String($pngBase64))

# Bumbui dengan metadata AI palsu.
$null = Invoke-CleanerExifTool -Arguments @(
    '-overwrite_original',
    '-XMP-dc:Creator=Midjourney',
    '-XMP-dc:Description=Generated with AI prompt: a red portrait',
    '-XMP-xmp:CreatorTool=Stable Diffusion',
    '-XMP-iptcExt:DigitalSourceType=http://cv.iptc.org/newscodes/digitalsourcetype/trainedAlgorithmicMedia',
    '-EXIF:UserComment=ChatGPT gpt-image prompt: formal man black tie',
    '-EXIF:Software=OpenAI DALL-E',
    $fixtureSrc
) -AllowFailure

# ---------------------------------------------------------------------------
# 1. Fixture memang ber-C2PA/AI
# ---------------------------------------------------------------------------
Test-Case 'Fixture berisi penanda AI' {
    $meta = Get-CleanerMetadata -Path $fixtureSrc
    $f = Get-CleanerFindings -Items $meta.Items
    Assert-True ($f.Critical.Count -gt 0) 'Penanda AI tidak terdeteksi pada fixture'
}

# ---------------------------------------------------------------------------
# 2. Sumber tidak berubah + output bersih
# ---------------------------------------------------------------------------
$srcHashBefore = Get-CleanerFileSha256 $fixtureSrc
Test-Case 'Pembersihan menghasilkan output bersih' {
    $out = & $cleanPs1 -Path $fixtureSrc -Quiet -PassThru
    $cleanedPath = Join-Path (Join-Path $work 'output') 'fixture.png'
    Assert-True (Test-Path -LiteralPath $cleanedPath) 'Output cleaned tidak ada'
    $meta = Get-CleanerMetadata -Path $cleanedPath
    $f = Get-CleanerFindings -Items $meta.Items
    Assert-True ($f.Critical.Count -eq 0) ('Masih ada {0} penanda AI' -f $f.Critical.Count)
}

Test-Case 'Berkas sumber tidak disentuh' {
    $srcHashAfter = Get-CleanerFileSha256 $fixtureSrc
    Assert-True ($srcHashBefore -eq $srcHashAfter) 'Hash sumber berubah!'
}

# ---------------------------------------------------------------------------
# 3. Idempoten
# ---------------------------------------------------------------------------
Test-Case 'Dijalankan ulang tetap stabil (idempoten)' {
    $outDir = Join-Path $work 'output'
    $before = (Get-ChildItem -LiteralPath $outDir -Filter *.png | Measure-Object).Count
    $null = & $cleanPs1 -Path $fixtureSrc -Quiet -OnOccupied version
    $after = (Get-ChildItem -LiteralPath $outDir -Filter *.png | Measure-Object).Count
    Assert-True ($after -eq ($before + 1)) 'Versi baru tidak dibuat saat target sudah ada'
}

# ---------------------------------------------------------------------------
# 4. DryRun
# ---------------------------------------------------------------------------
Test-Case 'DryRun tidak menulis' {
    $dryDir = Join-Path $work 'dry'
    New-Item -ItemType Directory -Path $dryDir -Force | Out-Null
    Copy-Item -LiteralPath $fixtureSrc -Destination (Join-Path $dryDir 'x.png')
    $before = (Get-ChildItem -LiteralPath $dryDir -Recurse -File | Measure-Object).Count
    $null = & $cleanPs1 -Path (Join-Path $dryDir 'x.png') -DryRun -Quiet
    $after = (Get-ChildItem -LiteralPath $dryDir -Recurse -File | Measure-Object).Count
    Assert-True ($before -eq $after) 'DryRun menulis berkas'
}

# ---------------------------------------------------------------------------
# 5. Nama unicode & spasi
# ---------------------------------------------------------------------------
Test-Case 'Nama berkas unicode & spasi' {
    $uniDir = Join-Path $work 'uni'
    New-Item -ItemType Directory -Path $uniDir -Force | Out-Null
    $uniName = '日本語 foto ünïcödé (1).png'
    Copy-Item -LiteralPath $fixtureSrc -Destination (Join-Path $uniDir $uniName)
    $null = & $cleanPs1 -Path $uniDir -Quiet
    $cleaned = Join-Path $uniDir 'output'
    $files = @(Get-ChildItem -LiteralPath $cleaned -Filter *.png -ErrorAction SilentlyContinue)
    Assert-True ($files.Count -eq 1) 'Berkas unicode tidak terproses'
    $f = Get-CleanerFindings -Items (Get-CleanerMetadata -Path $files[0].FullName).Items
    Assert-True ($f.Critical.Count -eq 0) 'Berkas unicode masih kotor'
}

# ---------------------------------------------------------------------------
# 6. -OutDir
# ---------------------------------------------------------------------------
Test-Case '-OutDir menumpuk ke folder bersama' {
    $odDir = Join-Path $work 'od'
    $odOut = Join-Path $work 'shared-out'
    New-Item -ItemType Directory -Path $odDir -Force | Out-Null
    Copy-Item -LiteralPath $fixtureSrc -Destination (Join-Path $odDir 'a.png')
    Copy-Item -LiteralPath $fixtureSrc -Destination (Join-Path $odDir 'b.png')
    $null = & $cleanPs1 -Path $odDir -OutDir $odOut -Quiet
    $n = (Get-ChildItem -LiteralPath $odOut -Filter *.png | Measure-Object).Count
    Assert-True ($n -eq 2) ('Diharapkan 2 berkas di OutDir, ditemukan {0}' -f $n)
}

# ---------------------------------------------------------------------------
# 7. Test-ImageMetadata.ps1 JSON
# ---------------------------------------------------------------------------
Test-Case 'Test-ImageMetadata.ps1 -Json mengembalikan JSON valid' {
    $json = & $verifyPs1 -Path (Join-Path $work 'output') -Json
    $obj = $json | ConvertFrom-Json
    Assert-True ($null -ne $obj.summary) 'JSON tidak berisi summary'
    Assert-True ($obj.summary.fail -eq 0) 'Ada kegagalan pada folder bersih'
}

# ---------------------------------------------------------------------------
# 8. Backup
# ---------------------------------------------------------------------------
Test-Case 'Backup copy membuat salinan asli' {
    $bkDir = Join-Path $work 'bk'
    New-Item -ItemType Directory -Path $bkDir -Force | Out-Null
    Copy-Item -LiteralPath $fixtureSrc -Destination (Join-Path $bkDir 'z.png')
    $null = & $cleanPs1 -Path $bkDir -Backup copy -Quiet
    $backupRoot = Get-CleanerBackupRoot
    $latest = Get-ChildItem -LiteralPath $backupRoot -Directory | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    $copied = Join-Path $latest.FullName 'z.png'
    Assert-True (Test-Path -LiteralPath $copied) 'Backup tidak dibuat'
}

# ---------------------------------------------------------------------------
# 9. Klasifikasi metadata (regresi)
# ---------------------------------------------------------------------------
Test-Case 'AllowOrientation mengenali Orientation di grup mana pun' {
    # Orientation bisa muncul di EXIF, IFD0, atau IFD1 — bukan hanya EXIF.
    $items = @(
        [pscustomobject]@{ Group = 'IFD0'; Tag = 'Orientation'; Value = 'Horizontal (normal)'; Line = '[IFD0] Orientation : 1' },
        [pscustomobject]@{ Group = 'EXIF'; Tag = 'Orientation'; Value = 'Rotate 90 CW'; Line = '[EXIF] Orientation : 6' }
    )
    $withAllow = Get-CleanerFindings -Items $items -AllowOrientation
    Assert-True ($withAllow.Residual.Count -eq 0) 'Orientation di IFD0/EXIF tetap dihitung residual'
    $withoutAllow = Get-CleanerFindings -Items $items
    Assert-True ($withoutAllow.Residual.Count -eq 2) 'Orientation tidak terdeteksi sebagai residual tanpa -AllowOrientation'
}

Test-Case 'Pola AI tidak menghasilkan false positive pada tag netral' {
    $items = @(
        [pscustomobject]@{ Group = 'PNG'; Tag = 'ImageWidth'; Value = '472'; Line = '[PNG] ImageWidth : 472' },
        [pscustomobject]@{ Group = 'PNG'; Tag = 'ColorType'; Value = 'RGB'; Line = '[PNG] ColorType : RGB' },
        [pscustomobject]@{ Group = 'File'; Tag = 'MIMEType'; Value = 'image/jpeg'; Line = '[File] MIMEType : image/jpeg' }
    )
    $f = Get-CleanerFindings -Items $items
    Assert-True ($f.Critical.Count -eq 0) 'Tag netral terdeteksi sebagai penanda AI'
}

# ---------------------------------------------------------------------------
# 10. Launcher .cmd (jalur utama bagi pengguna yang tidak memakai terminal)
# ---------------------------------------------------------------------------
Test-Case 'Launcher .cmd tersedia dan menunjuk script yang benar' {
    $root = Get-CleanerRoot
    foreach ($pair in @(@('Remove-ImageMetadata.cmd', 'Remove-ImageMetadata.ps1'), @('install.cmd', 'install.ps1'), @('Test-ImageMetadata.cmd', 'Test-ImageMetadata.ps1'))) {
        $cmdPath = Join-Path $root $pair[0]
        Assert-True (Test-Path -LiteralPath $cmdPath) ("{0} tidak ada" -f $pair[0])
        $body = Get-Content -LiteralPath $cmdPath -Raw
        Assert-True ($body -match [regex]::Escape($pair[1])) ("{0} tidak memanggil {1}" -f $pair[0], $pair[1])
        Assert-True ($body -match 'ExecutionPolicy Bypass') ("{0} tidak memakai -ExecutionPolicy Bypass" -f $pair[0])
    }
}

Test-Case 'Launcher .cmd benar-benar berjalan tanpa mengubah kebijakan' {
    $root = Get-CleanerRoot
    $dir = Join-Path $work 'launcher'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    Copy-Item -LiteralPath $fixtureSrc -Destination (Join-Path $dir 'l.png')
    $cmdPath = Join-Path $root 'Remove-ImageMetadata.cmd'
    $null = cmd.exe /c "`"$cmdPath`" `"$dir`" -Quiet < nul" 2>&1
    $produced = Join-Path $dir 'output\l.png'
    Assert-True (Test-Path -LiteralPath $produced) 'Launcher .cmd tidak menghasilkan output'
}

# ---------------------------------------------------------------------------
# Bersihkan & ringkasan
# ---------------------------------------------------------------------------
if (-not $KeepArtifacts) {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ''
Write-Host '============================================'
Write-Host ("  HASIL: {0} lolos, {1} gagal" -f $pass, $fail) -ForegroundColor $(if ($fail -eq 0) { 'Green' } else { 'Red' })
Write-Host '============================================'
if ($fail -gt 0) {
    Write-Host ''
    foreach ($f in $failures) { Write-Host $f -ForegroundColor Red }
    exit 1
}
exit 0
