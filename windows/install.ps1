#Requires -Version 5.1
<#
.SYNOPSIS
    Memasang ExifTool (Windows) untuk AI Metadata Cleaner — tanpa perlu installer
    pihak ketiga, dengan verifikasi SHA-256.

.DESCRIPTION
    Langkah:
      1. Cek ExifTool yang sudah ada (tools\exiftool.exe atau PATH).
      2. Unduh exiftool-13.68_64.zip resmi dari SourceForge.
      3. Verifikasi SHA-256 terhadap checksums.txt resmi exiftool.org
         (fallback: nilai yang di-pin di lib\Common.ps1).
      4. Ekstrak ke <windows>\tools\ (self-contained, bisa dipindah/di-backup).
      5. Uji exiftool -ver, lalu tulis config.json default.

.PARAMETER Force
    Unduh ulang walau ExifTool sudah ada.

.PARAMETER AddToPath
    Tambahkan folder tools ke PATH pengguna (agar `exiftool` bisa dipanggil
    dari terminal mana pun).

.PARAMETER Quiet
    Kurangi output.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File install.ps1
    powershell -ExecutionPolicy Bypass -File install.ps1 -AddToPath -Force
#>
[CmdletBinding()]
param(
    [switch]$Force,
    [switch]$AddToPath,
    [switch]$Quiet
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\Common.ps1')
Set-CleanerQuiet $Quiet

Write-CleanerHeader
Write-CleanerInfo 'Mulai instalasi ExifTool...'

$root      = Get-CleanerRoot
$toolsDir  = Get-CleanerToolsDir
$exeTarget = Join-Path $toolsDir 'exiftool.exe'

# ---------------------------------------------------------------------------
# 0. TLS + folder
# ---------------------------------------------------------------------------
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]::Tls11
} catch {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
}

if (-not (Test-Path -LiteralPath $root)) {
    New-Item -ItemType Directory -Path $root -Force | Out-Null
}
if (-not (Test-Path -LiteralPath $toolsDir)) {
    New-Item -ItemType Directory -Path $toolsDir -Force | Out-Null
}

# ---------------------------------------------------------------------------
# 1. Sudah terpasang?
# ---------------------------------------------------------------------------
if (-not $Force) {
    $existing = Get-CleanerExifToolPath
    if ($existing) {
        $ver = Get-CleanerExifToolVersion
        Write-CleanerOk ("ExifTool sudah tersedia: {0} (v{1})" -f $existing, $ver)
        if ($existing -ne $exeTarget) {
            Write-CleanerInfo ("Catatan: yang terpakai adalah ExifTool di PATH, bukan di folder tools\." )
        }
        if (-not (Test-Path -LiteralPath (Join-Path $root 'config.json'))) {
            Write-DefaultConfig -Root $root
        }
        Write-CleanerDetail ''
        Write-CleanerInfo 'Selesai (tidak ada yang diunduh). Pakai -Force untuk memasang ulang.'
        exit 0
    }
}

# ---------------------------------------------------------------------------
# 2. Unduh
# ---------------------------------------------------------------------------
$tmpZip = Join-Path ([System.IO.Path]::GetTempPath()) ("exiftool-{0}-{1}.zip" -f $script:ExifToolVersion, [guid]::NewGuid().ToString('N').Substring(0, 8))
Write-CleanerInfo ("Mengunduh {0} ..." -f $script:ExifToolZipName)

# SourceForge menyajikan halaman interstitial (HTML) ke beberapa klien HTTP;
# curl.exe mengikuti redirect ke mirror dan menerima ZIP asli. Coba beberapa
# endpoint berurutan.
$downloadUrls = @(
    $script:ExifToolDownloadUrl,
    'https://downloads.sourceforge.net/project/exiftool/exiftool-13.68_64.zip',
    'https://master.dl.sourceforge.net/project/exiftool/exiftool-13.68_64.zip'
)
$downloaded = $false
foreach ($url in $downloadUrls) {
    if (Test-Path -LiteralPath $tmpZip) { Remove-Item -LiteralPath $tmpZip -Force -ErrorAction SilentlyContinue }
    try {
        $null = & curl.exe -sS -L --fail --retry 3 --connect-timeout 30 --max-time 600 -o $tmpZip $url 2>&1
        if ((Test-Path -LiteralPath $tmpZip) -and (Get-Item -LiteralPath $tmpZip).Length -gt 1000000) {
            $downloaded = $true
            break
        }
    } catch {
        Write-CleanerWarn ('Percobaan unduh gagal: ' + $_.Exception.Message)
    }
}

