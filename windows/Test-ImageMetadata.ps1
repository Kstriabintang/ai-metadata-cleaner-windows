#Requires -Version 5.1
<#
.SYNOPSIS
    Memeriksa apakah metadata AI (C2PA / Content Credentials / "Made with AI")
    benar-benar sudah hilang dari gambar — khusus Windows.

.DESCRIPTION
    Untuk setiap gambar, ExifTool dibaca dalam mode "-a -u -G1" lalu diklasifikasi:

      KRITIS  : penanda provenance AI (C2PA, JUMBF, Digital Source Type,
                trainedAlgorithmicMedia, Claim Generator, prompt, nama vendor AI, ...).
                Satu saja sisa = TIDAK lolos.

      RESIDUAL: grup metadata deskriptif (EXIF/XMP/IPTC/Photoshop/ICC).
                Ini sisa metadata yang lazim dianggap "kotor".

    -Strict menganggap RESIDUAL juga sebagai kegagalan. Secara default hanya
    KRITIS yang menggagalkan verifikasi.

.PARAMETER Path
    File atau folder yang ingin diperiksa.

.PARAMETER Recurse
    Telusuri subfolder.

.PARAMETER Strict
    Lolos hanya bila tidak ada KRITIS maupun RESIDUAL.

.PARAMETER AllowIcc
    Abaikan keberadaan profil ICC (berguna bila Anda sengaja mempertahankannya).

.PARAMETER AllowOrientation
    Abaikan tag Orientation EXIF.

.PARAMETER Json
    Keluarkan hasil sebagai JSON (untuk dipakai skrip lain).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File Test-ImageMetadata.ps1 "C:\Pictures\foto\output"

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File Test-ImageMetadata.ps1 .\out -Strict -Json
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)][string]$Path = '.',
    [switch]$Recurse,
    [switch]$Strict,
    [switch]$AllowIcc,
    [switch]$AllowOrientation,
    [switch]$Json
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\Common.ps1')

if (-not (Test-Path -LiteralPath $Path)) {
    Write-CleanerError ("Path tidak ditemukan: {0}" -f $Path)
    exit 2
}
[void](Assert-CleanerExifTool)
$resolved = (Resolve-Path -LiteralPath $Path).ProviderPath

# ---------------------------------------------------------------------------
# Kumpulkan berkas
# ---------------------------------------------------------------------------
$listArgs = @{ LiteralPath = $resolved; ErrorAction = 'SilentlyContinue' }
if (Test-Path -LiteralPath $resolved -PathType Container) {
    $listArgs.File = $true
    if ($Recurse) { $listArgs.Recurse = $true }
    $candidates = Get-ChildItem @listArgs | Where-Object { Test-CleanerImageFile -Path $_.FullName -IncludeRaw }
} else {
    $candidates = @(Get-Item -LiteralPath $resolved)
}

if (-not $candidates -or @($candidates).Count -eq 0) {
    Write-CleanerWarn 'Tidak ada gambar yang ditemukan untuk diperiksa.'
    exit 2
}

# ---------------------------------------------------------------------------
# Periksa
# ---------------------------------------------------------------------------
$reports = New-Object System.Collections.Generic.List[object]
$criticalFiles = 0
$residualFiles = 0

if (-not $Json) {
    Write-CleanerDetail ''
    Write-CleanerDetail ("🔍 Memeriksa {0} gambar di {1}" -f @($candidates).Count, $resolved)
    Write-CleanerDetail ''
}

foreach ($file in @($candidates)) {
    $name = $file.Name
    $meta = Get-CleanerMetadata -Path $file.FullName
    $f = Get-CleanerFindings -Items $meta.Items -AllowIcc:$AllowIcc -AllowOrientation:$AllowOrientation

    $criticalCount = $f.Critical.Count
    $residualCount = $f.Residual.Count
    if ($criticalCount -gt 0) { $criticalFiles++ }
    if ($residualCount -gt 0) { $residualFiles++ }

    $verdict = if ($criticalCount -gt 0) { 'FAIL' }
               elseif ($Strict -and $residualCount -gt 0) { 'FAIL' }
               else { 'PASS' }

    $reports.Add([pscustomobject]@{
        file     = $file.FullName
        size     = $file.Length
        critical = $criticalCount
        residual = $residualCount
        verdict  = $verdict
        criticalTags = @($f.Critical | ForEach-Object { $_.Line })
        residualTags = @($f.Residual | Select-Object -First 25 | ForEach-Object { $_.Line })
    })

    if (-not $Json) {
        $icon = if ($verdict -eq 'PASS') { '✅' } else { '⚠️ ' }
        $info = 'KRITIS={0} residual={1}' -f $criticalCount, $residualCount
        $color = if ($verdict -eq 'PASS') { 'Green' } else { 'Yellow' }
        Write-Host ("{0} {1,-45} {2}" -f $icon, $name, $info) -ForegroundColor $color

        foreach ($tag in ($f.Critical | Select-Object -First 5)) {
            Write-Host ('      [KRITIS] ' + $tag.Line) -ForegroundColor Red
        }
        if ($f.Critical.Count -gt 5) { Write-Host ('      ... +{0} KRITIS lain' -f ($f.Critical.Count - 5)) -ForegroundColor Red }
    }
}

# ---------------------------------------------------------------------------
# Ringkasan / keluaran
# ---------------------------------------------------------------------------
$passed = @($reports | Where-Object { $_.verdict -eq 'PASS' }).Count
$failed = @($reports | Where-Object { $_.verdict -eq 'FAIL' }).Count

if ($Json) {
    $payload = [ordered]@{
        tool     = $script:CleanerName
        version  = $script:CleanerVersion
        exiftool = Get-CleanerExifToolVersion
        strict   = [bool]$Strict
        summary  = [ordered]@{
            checked = $reports.Count; pass = $passed; fail = $failed
            filesWithCritical = $criticalFiles; filesWithResidual = $residualFiles
        }
        files = $reports
    } | ConvertTo-Json -Depth 8
    Write-Output $payload
} else {
    Write-CleanerDetail ''
    Write-CleanerDetail '============================================'
    Write-CleanerDetail ("  Diperiksa: {0}  |  Lolos: {1}  |  Gagal: {2}" -f $reports.Count, $passed, $failed)
    if ($residualFiles -gt 0 -and -not $Strict) {
        Write-CleanerDetail ("  {0} berkas masih menyimpan metadata residual (tidak dihitung gagal; pakai -Strict)." -f $residualFiles)
    }
    if ($failed -eq 0) {
        Write-CleanerDetail '  🎉 Bersih — tidak ada penanda provenance AI yang tersisa.'
    } else {
        Write-CleanerDetail '  ⚠️  Masih ada berkas dengan metadata AI. Jalankan Remove-ImageMetadata.ps1 lagi.'
    }
    Write-CleanerDetail '============================================'
    Write-CleanerDetail ''
}

if ($failed -gt 0) { exit 1 }
exit 0
