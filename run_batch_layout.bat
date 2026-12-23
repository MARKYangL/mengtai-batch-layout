@echo off
powershell -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0start.ps1"
if errorlevel 1 pause
