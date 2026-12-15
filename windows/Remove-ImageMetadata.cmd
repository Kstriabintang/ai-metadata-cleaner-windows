@echo off
setlocal
rem ===================================================================
rem  Launcher untuk Remove-ImageMetadata.ps1
rem  Berjalan tanpa perlu mengubah ExecutionPolicy sistem.
rem
rem  Cara pakai:
rem    1. Drag & drop foto/folder ke berkas ini, ATAU
rem    2. Remove-ImageMetadata.cmd "C:\path\ke\folder" [opsi lain]
rem ===================================================================

if "%~1"=="" (
    echo.
    echo   AI Metadata Cleaner - Bersihkan metadata gambar
    echo.
    echo   Cara pakai:
    echo     - Drag ^& drop foto atau folder ke berkas ini, atau
    echo     - Jalankan dari terminal:
    echo         Remove-ImageMetadata.cmd "C:\path\ke\folder"
    echo.
    echo   Opsi lain: -Recurse -Backup copy -Manifest ...
    echo.
    pause
    exit /b 2
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Remove-ImageMetadata.ps1" %*
set "RC=%ERRORLEVEL%"

echo.
if "%RC%"=="0" (
    echo   Selesai. Tekan tombol apa saja untuk menutup.
) else (
    echo   Ada masalah ^(kode %RC%^). Tekan tombol apa saja untuk menutup.
)
pause >nul
exit /b %RC%
