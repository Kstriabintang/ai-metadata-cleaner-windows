#Requires -Version 5.1
<#
.SYNOPSIS
    Menulis / memperbarui windows\manifest.json berisi checksum SHA-256 semua
    berkas sumber.

.DESCRIPTION
    Manifest mencatat hash setiap script, library, dokumentasi, dan versi
    ExifTool. Berguna untuk integritas: jalankan lalu bandingkan dengan salinan
    tepercaya sebelum memakai tool pada data penting.

.PARAMETER Verify
    Bandingkan berkas saat ini dengan manifest.json. Exit 1 bila ada perbedaan.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tools\manifest.ps1

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tools\manifest.ps1 -Verify
#>
[CmdletBinding()]
param(
    [switch]$Verify
)

$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'lib\Common.ps1')

$root       = Get-CleanerRoot
$manifestPath = Join-Path $root 'manifest.json'

# Berkas sumber (bukan ExifTool, bukan output).
$patterns = @(
    'install.ps1', 'Remove-ImageMetadata.ps1', 'Test-ImageMetadata.ps1',
    'Show-ToolMenu.ps1', 'Register-ExplorerMenu.ps1', 'Clear-PdfMetadata.ps1',
    'install.cmd', 'Remove-ImageMetadata.cmd', 'Test-ImageMetadata.cmd',
    'uninstall.ps1', 'README.md', 'config.json',
    'lib\Common.ps1', 'tests\Run-Tests.ps1', 'tools\manifest.ps1',
    '..\docs\Make-Demo.ps1', '..\docs\Make-Screenshots.ps1', '..\docs\Make-Comparison.ps1'
)

# Hash konten yang dinormalisasi: BOM UTF-8 dibuang, CRLF → LF.
# Tanpa ini, hash berubah hanya karena .gitattributes mengonversi line ending
# saat checkout — manifest jadi tidak portabel antar-mesin/OS.
function Get-NormalizedHash {
    param([Parameter(Mandatory = $true)][string]$Path)
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    # Buang BOM UTF-8 bila ada.
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        $bytes = $bytes[3..($bytes.Length - 1)]
    }
    $text = [System.Text.Encoding]::UTF8.GetString($bytes)
    $normalized = $text -replace "`r`n", "`n" -replace "`r", "`n"
    $normBytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes($normalized)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        return ([System.BitConverter]::ToString($sha.ComputeHash($normBytes)) -replace '-', '')
    } finally { $sha.Dispose() }
}

$entries = New-Object System.Collections.Generic.List[object]
foreach ($rel in $patterns) {
    $full = Join-Path $root $rel
    if (-not (Test-Path -LiteralPath $full)) { continue }
    # Tampilkan path relatif terhadap akar repo, bukan terhadap windows/.
    $display = $rel.Replace('\', '/')
    if ($display.StartsWith('../')) { $display = $display.Substring(3) } else { $display = 'windows/' + $display }
    $entries.Add([ordered]@{
        path   = $display
        sha256 = Get-NormalizedHash -Path $full
        bytes  = (Get-Item -LiteralPath $full).Length
    })
}

$payload = [ordered]@{
    tool             = $script:CleanerName
    version          = $script:CleanerVersion
    exiftoolVersion  = Get-CleanerExifToolVersion
    createdAt        = (Get-Date).ToString('o')
    files            = $entries
}

if ($Verify) {
    if (-not (Test-Path -LiteralPath $manifestPath)) {
        Write-CleanerError 'manifest.json belum ada. Jalankan tanpa -Verify.'
        exit 2
    }
    $saved = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    $bad = 0
    foreach ($e in $entries) {
        $expected = ($saved.files | Where-Object { $_.path -eq $e.path } | Select-Object -First 1).sha256
        if (-not $expected) { Write-CleanerWarn ("baru: {0}" -f $e.path); $bad++; continue }
        if ($expected -ne $e.sha256) { Write-CleanerError ("berubah: {0}" -f $e.path); $bad++ }
    }
    foreach ($s in $saved.files) {
        if (-not ($entries | Where-Object { $_.path -eq $s.path })) { Write-CleanerWarn ("hilang: {0}" -f $s.path); $bad++ }
    }
    if ($bad -eq 0) { Write-CleanerOk 'Manifest cocok — tidak ada perubahan.'; exit 0 }
    Write-CleanerError ("{0} berkas berbeda." -f $bad)
    exit 1
}

$json = $payload | ConvertTo-Json -Depth 6
[System.IO.File]::WriteAllText($manifestPath, $json, (New-Object System.Text.UTF8Encoding($false)))
Write-CleanerOk ("manifest.json ditulis: {0}" -f $manifestPath)
Write-CleanerDetail ("  {0} berkas tercatat." -f $entries.Count)
