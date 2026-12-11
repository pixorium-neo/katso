@echo off
rem Same as Katso.cmd but I leave the console open so you can actually see errors
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0Katso.ps1"
pause
