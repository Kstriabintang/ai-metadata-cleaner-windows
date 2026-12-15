#Requires -Version 5.1
<#
.SYNOPSIS
    Menambahkan entri menu klik-kanan Explorer "Bersihkan metadata AI" untuk
    tipe gambar yang didukung — khusus Windows.

.DESCRIPTION
    Menulis kunci registry di HKCU (tidak butuh admin):
      HKCU\Software\Classes\SystemFileAssociations\<ext>\shell\AIMetadataCleaner

    Untuk setiap ekstensi, menu klik-kanan muncul bila tepat satu berkas
    dipilih, lalu menjalankan Remove-ImageMetadata.ps1 dan menampilkan hasilnya.

.PARAMETER Remove
    Hapus entri menu klik-kanan.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File Register-ExplorerMenu.ps1

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File Register-ExplorerMenu.ps1 -Remove
#>
[CmdletBinding()]
param(
    [switch]$Remove
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\Common.ps1')

Write-CleanerHeader

$extensions = @('.png', '.jpg', '.jpeg', '.webp', '.tif', '.tiff', '.heic', '.heif', '.avif', '.bmp', '.cr2', '.nef', '.arw', '.dng')
$baseKey = 'HKCU:\Software\Classes\SystemFileAssociations'
$menuKey = 'AIMetadataCleaner'
$label   = 'Bersihkan metadata AI'
$cleanScript = Join-Path $PSScriptRoot 'Remove-ImageMetadata.ps1'

# Perintah: PowerShell tanpa jendela, jalankan Remove-ImageMetadata.ps1 untuk berkas terpilih.
$command = ('powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" "%1"' -f $cleanScript)

if ($Remove) {
    $removed = 0
    foreach ($ext in $extensions) {
        $key = Join-Path (Join-Path $baseKey $ext) ('shell\' + $menuKey)
        if (Test-Path -LiteralPath $key) {
            Remove-Item -LiteralPath $key -Recurse -Force
            $removed++
        }
    }
    Write-CleanerOk ("Entri menu dihapus dari {0} ekstensi." -f $removed)
    exit 0
}

if (-not (Test-Path -LiteralPath $cleanScript)) {
    Write-CleanerError ("Remove-ImageMetadata.ps1 tidak ditemukan: {0}" -f $cleanScript)
    exit 1
}

$installed = 0
foreach ($ext in $extensions) {
    $key = Join-Path (Join-Path $baseKey $ext) ('shell\' + $menuKey)
    try {
        if (-not (Test-Path -LiteralPath $key)) { New-Item -Path $key -Force | Out-Null }
        Set-ItemProperty -LiteralPath $key -Name '(default)' -Value $label
        Set-ItemProperty -LiteralPath $key -Name 'Icon' -Value 'imageres.dll,-70'
        Set-ItemProperty -LiteralPath $key -Name 'MultiSelectModel' -Value 'Single'
        $cmdKey = Join-Path $key 'command'
        if (-not (Test-Path -LiteralPath $cmdKey)) { New-Item -Path $cmdKey -Force | Out-Null }
        Set-ItemProperty -LiteralPath $cmdKey -Name '(default)' -Value $command
        $installed++
    } catch {
        Write-CleanerWarn ("{0}: {1}" -f $ext, $_.Exception.Message)
    }
}

Write-CleanerOk ("Menu klik-kanan terpasang untuk {0} ekstensi gambar." -f $installed)
Write-CleanerInfo 'Klik kanan pada gambar → "Bersihkan metadata AI".'
Write-CleanerInfo 'Untuk menghapus: Register-ExplorerMenu.ps1 -Remove'
Write-CleanerDetail ''
