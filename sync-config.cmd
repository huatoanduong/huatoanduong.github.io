@echo off
rem Pull the latest app configurations from this Windows machine into keymaps/,
rem then commit and push if anything changed.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\sync-config-windows.ps1" %*
exit /b %ERRORLEVEL%
