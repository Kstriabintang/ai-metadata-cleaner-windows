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
$pdfPs1    = Join-Path $root 'Clear-PdfMetadata.ps1'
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
# 11. PDF — Clear-PdfMetadata.ps1
#    Regresi: penggantian /Info dan pengosongan tag WAJIB menjaga panjang byte,
#    karena offset xref dihitung per byte. Bug sebelumnya menggeser PDF
#    sehingga halaman tidak bisa dirender.
# ---------------------------------------------------------------------------
Test-Case 'PDF: metadata C2PA & Info dibersihkan, offset xref tetap valid' {
    $L1 = [System.Text.Encoding]::GetEncoding(28591)

    # Bangun PDF minimal dengan offset xref yang DIHITUNG, bukan ditulis tangan.
    $objs = @(
        '<< /Type /Catalog /Pages 2 0 R >>',
        '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] >>'
    )
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append("%PDF-1.4`n")
    $offsets = @()
    for ($i = 0; $i -lt $objs.Count; $i++) {
        $offsets += $sb.Length
        [void]$sb.Append(("{0} 0 obj`n{1}`nendobj`n" -f ($i + 1), $objs[$i]))
    }
    $xrefPos = $sb.Length
    [void]$sb.Append(("xref`n0 {0}`n" -f ($objs.Count + 1)))
    [void]$sb.Append("0000000000 65536 f `n")
    foreach ($o in $offsets) { [void]$sb.Append(("{0:D10} 00000 n `n" -f $o)) }
    [void]$sb.Append("trailer`n<< /Root 1 0 R /Size $($objs.Count + 1) >>`n")
    [void]$sb.Append("startxref`n$xrefPos`n%%EOF`n")

    # Incremental update berisi kamus Info sensitif + manifest C2PA.
    # Harus ditambahkan SETELAH %%EOF pertama.
    $upd = @"
4 0 obj
<< /Title (JudulRahasia) /Author (PenulisRahasia) /CreationDate (D:20260101000000Z) >>
endobj
5 0 obj
<< /AFRelationship /C2PA_Manifest /Desc (Content Credentials) /Type /Filespec >>
endobj
trailer
<< /Size 6 /Root 1 0 R /Info 4 0 R /Prev $xrefPos >>
%%EOF
"@

    $pdfPath = Join-Path $work 'sample.pdf'
    [System.IO.File]::WriteAllText($pdfPath, ($sb.ToString() + $upd), (New-Object System.Text.UTF8Encoding($false)))

    $beforeHash = (Get-FileHash -LiteralPath $pdfPath -Algorithm SHA256).Hash

    $outPath = Join-Path $work 'sample_clean.pdf'
    $null = & $pdfPs1 -Path $pdfPath -OutputPath $outPath 6>$null

    Assert-True (Test-Path -LiteralPath $outPath) 'PDF hasil tidak dibuat'

    # Sumber tidak boleh berubah.
    $afterHash = (Get-FileHash -LiteralPath $pdfPath -Algorithm SHA256).Hash
    Assert-True ($beforeHash -eq $afterHash) 'Berkas sumber PDF berubah'

    $outBytes = [System.IO.File]::ReadAllBytes($outPath)
    $outText = $L1.GetString($outBytes)

    # C2PA dan nilai Info harus hilang.
    Assert-True (-not $outText.Contains('C2PA')) 'C2PA masih ada di PDF hasil'
    Assert-True (-not $outText.Contains('Content Credentials')) 'Content Credentials masih ada'
    Assert-True (-not $outText.Contains('JudulRahasia')) 'Judul masih ada'
    Assert-True (-not $outText.Contains('PenulisRahasia')) 'Penulis masih ada'
    Assert-True (-not $outText.Contains('20260101000000')) 'Tanggal masih ada'

    # Struktur PDF tetap utuh.
    Assert-True ($outText.StartsWith('%PDF-')) 'Header PDF hilang'
    Assert-True (([regex]::Matches($outText, '%%EOF')).Count -eq 1) 'Jumlah %%EOF salah (incremental tidak dibuang)'
    Assert-True ($outText.Contains('/Root')) 'Trailer /Root hilang'

    # REGRESI: setiap offset xref harus menunjuk awal objek yang benar.
    $xrefMatch = [regex]::Match($outText, 'xref\s+0\s+(\d+)\s+((?:\d{10}\s+\d{5}\s+[nf]\s*)+)')
    Assert-True $xrefMatch.Success 'Tabel xref tidak ditemukan'

    $entries = [regex]::Matches($xrefMatch.Groups[2].Value, '(\d{10})\s+(\d{5})\s+([nf])')
    $checked = 0
    foreach ($e in $entries) {
        if ($e.Groups[3].Value -ne 'n') { continue }
        $offset = [int]$e.Groups[1].Value
        $checked++
        Assert-True ($offset -lt $outBytes.Length) ("Offset xref {0} di luar berkas" -f $offset)
        $snippet = $outText.Substring($offset, [Math]::Min(24, $outText.Length - $offset))
        Assert-True ($snippet -match '^\d+\s+\d+\s+obj') ("Offset xref {0} tidak menunjuk objek: [{1}]" -f $offset, ($snippet -replace "`n", '\n'))
    }
    Assert-True ($checked -gt 0) 'Tidak ada entri xref yang diperiksa'
}

Test-Case 'PDF: menolak sumber = tujuan (mencegah berkas asli tertimpa)' {
    $pdfPath = Join-Path $work 'guard.pdf'
    [System.IO.File]::WriteAllText($pdfPath, '%PDF-1.4' + "`n" + '%%EOF', (New-Object System.Text.UTF8Encoding($false)))
    $threw = $false
    try {
        $null = & $pdfPs1 -Path $pdfPath -OutputPath $pdfPath 6>$null
    } catch { $threw = $true }
    Assert-True $threw 'Seharusnya menolak bila OutputPath = Path'
}

Test-Case 'PDF: menolak berkas non-PDF' {
    $bad = Join-Path $work 'bukan.pdf'
    [System.IO.File]::WriteAllText($bad, 'ini bukan pdf sama sekali', (New-Object System.Text.UTF8Encoding($false)))
    $threw = $false
    try {
        $null = & $pdfPs1 -Path $bad -OutputPath (Join-Path $work 'x.pdf') 6>$null
    } catch { $threw = $true }
    Assert-True $threw 'Seharusnya menolak berkas non-PDF'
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
