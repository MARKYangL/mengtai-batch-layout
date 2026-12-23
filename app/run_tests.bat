@echo off
powershell -NoProfile -ExecutionPolicy Bypass -STA -Command "Import-Module Pester; $r = Invoke-Pester -Script '%~dp0tests' -PassThru; Write-Host ('PASSED ' + $r.PassedCount + '  FAILED ' + $r.FailedCount)"
echo.
pause
