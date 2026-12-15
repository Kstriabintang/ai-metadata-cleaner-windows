#Requires -Version 5.1
<#
.SYNOPSIS
    Membersihkan metadata gambar (C2PA / Content Credentials / "Made with AI" /
    EXIF / XMP / IPTC) dari satu atau banyak berkas — khusus Windows.

.DESCRIPTION
    Menyalin gambar ke folder tujuan dalam keadaan tanpa metadata. Berkas asli
    TIDAK pernah diubah (kecuali Anda memilih -OnOccupied overwrite pada target).

    Yang dihapus  : semua metadata (exiftool -all=)
    Yang dipertahankan (opsional):
      -Profil ICC  : -PreserveIcc       (hindari warna bergeser)
      -Orientasi   : -PreserveOrientation (hindari gambar miring)

    Output default : <folder-asal>\output\  (bisa diubah lewat config.json
                     atau -OutDir / -Suffix).

.PARAMETER Path
    Satu atau lebih file atau folder. Wajib.

.PARAMETER Recurse
    Telusuri subfolder.

.PARAMETER OutDir
    Folder tujuan bersama. Jika diisi, semua hasil ditumpuk di sini (nama file
    dipertahankan, bentrok ditangani sesuai -OnOccupied).

.PARAMETER Suffix
    Nama folder tujuan per folder asal. Default dari config.json ('output').

.PARAMETER PreserveIcc
    Pertahankan profil warna ICC dari berkas asli.

.PARAMETER PreserveOrientation
    Pertahankan tag Orientation EXIF dari berkas asli.

.PARAMETER Backup
    none | copy | zip — simpan salinan asli di <root>\backups\.

.PARAMETER Sidecar
    Tulis .metadata.json berisi metadata asli di samping hasil.

.PARAMETER Manifest
    Tulis manifest.json ringkasan batch.

.PARAMETER Csv
    Tulis results.csv ringkasan batch.

.PARAMETER IncludeRaw
    Ikutkan format RAW kamera (CR2/CR3/NEF/ARW/DNG/...).

.PARAMETER DryRun
    Hanya laporkan, tidak menulis apa pun.

.PARAMETER OnOccupied
    version | overwrite | skip — perilaku bila target sudah ada.

.PARAMETER LogPath
    Tulis log ke berkas.

.PARAMETER Quiet
    Sembunyikan detail per file.

.PARAMETER PassThru
    Kembalikan objek hasil ke pipeline.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File Remove-ImageMetadata.ps1 "C:\Users\me\Pictures\foto"

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File Remove-ImageMetadata.ps1 .\foto -Recurse -Backup copy -Manifest

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File Remove-ImageMetadata.ps1 .\a.png .\b.jpg -OutDir .\hasil -PreserveIcc
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0, ValueFromRemainingArguments = $true)]
    [string[]]$Path,

    [switch]$Recurse,
    [string]$OutDir,
    [string]$Suffix,
    [switch]$PreserveIcc,
    [switch]$PreserveOrientation,
    [ValidateSet('none', 'copy', 'zip')][string]$Backup,
    [switch]$Sidecar,
    [switch]$Manifest,
    [switch]$Csv,
    [switch]$IncludeRaw,
    [switch]$DryRun,
    [ValidateSet('version', 'overwrite', 'skip')][string]$OnOccupied,
    [string]$LogPath,
    [switch]$Quiet,
    [switch]$PassThru
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\Common.ps1')
Set-CleanerQuiet $Quiet
if ($LogPath) { Set-CleanerLog $LogPath }

$root   = Get-CleanerRoot
$config = Read-CleanerConfig -Root $root

if (-not $PSBoundParameters.ContainsKey('Suffix') -or [string]::IsNullOrWhiteSpace($Suffix)) { $Suffix = $config.defaultOutput }
if (-not $PSBoundParameters.ContainsKey('Backup'))   { $Backup   = $config.backupOriginal }
if (-not $PSBoundParameters.ContainsKey('OnOccupied')) { $OnOccupied = $config.onOccupied }
if (-not $PSBoundParameters.ContainsKey('PreserveIcc')) { $PreserveIcc = [bool]$config.preserveIccProfile }
if (-not $PSBoundParameters.ContainsKey('PreserveOrientation')) { $PreserveOrientation = [bool]$config.preserveOrientation }
if (-not $PSBoundParameters.ContainsKey('IncludeRaw')) { $IncludeRaw = [bool]$config.includeRaw }
if (-not $PSBoundParameters.ContainsKey('Manifest')) { $Manifest = [bool]$config.writeManifest }
if (-not $PSBoundParameters.ContainsKey('Csv')) { $Csv = [bool]$config.writeCsv }

