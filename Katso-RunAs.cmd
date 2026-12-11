@echo off
rem I made this for when you want Katso to use another account on the network, Windows asks for the password, not me
set ACCT=
set /p ACCT=Account to run Katso as (DOMAIN\user): 
if "%ACCT%"=="" goto :eof
runas /netonly /user:%ACCT% "powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"%~dp0Katso.ps1\" -NetUser %ACCT%"