if (-not $downloaded) {
    # Fallback terakhir: Invoke-WebRequest (kalau curl tidak tersedia).
    try {
        Invoke-WebRequest -Uri $script:ExifToolDownloadUrl -OutFile $tmpZip -UseBasicParsing -TimeoutSec 300
        if ((Get-Item -LiteralPath $tmpZip).Length -gt 1000000) { $downloaded = $true }
    } catch { }
}

if (-not $downloaded -or -not (Test-Path -LiteralPath $tmpZip)) {
    Write-CleanerError 'Unduhan gagal atau tidak valid (terlalu kecil / kosong).'
    Write-CleanerDetail '  Alternatif manual:'
    Write-CleanerDetail '    1. Buka https://exiftool.org  → Windows Executable'
    Write-CleanerDetail ("    2. Ekstrak isinya ke: {0}" -f $toolsDir)
    Write-CleanerDetail '    3. Jalankan ulang install.ps1'
    Remove-Item -LiteralPath $tmpZip -Force -ErrorAction SilentlyContinue
    exit 1
}

# Pastikan ini benar-benar ZIP, bukan halaman HTML.
$sig = [System.IO.File]::ReadAllBytes($tmpZip)[0..1]
if ($sig[0] -ne 0x50 -or $sig[1] -ne 0x4B) {
    Write-CleanerError 'File yang terunduh bukan ZIP (kemungkinan halaman HTML SourceForge).'
    Remove-Item -LiteralPath $tmpZip -Force -ErrorAction SilentlyContinue
    exit 1
}

$sizeText = Format-CleanerSize (Get-Item -LiteralPath $tmpZip).Length
Write-CleanerInfo ("Terunduh: {0}" -f $sizeText)

# ---------------------------------------------------------------------------
# 3. Verifikasi SHA-256
# ---------------------------------------------------------------------------
$expectedSha = $null
try {
    $checksums = (Invoke-WebRequest -Uri $script:ExifToolChecksumsUrl -UseBasicParsing -TimeoutSec 60).Content
    $m = [regex]::Match($checksums, 'SHA2-256\(([^)]+)\)=\s*([0-9A-Fa-f]{64})')
    $all = [regex]::Matches($checksums, 'SHA2-256\(([^)]+)\)=\s*([0-9A-Fa-f]{64})')
    foreach ($x in $all) {
        if ($x.Groups[1].Value -eq $script:ExifToolZipName) {
            $expectedSha = $x.Groups[2].Value.ToUpperInvariant()
            break
        }
    }
    if ($expectedSha) { Write-CleanerInfo 'Checksum resmi diambil dari exiftool.org/checksums.txt' }
} catch {
    Write-CleanerWarn ('Tidak dapat mengambil checksums.txt: ' + $_.Exception.Message)
}

if (-not $expectedSha) {
    $expectedSha = $script:ExifToolSha256
    Write-CleanerWarn 'Memakai checksum yang di-pin di lib\Common.ps1'
}

$actualSha = Get-CleanerFileSha256 $tmpZip
if ($actualSha.ToUpperInvariant() -ne $expectedSha.ToUpperInvariant()) {
    Write-CleanerError 'VERIFIKASI CHECKSUM GAGAL — unduhan dibatalkan.'
    Write-CleanerDetail ("  diharapkan: {0}" -f $expectedSha)
    Write-CleanerDetail ("  diperoleh : {0}" -f $actualSha)
    Remove-Item -LiteralPath $tmpZip -Force -ErrorAction SilentlyContinue
    exit 1
}
Write-CleanerOk ("SHA-256 cocok: {0}" -f $actualSha)

