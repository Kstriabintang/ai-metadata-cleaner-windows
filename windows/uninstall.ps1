#Requires -Version 5.1
<#
.SYNOPSIS
    Menghapus AI Metadata Cleaner (Windows) — ExifTool, entri klik-kanan, dan
    (opsional) berkas konfigurasi/data.

.DESCRIPTION
    Secara default hanya menghapus ExifTool yang dipasang oleh installer
    (folder tools\) dan entri menu klik-kanan. Backup TIDAK dihapus kecuali
    Anda memintanya.

.PARAMETER KeepExifTool
    Jangan hapus folder tools\.

.PARAMETER RemoveBackups
    Ikut hapus folder backups\.

.PARAMETER Force
    Jangan minta konfirmasi.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File uninstall.ps1

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File uninstall.ps1 -RemoveBackups -Force
#>
[CmdletBinding()]
param(
    [switch]$KeepExifTool,
    [switch]$RemoveBackups,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\Common.ps1')

Write-CleanerHeader

$root     = Get-CleanerRoot
$toolsDir = Join-Path $root 'tools'
$backupDir = Join-Path $root 'backups'

if (-not $Force) {
    $ans = Read-Host 'Hapus ExifTool dari folder tools\ dan entri menu klik-kanan? (y/N)'
    if ($ans -notmatch '^(y|ya|yes)$') { Write-CleanerInfo 'Dibatalkan.'; exit 0 }
}

# 1. Entri menu klik-kanan
$cmScript = Join-Path $PSScriptRoot 'Register-ExplorerMenu.ps1'
if (Test-Path -LiteralPath $cmScript) {
    try { & $cmScript -Remove | Out-Null; Write-CleanerOk 'Entri menu klik-kanan dihapus.' } catch { }
}

# 2. PATH pengguna (hapus folder tools bila ada)
$userPath = [Environment]::GetEnvironmentVariable('PATH', 'User')
if ($userPath) {
    $parts = $userPath -split ';' | Where-Object { $_ -and ($_.TrimEnd('\') -ine $toolsDir.TrimEnd('\')) }
    $newPath = ($parts -join ';')
    if ($newPath -ne $userPath) {
        [Environment]::SetEnvironmentVariable('PATH', $newPath, 'User')
        Write-CleanerOk 'Folder tools\ dihapus dari PATH pengguna.'
    }
}

# 3. ExifTool
if (-not $KeepExifTool) {
    if (Test-Path -LiteralPath $toolsDir) {
        Remove-Item -LiteralPath $toolsDir -Recurse -Force
        Write-CleanerOk ("ExifTool dihapus: {0}" -f $toolsDir)
    } else {
        Write-CleanerInfo 'Folder tools\ tidak ada.'
    }
} else {
    Write-CleanerInfo 'ExifTool dipertahankan (-KeepExifTool).'
}

# 4. Backup
if ($RemoveBackups) {
    if (Test-Path -LiteralPath $backupDir) {
        Remove-Item -LiteralPath $backupDir -Recurse -Force
        Write-CleanerOk ("Backup dihapus: {0}" -f $backupDir)
    }
} elseif (Test-Path -LiteralPath $backupDir) {
    Write-CleanerWarn ("Backup asli DIPERTAHANKAN di: {0}" -f $backupDir)
}

Write-CleanerDetail ''
Write-CleanerOk 'Uninstall selesai.'
Write-CleanerDetail ''
