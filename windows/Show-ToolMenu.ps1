#Requires -Version 5.1
<#
.SYNOPSIS
    Menu interaktif AI Metadata Cleaner (Windows) — pilih folder lewat dialog,
    bersihkan, lalu verifikasi otomatis.

.DESCRIPTION
    Padanan Windows untuk "desktop app" versi macOS. Tanpa argumen, membuka
    dialog pemilih folder (System.Windows.Forms). Cocok untuk drag-and-drop
    via shortcut, atau jalankan dua kali klik.

.PARAMETER Path
    Folder atau file yang langsung diproses tanpa dialog.

.PARAMETER Recurse
    Telusuri subfolder.

.PARAMETER Backup
    none | copy | zip (default dari config.json).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File Show-ToolMenu.ps1

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File Show-ToolMenu.ps1 "C:\Pictures\foto" -Recurse

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File Show-ToolMenu.ps1 "C:\Pictures\foto" -NoDialog -NoConfirm
#>
[CmdletBinding()]
param(
    [string]$Path,
    [switch]$Recurse,
    [ValidateSet('none', 'copy', 'zip')][string]$Backup,
    [switch]$NoConfirm,
    [switch]$NoDialog,
    [switch]$NoOpen
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\Common.ps1')

# Mode grafis hanya bila ada sesi desktop interaktif dan tidak dimatikan.
$interactive = (-not $NoDialog) -and ($env:SESSIONNAME -notlike 'Service*') -and [Environment]::UserInteractive
if ($interactive) {
    try { Add-Type -AssemblyName System.Windows.Forms } catch { $interactive = $false }
}

# ---------------------------------------------------------------------------
# Pilih target
# ---------------------------------------------------------------------------
if (-not $Path) {
    if (-not $interactive) {
        Write-CleanerError 'Tidak ada sesi grafis. Berikan -Path atau jalankan Remove-ImageMetadata.ps1 langsung.'
        exit 2
    }
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.Description = 'Pilih folder berisi gambar yang ingin dibersihkan metadatanya'
    $dialog.ShowNewFolderButton = $false

    $result = $dialog.ShowDialog()
    if ($result -ne [System.Windows.Forms.DialogResult]::OK) {
        Write-CleanerInfo 'Dibatalkan.'
        exit 0
    }
    $Path = $dialog.SelectedPath
}

if (-not (Test-Path -LiteralPath $Path)) {
    Write-CleanerError ("Folder tidak ditemukan: {0}" -f $Path)
    exit 2
}

$cfg = Read-CleanerConfig -Root (Get-CleanerRoot)
$outSuffix = $cfg.defaultOutput

# ---------------------------------------------------------------------------
# Konfirmasi
# ---------------------------------------------------------------------------
if ($interactive -and -not $NoConfirm) {
    $ans = [System.Windows.Forms.MessageBox]::Show(
        ("Bersihkan metadata AI di:`n`n{0}`n`nHasil disimpan di subfolder '{1}'`n(berkas asli tidak diubah).`n`nLanjutkan?" -f $Path, $outSuffix),
        'AI Metadata Cleaner', 'YesNo', 'Question')
    if ($ans -ne [System.Windows.Forms.DialogResult]::Yes) {
        Write-CleanerInfo 'Dibatalkan.'
        exit 0
    }
}

# ---------------------------------------------------------------------------
# Bersihkan
# ---------------------------------------------------------------------------
$cleanScript = Join-Path $PSScriptRoot 'Remove-ImageMetadata.ps1'
$verifyScript = Join-Path $PSScriptRoot 'Test-ImageMetadata.ps1'

$cleanArgs = @{ Path = $Path; Recurse = $Recurse }
if ($PSBoundParameters.ContainsKey('Backup')) { $cleanArgs.Backup = $Backup }
else {
    $cfg = Read-CleanerConfig -Root (Get-CleanerRoot)
    $cleanArgs.Backup = $cfg.backupOriginal
}

$cleanOutput = New-Object System.Collections.Generic.List[string]
try {
    $cleanOutput.AddRange([string[]](& $cleanScript @cleanArgs *>&1 | ForEach-Object { "$_" }))
} catch {
    $cleanOutput.Add("ERROR: $($_.Exception.Message)")
}

$summary = ($cleanOutput | Select-Object -Last 8) -join "`n"

# ---------------------------------------------------------------------------
# Verifikasi
# ---------------------------------------------------------------------------
$outDir = Join-Path $Path $outSuffix
$verifySummary = ''
if (Test-Path -LiteralPath $outDir) {
    try {
        $v = & $verifyScript $outDir *>&1 | ForEach-Object { "$_" }
        $verifySummary = ($v | Select-Object -Last 4) -join "`n"
    } catch { $verifySummary = "Verifikasi gagal: $($_.Exception.Message)" }
}

# ---------------------------------------------------------------------------
# Hasil
# ---------------------------------------------------------------------------
$msg = "SELESAI`n`n$summary`n`n--- VERIFIKASI ---`n$verifySummary"
if ($interactive) {
    [void][System.Windows.Forms.MessageBox]::Show($msg, 'AI Metadata Cleaner', 'OK', 'Information')
}

if ((Test-Path -LiteralPath $outDir) -and -not $NoOpen) {
    Start-Process -FilePath 'explorer.exe' -ArgumentList $outDir
}

Write-CleanerDetail $msg
