@echo off
powershell -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0Probe.ps1"
echo.
pause