# ---------------------------------------------------------------------------
# 4. Ekstrak
# ---------------------------------------------------------------------------
$extractDir = Join-Path ([System.IO.Path]::GetTempPath()) ("exiftool-extract-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    Expand-Archive -LiteralPath $tmpZip -DestinationPath $extractDir -Force
} catch {
    Write-CleanerError ('Gagal mengekstrak zip: ' + $_.Exception.Message)
    Remove-Item -LiteralPath $tmpZip -Force -ErrorAction SilentlyContinue
    exit 1
}

# Struktur zip bisa: <root>\exiftool(-k).exe  atau  <root>\exiftool.exe
$candidate = Get-ChildItem -LiteralPath $extractDir -Recurse -File -Filter '*.exe' |
    Where-Object { $_.Name -like 'exiftool*' } |
    Select-Object -First 1

if (-not $candidate) {
    Write-CleanerError 'exiftool*.exe tidak ditemukan di dalam zip.'
    Remove-Item -LiteralPath $tmpZip -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $extractDir -Recurse -Force -ErrorAction SilentlyContinue
    exit 1
}

$srcDir = Split-Path -Parent $candidate.FullName
Write-CleanerInfo ("Menyalin {0} file ke {1} ..." -f (Get-ChildItem -LiteralPath $srcDir -File).Count, $toolsDir)

# Salin seluruh isi folder exiftool (exe + exiftool_files\).
Get-ChildItem -LiteralPath $srcDir -Force | ForEach-Object {
    Copy-Item -LiteralPath $_.FullName -Destination $toolsDir -Recurse -Force
}

# exiftool(-k).exe → exiftool.exe
$dragged = Get-ChildItem -LiteralPath $toolsDir -File -Filter 'exiftool*.exe' |
    Where-Object { $_.Name -ne 'exiftool.exe' } | Select-Object -First 1
if ($dragged) {
    Copy-Item -LiteralPath $dragged.FullName -Destination $exeTarget -Force
}

Remove-Item -LiteralPath $tmpZip -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $extractDir -Recurse -Force -ErrorAction SilentlyContinue

if (-not (Test-Path -LiteralPath $exeTarget)) {
    Write-CleanerError ("exiftool.exe tidak ada di {0}" -f $toolsDir)
    exit 1
}

# ---------------------------------------------------------------------------
# 5. Uji + konfigurasi
# ---------------------------------------------------------------------------
$script:CleanerExifToolPath = $exeTarget
$script:CleanerExifToolVer  = $null
try {
    $ver = Get-CleanerExifToolVersion
} catch { $ver = $null }

if (-not $ver -or $ver -eq 'unknown') {
    Write-CleanerError 'ExifTool terpasang tetapi tidak bisa dijalankan (cek Smartscreen/antivirus).'
    exit 1
}
Write-CleanerOk ("ExifTool v{0} siap di {1}" -f $ver, $exeTarget)

Write-DefaultConfig -Root $root

# PATH pengguna
if ($AddToPath) {
    $userPath = [Environment]::GetEnvironmentVariable('PATH', 'User')
    $parts = @()
    if ($userPath) { $parts = $userPath -split ';' }
    $already = $parts | Where-Object { $_ -and ($_.TrimEnd('\') -ieq $toolsDir.TrimEnd('\')) }
    if ($already) {
        Write-CleanerOk 'Folder tools\ sudah ada di PATH pengguna.'
    } else {
        $newPath = (@($parts) + $toolsDir) -join ';'
        [Environment]::SetEnvironmentVariable('PATH', $newPath, 'User')
        $env:PATH = $env:PATH + ';' + $toolsDir
        Write-CleanerOk ("Ditambahkan ke PATH pengguna: {0}" -f $toolsDir)
        Write-CleanerInfo 'Buka terminal baru agar PATH berlaku.'
    }
}

Write-CleanerDetail ''
Write-CleanerDetail '  Selesai. Langkah berikutnya:'
Write-CleanerDetail ''
Write-CleanerDetail '    powershell -ExecutionPolicy Bypass -File Remove-ImageMetadata.ps1 "C:\path\ke\folder"'
Write-CleanerDetail '    powershell -ExecutionPolicy Bypass -File Test-ImageMetadata.ps1 "C:\path\ke\folder\output"'
Write-CleanerDetail '    powershell -ExecutionPolicy Bypass -File Show-ToolMenu.ps1'
Write-CleanerDetail ''
