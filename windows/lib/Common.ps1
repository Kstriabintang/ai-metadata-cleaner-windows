#Requires -Version 5.1
<#
    lib/Common.ps1 — utilitas bersama untuk AI Metadata Cleaner (Windows)

    Dot-source file ini dari setiap script utama:
        . (Join-Path $PSScriptRoot 'lib\Common.ps1')

    Isi:
      - Konstanta (versi, ekstensi yang didukung, checksum ExifTool)
      - Output berwarna + log opsional
      - Lokasi ExifTool (bundled > PATH > env override)
      - Wrapper proses ExifTool dengan quoting argumen Windows yang benar
      - Pembacaan & klasifikasi metadata untuk verifikasi
#>

Set-StrictMode -Version Latest

# ---------------------------------------------------------------------------
# Konstanta
# ---------------------------------------------------------------------------
$script:CleanerVersion        = '1.0.0'
$script:CleanerName           = 'AI Metadata Cleaner (Windows)'
$script:CleanerRoot           = Split-Path -Parent $PSScriptRoot   # ...\windows
$script:CleanerQuiet          = $false
$script:CleanerLogPath        = $null
$script:CleanerExifToolPath   = $null
$script:CleanerExifToolVer    = $null

# Versi ExifTool yang dipasang oleh install.ps1. Checksum diambil dari
# https://exiftool.org/checksums.txt dan dipakai sebagai fallback bila file
# checksums.txt tidak dapat diunduh saat instalasi.
$script:ExifToolVersion       = '13.68'
$script:ExifToolZipName       = 'exiftool-13.68_64.zip'
$script:ExifToolSha256        = '5A8826D52ECBF52147AD97326B00B35E00168B83FA068931F11BE3984295B7BF'
$script:ExifToolDownloadUrl   = 'https://sourceforge.net/projects/exiftool/files/exiftool-13.68_64.zip/download'
$script:ExifToolChecksumsUrl  = 'https://exiftool.org/checksums.txt'

# Format yang didukung (huruf kecil, dengan titik).
$script:CleanerImageExtensions = @(
    '.png', '.jpg', '.jpeg', '.webp', '.tif', '.tiff',
    '.heic', '.heif', '.avif', '.bmp'
)
# Format RAW / kamera (opt-in lewat -IncludeRaw).
$script:CleanerRawExtensions = @(
    '.cr2', '.cr3', '.nef', '.arw', '.dng', '.orf', '.rw2',
    '.raf', '.sr2', '.pef', '.srw', '.rwl', '.kdc', '.mrw'
)

# ---------------------------------------------------------------------------
# Output & log
# ---------------------------------------------------------------------------
function Set-CleanerQuiet {
    param([bool]$Quiet)
    $script:CleanerQuiet = $Quiet
}

function Set-CleanerLog {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { $script:CleanerLogPath = $null; return }
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    $script:CleanerLogPath = $Path
    Add-Content -LiteralPath $Path -Value ('--- {0:yyyy-MM-dd HH:mm:ss} mulai: {1} ---' -f (Get-Date), $script:CleanerName)
}

function Write-CleanerLog {
    param([string]$Level, [string]$Message)
    if ($script:CleanerLogPath) {
        try {
            Add-Content -LiteralPath $script:CleanerLogPath -Value ('[{0:yyyy-MM-dd HH:mm:ss}] [{1}] {2}' -f (Get-Date), $Level, $Message)
        } catch { }
    }
}

function Write-CleanerInfo {
    param([string]$Message)
    Write-CleanerLog 'INFO' $Message
    if (-not $script:CleanerQuiet) { Write-Host ('[INFO] ' + $Message) -ForegroundColor Cyan }
}

function Write-CleanerOk {
    param([string]$Message)
    Write-CleanerLog 'OK' $Message
    if (-not $script:CleanerQuiet) { Write-Host ('[OK]   ' + $Message) -ForegroundColor Green }
}

function Write-CleanerWarn {
    param([string]$Message)
    Write-CleanerLog 'WARN' $Message
    Write-Host ('[WARN] ' + $Message) -ForegroundColor Yellow
}

function Write-CleanerError {
    param([string]$Message)
    Write-CleanerLog 'ERROR' $Message
    Write-Host ('[ERR]  ' + $Message) -ForegroundColor Red
}

function Write-CleanerDetail {
    param([string]$Message)
    Write-CleanerLog 'DETAIL' $Message
    if (-not $script:CleanerQuiet) { Write-Host $Message }
}

