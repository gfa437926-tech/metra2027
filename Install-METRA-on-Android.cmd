@echo off
setlocal
set "SCRIPT=%~dp0scripts\windows-trial\Install-MetraAndroidPhone.ps1"
if not exist "%SCRIPT%" (
  echo METRA Android USB installer is missing.
  pause
  exit /b 2
)
powershell.exe -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "%SCRIPT%"
set "EXIT_CODE=%ERRORLEVEL%"
if not "%EXIT_CODE%"=="0" (
  echo METRA Android installation tool failed with exit code %EXIT_CODE%.
  pause
)
exit /b %EXIT_CODE%