# ---------------------------------------------------------------------------
# Header & prasyarat
# ---------------------------------------------------------------------------
Write-CleanerHeader
$exe = Assert-CleanerExifTool
Write-CleanerInfo ("ExifTool: {0} (v{1})" -f $exe, (Get-CleanerExifToolVersion))

if ($DryRun) { Write-CleanerWarn 'DRY RUN — tidak ada berkas yang ditulis.' }

# ---------------------------------------------------------------------------
# Kumpulkan berkas input
# ---------------------------------------------------------------------------
$files = New-Object System.Collections.Generic.List[object]   # @{ Source; RootDir }
$seen  = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)

function Add-FilesFromDirectory {
    param([string]$Directory, [string]$RootDir)
    $gciArgs = @{ LiteralPath = $Directory; File = $true; ErrorAction = 'SilentlyContinue' }
    if ($Recurse) { $gciArgs.Recurse = $true }
    foreach ($f in Get-ChildItem @gciArgs) {
        if (-not (Test-CleanerImageFile -Path $f.FullName -IncludeRaw:$IncludeRaw)) { continue }
        # Jangan proses ulang folder hasil.
        if ($f.DirectoryName -match ('\\' + [regex]::Escape($Suffix) + '$')) { continue }
        if ($seen.Add($f.FullName)) { $files.Add([pscustomobject]@{ Source = $f.FullName; RootDir = $RootDir }) }
    }
}

foreach ($item in $Path) {
    if (-not (Test-Path -LiteralPath $item)) {
        Write-CleanerWarn ("Tidak ditemukan: {0}" -f $item)
        continue
    }
    $resolved = (Resolve-Path -LiteralPath $item).ProviderPath
    if (Test-Path -LiteralPath $resolved -PathType Container) {
        Add-FilesFromDirectory -Directory $resolved -RootDir $resolved
    } elseif (Test-CleanerImageFile -Path $resolved -IncludeRaw:$IncludeRaw) {
        if ($seen.Add($resolved)) { $files.Add([pscustomobject]@{ Source = $resolved; RootDir = (Split-Path -Parent $resolved) }) }
    } else {
        Write-CleanerWarn ("Dilewati (bukan format didukung): {0}" -f $resolved)
    }
}

if ($files.Count -eq 0) {
    Write-CleanerWarn 'Tidak ada gambar yang bisa diproses.'
    exit 2
}
Write-CleanerInfo ("{0} gambar akan diproses." -f $files.Count)

# ---------------------------------------------------------------------------
# Persiapan backup
# ---------------------------------------------------------------------------
$backupRunDir = $null
if ($Backup -ne 'none' -and -not $DryRun) {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $backupRunDir = Join-Path (Get-CleanerBackupRoot) $stamp
    New-Item -ItemType Directory -Path $backupRunDir -Force | Out-Null
    Write-CleanerInfo ("Backup asli → {0}" -f $backupRunDir)
}

# ---------------------------------------------------------------------------
# Proses
# ---------------------------------------------------------------------------
$results = New-Object System.Collections.Generic.List[object]
$index   = 0
$okCount = 0; $failCount = 0; $skipCount = 0
$bytesBeforeTotal = 0L; $bytesAfterTotal = 0L
$outDirs = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)

function Get-VersionedPath {
    param([string]$Target)
    if (-not (Test-Path -LiteralPath $Target)) { return $Target }
    $dir  = Split-Path -Parent $Target
    $name = [System.IO.Path]::GetFileNameWithoutExtension($Target)
    $ext  = [System.IO.Path]::GetExtension($Target)
    $i = 1
    while ($true) {
        $candidate = Join-Path $dir ("{0}_{1}{2}" -f $name, $i, $ext)
        if (-not (Test-Path -LiteralPath $candidate)) { return $candidate }
        $i++
    }
}