function Write-CleanerHeader {
    Write-CleanerDetail ''
    Write-CleanerDetail '============================================'
    Write-CleanerDetail ('  ' + $script:CleanerName + ' v' + $script:CleanerVersion)
    Write-CleanerDetail '============================================'
    Write-CleanerDetail ''
}

# ---------------------------------------------------------------------------
# Lokasi & validasi ExifTool
# ---------------------------------------------------------------------------
function Get-CleanerRoot {
    if ($env:AI_METADATA_CLEANER_HOME -and (Test-Path -LiteralPath $env:AI_METADATA_CLEANER_HOME)) {
        return (Resolve-Path -LiteralPath $env:AI_METADATA_CLEANER_HOME).ProviderPath
    }
    return $script:CleanerRoot
}

function Get-CleanerToolsDir {
    return (Join-Path (Get-CleanerRoot) 'tools')
}

function Get-CleanerBackupRoot {
    return (Join-Path (Get-CleanerRoot) 'backups')
}

function Get-CleanerExifToolPath {
    if ($script:CleanerExifToolPath -and (Test-Path -LiteralPath $script:CleanerExifToolPath)) {
        return $script:CleanerExifToolPath
    }

    $candidates = New-Object System.Collections.Generic.List[string]
    if ($env:AI_METADATA_CLEANER_EXIFTOOL) { $candidates.Add($env:AI_METADATA_CLEANER_EXIFTOOL) }
    $candidates.Add((Join-Path (Get-CleanerToolsDir) 'exiftool.exe'))

    $cmd = Get-Command -Name 'exiftool' -CommandType Application -ErrorAction SilentlyContinue
    if ($cmd) {
        foreach ($c in @($cmd)) {
            if ($c.Source) { $candidates.Add($c.Source) }
        }
    }

    foreach ($candidate in $candidates) {
        if ([string]::IsNullOrWhiteSpace($candidate)) { continue }
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            $script:CleanerExifToolPath = (Resolve-Path -LiteralPath $candidate).ProviderPath
            return $script:CleanerExifToolPath
        }
    }
    return $null
}

function Get-CleanerExifToolVersion {
    if ($script:CleanerExifToolVer) { return $script:CleanerExifToolVer }
    $exe = Get-CleanerExifToolPath
    if (-not $exe) { return $null }
    try {
        $r = Invoke-CleanerExifTool -Arguments @('-ver') -AllowFailure
        $v = ($r.StdOut -replace "`r", '' -replace "`n", '').Trim()
        if ([string]::IsNullOrWhiteSpace($v)) { $v = 'unknown' }
        $script:CleanerExifToolVer = $v
        return $v
    } catch { return $null }
}

function Assert-CleanerExifTool {
    $exe = Get-CleanerExifToolPath
    if (-not $exe) {
        throw ("ExifTool tidak ditemukan.`n" +
               "Jalankan:  powershell -ExecutionPolicy Bypass -File `"$(Join-Path $script:CleanerRoot 'install.ps1')`"`n" +
               "atau pasang exiftool lalu tambahkan ke PATH.")
    }
    return $exe
}

# ---------------------------------------------------------------------------
# Quoting argumen Windows (algoritma CommandLineToArgvW)
# ---------------------------------------------------------------------------
function ConvertTo-CleanerArgString {
    param([AllowNull()][AllowEmptyString()][string]$Value)
    if ($null -eq $Value) { return '""' }
    if ($Value.Length -eq 0) { return '""' }
    if ($Value -notmatch '[\s"]') { return $Value }

    # Ganti setiap " dengan \" (menggandakan backslash yang mendahuluinya),
    # lalu gandakan backslash di akhir string agar quote penutup tidak ter-escape.
    $escaped = [regex]::Replace($Value, '(\\*)"', '$1$1\"')
    $escaped = [regex]::Replace($escaped, '(\\+)$', '$1$1')
    return '"' + $escaped + '"'
}

