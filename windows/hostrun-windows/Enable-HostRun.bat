@echo off
cd /d "%~dp0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Setup-HostRun.ps1" -Action Enable
if errorlevel 1 echo HostRun setup failed. Please send the error text.
pause
