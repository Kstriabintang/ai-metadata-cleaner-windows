@echo off
setlocal
rem ===================================================================
rem  Launcher untuk Test-ImageMetadata.ps1 — periksa apakah metadata
rem  AI sudah benar-benar hilang.
rem
rem  Cara pakai:
rem    Test-ImageMetadata.cmd "C:\path\ke\folder\output"
rem ===================================================================

if "%~1"=="" (
    echo.
    echo   AI Metadata Cleaner - Verifikasi metadata
    echo.
    echo   Cara pakai:
    echo     Test-ImageMetadata.cmd "C:\path\ke\folder\output"
    echo.
    echo   Opsi: -Strict -Json
    echo.
    pause
    exit /b 2
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Test-ImageMetadata.ps1" %*
set "RC=%ERRORLEVEL%"

echo.
if "%RC%"=="0" (
    echo   Bersih - tidak ada penanda AI tersisa.
) else (
    echo   Masih ada metadata AI ^(kode %RC%^).
)
pause >nul
exit /b %RC%
