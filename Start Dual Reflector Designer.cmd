@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0launcher\Start-DualReflectorDesigner.ps1" %*
if errorlevel 1 (
    echo.
    echo Dual Reflector Designer could not be started.
    pause
)