foreach ($entry in $files) {
    $index++
    $src = $entry.Source
    $name = [System.IO.Path]::GetFileName($src)
    Write-Progress -Activity 'Membersihkan metadata' -Status ("{0}/{1}  {2}" -f $index, $files.Count, $name) -PercentComplete ([int](100 * $index / $files.Count))

    $record = [ordered]@{
        source        = $src
        output        = $null
        status        = 'ok'
        error         = $null
        bytesBefore   = 0
        bytesAfter    = 0
        metadataBefore = 0
        metadataAfter  = 0
        sha256Source  = $null
        sha256Output  = $null
    }

    try {
        $srcInfo = Get-Item -LiteralPath $src
        $record.bytesBefore = $srcInfo.Length
        $bytesBeforeTotal += $srcInfo.Length

        # Tentukan folder tujuan
        if ($OutDir) {
            $targetDir = if ([System.IO.Path]::IsPathRooted($OutDir)) { $OutDir } else { Join-Path (Get-Location).ProviderPath $OutDir }
        } else {
            $targetDir = Join-Path $entry.RootDir $Suffix
        }

        $target = Join-Path $targetDir $name

        # Pengaman: jangan pernah menulis ke atas berkas sumber.
        $fullSrc = [System.IO.Path]::GetFullPath($src)
        $fullTgt = [System.IO.Path]::GetFullPath($target)
        if ([string]::Equals($fullSrc, $fullTgt, [System.StringComparison]::OrdinalIgnoreCase)) {
            $record.status = 'skipped'
            $record.error = 'target sama dengan sumber (akan menimpa asli)'
            $skipCount++
            $results.Add([pscustomobject]$record)
            Write-CleanerWarn ("  ⏭ {0} — target = sumber, dilewati demi keamanan" -f $name)
            continue
        }

        if ($DryRun) {
            $record.output = $target
            $record.status = 'dry-run'
            $results.Add([pscustomobject]$record)
            Write-CleanerDetail ("  [dry] {0} → {1}" -f $name, $target)
            continue
        }

        New-Item -ItemType Directory -Path $targetDir -Force | Out-Null
        [void]$outDirs.Add($targetDir)

        # Tangani nama bentrok
        if (Test-Path -LiteralPath $target) {
            switch ($OnOccupied) {
                'skip'      { $record.status = 'skipped'; $skipCount++; $results.Add([pscustomobject]$record); Write-CleanerDetail ("  ⏭ {0} (sudah ada)" -f $name); continue }
                'overwrite' { Remove-Item -LiteralPath $target -Force }
                default     { $target = Get-VersionedPath -Target $target }
            }
        }
        $record.output = $target

        # Backup
        if ($backupRunDir) {
            if ($Backup -eq 'zip') {
                $zipPath = Join-Path $backupRunDir ($name + '.zip')
                Compress-Archive -LiteralPath $src -DestinationPath $zipPath -Force
            } else {
                Copy-Item -LiteralPath $src -Destination (Join-Path $backupRunDir $name) -Force
            }
        }

        # Sidecar metadata asli
        if ($Sidecar) {
            $sidecarPath = [System.IO.Path]::ChangeExtension($target, $null).TrimEnd('.') + '.metadata.json'
            $dump = Invoke-CleanerExifTool -Arguments @('-j', '-G1', '-a', '-u', '--File:all', '-w', '!', $src) -AllowFailure
            if ($dump.ExitCode -eq 0 -and $dump.StdOut.Trim()) {
                [System.IO.File]::WriteAllText($sidecarPath, $dump.StdOut, (New-Object System.Text.UTF8Encoding($false)))
            }
        }

        # Hitung metadata sebelum
        $metaBefore = Get-CleanerMetadata -Path $src
        $record.metadataBefore = $metaBefore.Items.Count

        # *** INTI: bersihkan ***
        # JANGAN pakai -overwrite_original bersama -o <file>: kombinasi itu
        # membuat ExifTool menghapus berkas SUMBER. Tanpa -overwrite_original,
        # -o menulis berkas baru dan sumber tetap utuh.
        $cleanArgs = @('-all=', '-o', $target, $src)
        $null = Invoke-CleanerExifTool -Arguments $cleanArgs

        if (-not (Test-Path -LiteralPath $target)) { throw 'ExifTool selesai tetapi berkas keluaran tidak ada.' }
        if (-not (Test-Path -LiteralPath $src)) { throw 'Berkas sumber hilang setelah pembersihan (dibatalkan).' }
        $outSize = (Get-Item -LiteralPath $target).Length
        if ($outSize -le 0) { throw 'Berkas keluaran kosong.' }

        # Opsional: kembalikan ICC / Orientation (hanya tag yang memang ada di sumber)
        $restoreArgs = @()
        if ($PreserveIcc -or $PreserveOrientation) {
            $probe = Invoke-CleanerExifTool -Arguments @('-s', '-Orientation', '-icc_profile', $src) -AllowFailure
            $probeText = ($probe.StdOut -replace "`r", '')
            if ($PreserveIcc -and $probeText -match '(?m)^Permission\s*:\s*.*ICC|(?m)^ICC_Profile_Description\s*:') { $restoreArgs += '-icc_profile' }
            if ($PreserveIcc -and $probeText -match '(?im)^Profile\w*\s*:\s*\S') { if (-not ($restoreArgs -contains '-icc_profile')) { $restoreArgs += '-icc_profile' } }
            if ($PreserveOrientation -and $probeText -match '(?m)^Orientation\s*:\s*\S') { $restoreArgs += '-Orientation' }
        }
        if ($restoreArgs.Count -gt 0) {
            $rr = Invoke-CleanerExifTool -Arguments (@('-overwrite_original', '-TagsFromFile', $src) + $restoreArgs + @($target)) -AllowFailure
            if ($rr.ExitCode -ne 0) {
                Write-CleanerWarn ("  {0}: gagal mempertahankan {1} (diabaikan)" -f $name, ($restoreArgs -join ', '))
            }
        }

        $metaAfter = Get-CleanerMetadata -Path $target
        $record.metadataAfter = $metaAfter.Items.Count
        $record.bytesAfter = (Get-Item -LiteralPath $target).Length
        $bytesAfterTotal += $record.bytesAfter
        $record.sha256Source = Get-CleanerFileSha256 $src
        $record.sha256Output = Get-CleanerFileSha256 $target

        $okCount++
        $results.Add([pscustomobject]$record)

        if (-not $Quiet) {
            $removed = $record.metadataBefore - $record.metadataAfter
            $saved = $record.bytesBefore - $record.bytesAfter
            Write-CleanerOk ("{0}  ({1} tag dihapus, {2})" -f $name, $removed, (Format-CleanerSize ([Math]::Max(0, $saved))))
        }
    } catch {
        $failCount++
        $record.status = 'failed'
        $record.error = $_.Exception.Message
        $results.Add([pscustomobject]$record)
        Write-CleanerError ("{0}: {1}" -f $name, $_.Exception.Message)
    }
}