# ---------------------------------------------------------------------------
# Wrapper proses ExifTool
# ---------------------------------------------------------------------------
function Invoke-CleanerExifTool {
    param(
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [switch]$AllowFailure,
        [int]$TimeoutSeconds = 600
    )

    $exe = Get-CleanerExifToolPath
    if (-not $exe) { throw 'ExifTool tidak ditemukan.' }

    # Windows: exiftool.exe (Strawberry Perl) membaca command line sebagai ANSI,
    # sehingga nama berkas non-ASCII menjadi '?' dan gagal. Solusinya: tulis
    # semua argumen ke berkas UTF-8 lalu oper lewat "-@ <file>". Ini juga
    # menghilangkan seluruh kerumitan quoting (spasi, kutip, simbol).
    $hasCharset = $false
    foreach ($a in $Arguments) { if ($a -like '-charset*') { $hasCharset = $true } }

    $argFile = [System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), ('exiftool-args-' + [guid]::NewGuid().ToString('N') + '.txt'))
    $argLines = New-Object System.Collections.Generic.List[string]
    if (-not $hasCharset) { $argLines.Add('-charset'); $argLines.Add('FileName=utf8') }
    foreach ($a in $Arguments) { $argLines.Add($a) }
    [System.IO.File]::WriteAllLines($argFile, $argLines, (New-Object System.Text.UTF8Encoding($false)))

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName               = $exe
    $psi.Arguments              = ('-@ ' + (ConvertTo-CleanerArgString $argFile))
    $psi.UseShellExecute        = $false
    $psi.CreateNoWindow         = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError  = $true
    $psi.StandardOutputEncoding = New-Object System.Text.UTF8Encoding($false)
    $psi.StandardErrorEncoding  = New-Object System.Text.UTF8Encoding($false)

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi

    try {
        if (-not $proc.Start()) { throw 'Gagal menjalankan ExifTool.' }

        $outTask = $proc.StandardOutput.ReadToEndAsync()
        $errTask = $proc.StandardError.ReadToEndAsync()

        if (-not $proc.WaitForExit($TimeoutSeconds * 1000)) {
            try { $proc.Kill() } catch { }
            throw "ExifTool tidak selesai dalam $TimeoutSeconds detik."
        }
        $proc.WaitForExit()
    } finally {
        Remove-Item -LiteralPath $argFile -Force -ErrorAction SilentlyContinue
    }

    $result = [pscustomobject]@{
        ExitCode = $proc.ExitCode
        StdOut   = $outTask.Result
        StdErr   = $errTask.Result
        Exe      = $exe
    }

    if (-not $AllowFailure -and $result.ExitCode -ne 0) {
        $msg = ($result.StdErr -replace "`r?`n", ' ').Trim()
        if (-not $msg) { $msg = ($result.StdOut -replace "`r?`n", ' ').Trim() }
        throw ("ExifTool gagal (exit {0}): {1}" -f $result.ExitCode, $msg)
    }

    return $result
}

# ---------------------------------------------------------------------------
# Deteksi jenis file
# ---------------------------------------------------------------------------
function Test-CleanerImageFile {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [switch]$IncludeRaw
    )
    $ext = [System.IO.Path]::GetExtension($Path)
    if ([string]::IsNullOrEmpty($ext)) { return $false }
    $ext = $ext.ToLowerInvariant()
    if ($script:CleanerImageExtensions -contains $ext) { return $true }
    if ($IncludeRaw -and $script:CleanerRawExtensions -contains $ext) { return $true }
    return $false
}

# ---------------------------------------------------------------------------
# Pembacaan metadata
# ---------------------------------------------------------------------------
function Get-CleanerMetadata {
    param([Parameter(Mandatory = $true)][string]$Path)

    $r = Invoke-CleanerExifTool -Arguments @('-G1', '-s', '-a', '-u', '--File:all', '--ExifTool:all', $Path) -AllowFailure
    $items = New-Object System.Collections.Generic.List[object]

    foreach ($line in ($r.StdOut -split "`r?`n")) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $m = [regex]::Match($line, '^\[(?<group>[^\]]+)\]\s+(?<tag>.+?)\s+:\s?(?<value>.*)$')
        if (-not $m.Success) { continue }
        $items.Add([pscustomobject]@{
            Group = $m.Groups['group'].Value
            Tag   = $m.Groups['tag'].Value.Trim()
            Value = $m.Groups['value'].Value.Trim()
            Line  = $line
        })
    }

    return [pscustomobject]@{
        ExitCode = $r.ExitCode
        StdErr   = $r.StdErr
        Items    = $items
    }
}

# Pola penanda provenance / AI. Dicocokkan ke nama tag DAN nilai (case-insensitive).
$script:CleanerCriticalPatterns = @(
    'c2pa', 'jumbf', 'content credentials', 'contentcredential',
    'digital source type', 'digitalsourcetype',
    'trainedalgorithmicmedia', 'algorithmicmedia',
    'ai-generated', 'made with ai', 'ai generated', 'generated with ai',
    'generative fill', 'generativefill',
    'claim generator', 'software agent',
    '\bprompt\b', 'negative prompt', 'stable diffusion', 'comfyui',
    'automatic1111', 'midjourney', 'dall-e', 'dall·e', 'firefly',
    'imagen', 'openai', 'meta ai', '\bsynthid\b'
)

