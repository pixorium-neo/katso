@echo off
rem I made this so you can just double click and go, it runs as you
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dp0Katso.ps1"
