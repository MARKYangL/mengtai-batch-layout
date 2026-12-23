# Old installs start this file; the launcher now lives in app\start.ps1 and removes this file.
& (Join-Path $PSScriptRoot 'app\start.ps1')
exit $LASTEXITCODE