# Grup metadata yang menandakan sisa metadata "deskriptif".
# IFD0/IFD1/IFD2 adalah struktur TIFF di balik EXIF, jadi ikut dihitung.
$script:CleanerResidualGroups = @(
    'exif', 'ifd0', 'ifd1', 'ifd2', 'xmp', 'iptc', 'photoshop',
    'jumbf', 'c2pa', 'icc_profile', 'app0', 'app1', 'app13', 'maker', 'gps'
)

function Get-CleanerFindings {
    param(
        [Parameter(Mandatory = $true)][System.Collections.IEnumerable]$Items,
        [switch]$AllowIcc,
        [switch]$AllowOrientation
    )

    $critical = New-Object System.Collections.Generic.List[object]
    $residual = New-Object System.Collections.Generic.List[object]

    foreach ($item in $Items) {
        $group = $item.Group.ToLowerInvariant()
        $tag   = $item.Tag
        $text  = ($tag + ' ' + $item.Value).ToLowerInvariant()

        $isCritical = $false
        foreach ($pattern in $script:CleanerCriticalPatterns) {
            if ($text -match $pattern) { $isCritical = $true; break }
        }
        if ($isCritical) {
            $critical.Add($item)
            continue
        }

        # Grup deskriptif = sisa metadata yang seharusnya hilang.
        $groupBase = ($group -split '-')[0]
        if ($script:CleanerResidualGroups -notcontains $groupBase) { continue }

        if ($AllowIcc -and $groupBase -eq 'icc_profile') { continue }
        # Orientation bisa muncul di grup mana pun (EXIF, IFD0, IFD1).
        if ($AllowOrientation -and $tag -match '^Orientation$') { continue }

        $residual.Add($item)
    }

    return [pscustomobject]@{
        Critical = $critical
        Residual = $residual
    }
}

# ---------------------------------------------------------------------------
# Konfigurasi
# ---------------------------------------------------------------------------
$script:CleanerDefaultConfig = [ordered]@{
    '$schema'          = 'ai-metadata-cleaner/config-v1'
    version            = $script:CleanerVersion
    defaultOutput      = 'output'           # 'output' | '<nama-folder>-output'
    preserveIccProfile = $false             # true = pertahankan profil warna (ikut tersimpan!)
    preserveOrientation = $true             # true = simpan tag Orientation EXIF (anti gambar miring)
    backupOriginal     = 'none'             # 'none' | 'copy' | 'zip'
    makeSidecar        = $false             # .xmp berisi metadata asli, di samping cleaned\
    writeManifest      = $true              # manifest.json per batch
    writeCsv           = $true              # results.csv per batch
    includeRaw         = $false             # ikutkan CR2/NEF/ARW/dll
    onOccupied         = 'version'          # 'version' | 'overwrite' | 'skip'
}

function Get-CleanerConfigPath {
    param([string]$Root)
    if (-not $Root) { $Root = Get-CleanerRoot }
    return (Join-Path $Root 'config.json')
}

function Write-DefaultConfig {
    param([Parameter(Mandatory = $true)][string]$Root)
    $path = Join-Path $Root 'config.json'
    if (Test-Path -LiteralPath $path) {
        Write-CleanerInfo ("config.json sudah ada: {0}" -f $path)
        return
    }
    $json = $script:CleanerDefaultConfig | ConvertTo-Json -Depth 4
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($path, $json, $utf8)
    Write-CleanerOk ("config.json dibuat: {0}" -f $path)
}

function Read-CleanerConfig {
    param([string]$Root)
    $config = [ordered]@{}
    foreach ($k in $script:CleanerDefaultConfig.Keys) { $config[$k] = $script:CleanerDefaultConfig[$k] }

    $path = Get-CleanerConfigPath -Root $Root
    if (Test-Path -LiteralPath $path) {
        try {
            $raw = Get-Content -LiteralPath $path -Raw -Encoding UTF8
            $user = $raw | ConvertFrom-Json
            foreach ($prop in $user.PSObject.Properties) {
                if ($config.Contains($prop.Name)) { $config[$prop.Name] = $prop.Value }
            }
        } catch {
            Write-CleanerWarn ("config.json tidak valid, memakai default: " + $_.Exception.Message)
        }
    }
    return [pscustomobject]$config
}

# ---------------------------------------------------------------------------
# Util
# ---------------------------------------------------------------------------
function Format-CleanerSize {
    param([long]$Bytes)
    if ($Bytes -ge 1MB) { return ('{0:N1} MB' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:N1} KB' -f ($Bytes / 1KB)) }
    return ('{0} B' -f $Bytes)
}

function Get-CleanerFileSha256 {
    param([Parameter(Mandatory = $true)][string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
}