Write-Progress -Activity 'Membersihkan metadata' -Completed

# ---------------------------------------------------------------------------
# Tulis manifest / CSV
# ---------------------------------------------------------------------------
if ($Manifest -and -not $DryRun -and $outDirs.Count -gt 0) {
    $manifestPath = Join-Path ([System.Linq.Enumerable]::First($outDirs)) 'manifest.json'
    $payload = [ordered]@{
        tool      = $script:CleanerName
        version   = $script:CleanerVersion
        exiftool  = Get-CleanerExifToolVersion
        timestamp = (Get-Date).ToString('o')
        summary   = [ordered]@{
            total = $results.Count; ok = $okCount; failed = $failCount; skipped = $skipCount
            bytesBefore = $bytesBeforeTotal; bytesAfter = $bytesAfterTotal
        }
        items = $results
    } | ConvertTo-Json -Depth 8
    [System.IO.File]::WriteAllText($manifestPath, $payload, (New-Object System.Text.UTF8Encoding($false)))
    Write-CleanerInfo ("Manifest: {0}" -f $manifestPath)
}

if ($Csv -and -not $DryRun -and $outDirs.Count -gt 0) {
    $csvPath = Join-Path ([System.Linq.Enumerable]::First($outDirs)) 'results.csv'
    $results | Select-Object source, output, status, error, bytesBefore, bytesAfter, metadataBefore, metadataAfter, sha256Source, sha256Output |
        Export-Csv -LiteralPath $csvPath -NoTypeInformation -Encoding UTF8
    Write-CleanerInfo ("CSV: {0}" -f $csvPath)
}

# ---------------------------------------------------------------------------
# Ringkasan
# ---------------------------------------------------------------------------
Write-CleanerDetail ''
Write-CleanerDetail '============================================'
Write-CleanerDetail ("  Selesai: {0} bersih, {1} gagal, {2} dilewati" -f $okCount, $failCount, $skipCount)
if (-not $DryRun -and $bytesBeforeTotal -gt 0) {
    $saved = $bytesBeforeTotal - $bytesAfterTotal
    Write-CleanerDetail ("  Ukuran: {0} → {1} (hemat {2})" -f (Format-CleanerSize $bytesBeforeTotal), (Format-CleanerSize $bytesAfterTotal), (Format-CleanerSize $saved))
}
Write-CleanerDetail '============================================'
Write-CleanerDetail ''

if ($PassThru) { $results | ForEach-Object { $_ } }
if ($failCount -gt 0) { exit 1 }
exit 0
