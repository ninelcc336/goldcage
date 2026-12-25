@echo off
call "%~dp0start.bat"
if errorlevel 1 exit /b 1
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0hostrun-windows\Setup-HostRun.ps1" -Action Enable
pause
