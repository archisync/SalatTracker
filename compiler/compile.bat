@echo off
rem Salat Tracker - local build. Double-click to build the Android APK and the
rem Windows installer. Options: compile.bat [all^|android^|windows] [test]
rem The real work is in compile.ps1 next to this file (see README.md).
setlocal
title Salat Tracker - local build
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0compile.ps1" %*
set "RESULT=%ERRORLEVEL%"
echo.
if "%RESULT%"=="0" (
  echo Build finished. The output folder has been opened.
) else (
  echo Build FAILED - see the messages above or the log in compiler\output\logs.
)
echo.
pause
exit /b %RESULT%
