@echo off
setlocal
rem ===================================================================
rem  Launcher untuk install.ps1 — pasang ExifTool + verifikasi checksum.
rem  Jalankan dengan klik dua kali, atau dari terminal:
rem      install.cmd -AddToPath
rem ===================================================================

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" %*
set "RC=%ERRORLEVEL%"

echo.
if "%RC%"=="0" (
    echo   Instalasi selesai. Tekan tombol apa saja untuk menutup.
) else (
    echo   Instalasi gagal ^(kode %RC%^). Tekan tombol apa saja untuk menutup.
)
pause >nul
exit /b %RC%
