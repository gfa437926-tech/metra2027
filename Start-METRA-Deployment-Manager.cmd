@echo off
setlocal
set "MANAGER=%~dp0Start-METRA-Deployment-Manager.ps1"
if not exist "%MANAGER%" (
  echo METRA Deployment Manager is missing.
  pause
  exit /b 2
)
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%MANAGER%"
exit /b %ERRORLEVEL%
