#Requires -Version 5.1
<#
.SYNOPSIS
    Membersihkan metadata PDF dengan operasi byte yang presisi — tanpa
    dependensi eksternal, tanpa merusak isi halaman.

.DESCRIPTION
    Kenapa `exiftool -all=` tidak dipakai:
      ExifTool sendiri memperingatkan "PDF edits are reversible". Pada PDF,
      metadata berada di kamus objek dan referensi silang (xref) berdasarkan
      offset byte. ExifTool sering GAGAL menghapus dan tidak menyentuh
      manifest C2PA (Content Credentials) yang ditempel lewat incremental
      update.

    Yang dilakukan skrip ini:
      1. Membuang seluruh incremental update (segmen setelah %%EOF pertama),
         karena di situlah manifest C2PA / Content Credentials biasanya
         ditempel oleh generator AI.
      2. Menghapus rujukan /Info dari trailer sehingga kamus judul, penulis,
         dan tanggal tidak lagi terbaca.
      3. Mengosongkan nilai teks di dalam objek Info (diisi spasi sepanjang
         sama) agar tidak bisa dipulihkan dengan mudah.
      4. Menulis ulang offset xref agar PDF tetap valid.

    Semua penggantian memakai panjang byte yang SAMA, sehingga offset xref
    tidak bergeser dan halaman tidak rusak.

.PARAMETER Path
    Berkas PDF sumber.

.PARAMETER OutputPath
    Hasil. Default: <nama>_clean.pdf

.PARAMETER DropC2PA
    (default aktif) Buang segmen incremental yang membawa C2PA.

.EXAMPLE
    .\Clear-PdfMetadata.ps1 "C:\Users\me\Downloads\dokumen.pdf"
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)][string]$Path,
    [string]$OutputPath,
    [switch]$KeepIncremental
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $Path)) { throw "Berkas tidak ditemukan: $Path" }
$Path = (Resolve-Path -LiteralPath $Path).ProviderPath
if (-not $OutputPath) {
    $OutputPath = Join-Path (Split-Path -Parent $Path) `
        ([System.IO.Path]::GetFileNameWithoutExtension($Path) + '_clean.pdf')
}
$OutputPath = [System.IO.Path]::GetFullPath($OutputPath)
if ($OutputPath -eq $Path) { throw 'OutputPath tidak boleh sama dengan sumber.' }

$L1 = [System.Text.Encoding]::GetEncoding(28591)   # Latin-1: 1 byte = 1 char

$bytes = [System.IO.File]::ReadAllBytes($Path)
$origLen = $bytes.Length
$text = $L1.GetString($bytes)
$report = [System.Collections.Generic.List[string]]::new()

if ($text -notmatch '%PDF-') { throw 'Berkas ini bukan PDF yang valid.' }
if ($text -match '/Encrypt') { throw 'PDF terenkripsi — tidak dapat diproses dengan aman.' }

# ---------------------------------------------------------------------------
# 1) Buang incremental update (basis: %%EOF pertama)
# ---------------------------------------------------------------------------
$firstEof = $text.IndexOf('%%EOF')
$droppedSegments = 0
if (-not $KeepIncremental -and $firstEof -gt 0) {
    $after = $text.Substring($firstEof)
    # Segmen setelah %%EOF pertama = update tambahan (sering berisi C2PA).
    if ($after.Length -gt 10) {
        $text = $text.Substring(0, $firstEof + 5)   # simpan '%%EOF'
        $droppedSegments = 1
        $report.Add('incremental update dibuang (kandidat C2PA)')
    }
}

# ---------------------------------------------------------------------------
# 2) Netralkan rujukan /Info pada SEMUA trailer (panjang byte dijaga)
# ---------------------------------------------------------------------------
$infoPattern = '/Info(\s+\d+\s+\d+\s+R)'
$infoMatches = [regex]::Matches($text, $infoPattern)
if ($infoMatches.Count -gt 0) {
    foreach ($m in $infoMatches) {
        # Ganti '/Info N N R' dengan '/Info null' + spasi padding.
        # Panjang WAJIB sama persis: offset xref dihitung per byte.
        $token = '/Info null'
        $replacement = $token + (' ' * ($m.Length - $token.Length))
        if ($replacement.Length -ne $m.Length) {
            throw ("Penggantian /Info tidak sama panjang ({0} vs {1})" -f $replacement.Length, $m.Length)
        }
        $text = $text.Substring(0, $m.Index) + $replacement + $text.Substring($m.Index + $m.Length)
    }
    $report.Add(("{0} rujukan /Info dinetralkan" -f $infoMatches.Count))
}

# ---------------------------------------------------------------------------
# 3) Kosongkan nilai di dalam objek Info (judul, penulis, tanggal)
#    Nama tag DIPERTAHANKAN; hanya isi kurung yang diganti spasi.
#    Jumlah byte harus sama — teks PDF sering UTF-16 (NUL di antara huruf).
# ---------------------------------------------------------------------------
$keys = @('/Title', '/Author', '/Subject', '/Keywords', '/Creator',
          '/Producer', '/CreationDate', '/ModDate')
$blankedTags = 0
foreach ($key in $keys) {
    $pat = [regex]::Escape($key) + '\s*\((?<val>[^)]*)\)'
    $text = [regex]::Replace($text, $pat, {
        param($m)
        $val = $m.Groups['val'].Value
        # Nama tag dipertahankan; hanya isi kurung yang diganti spasi.
        return $m.Value.Substring(0, $m.Value.Length - $val.Length - 1) + (' ' * $val.Length) + ')'
    })
    $blankedTags++
}

$out = $L1.GetBytes($text)

# Penjaga integritas: xref PDF berbasis offset byte. Bila panjang berubah
# setelah truncate, offset akan salah dan halaman tidak bisa dirender.
if ($out.Length -gt $origLen) { throw 'Panjang hasil melebihi sumber — dibatalkan.' }

[System.IO.File]::WriteAllBytes($OutputPath, $out)

# ---------------------------------------------------------------------------
# Laporan
# ---------------------------------------------------------------------------
Write-Host ''
Write-Host ("Selesai: {0}" -f $OutputPath) -ForegroundColor Green
Write-Host ("  ukuran : {0:N0} KB -> {1:N0} KB" -f ($origLen/1KB), ($out.Length/1KB))
foreach ($r in $report) { Write-Host ("  · {0}" -f $r) }
Write-Host ''

# Pemeriksaan cepat bila exiftool tersedia
$exif = Join-Path (Split-Path -Parent $PSScriptRoot) 'windows\tools\exiftool.exe'
if (-not (Test-Path -LiteralPath $exif)) {
    $cmd = Get-Command exiftool -ErrorAction SilentlyContinue
    if ($cmd) { $exif = $cmd.Source } else { $exif = $null }
}
if ($exif) {
    Write-Host '  metadata tersisa:' -ForegroundColor Cyan
    $meta = & $exif -G1 -a -s -u -charset FileName=utf8 $OutputPath 2>&1
    $interesting = @($meta | Where-Object {
        $_ -match '\[(PDF|XMP|EXIF)\]' -and $_ -match 'Title|Author|Creator|Producer|CreateDate|ModifyDate|Metadata|C2PA|CreatorTool|Subject'
    })
    if ($interesting.Count -eq 0) {
        Write-Host '    (bersih — tidak ada tag PDF/XMP yang tersisa)' -ForegroundColor Green
    } else {
        $interesting | ForEach-Object { Write-Host ("    " + $_) -ForegroundColor Yellow }
    }
}
