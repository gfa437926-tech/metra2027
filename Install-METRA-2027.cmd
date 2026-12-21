@echo off
setlocal
set "LAUNCHER=%~dp0Launch-METRA-Installer.ps1"
if not exist "%LAUNCHER%" (
  echo METRA installer launcher is missing.
  pause
  exit /b 2
)
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%LAUNCHER%"
set "EXIT_CODE=%ERRORLEVEL%"
if not "%EXIT_CODE%"=="0" (
  echo METRA installation failed with exit code %EXIT_CODE%.
  pause
)
exit /b %EXIT_CODE%
