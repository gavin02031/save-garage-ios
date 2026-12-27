@echo off
rem Starts the Save Garage Windows Upload Relay. No install and no Administrator needed.
title Save Garage Windows Upload Relay
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0SaveGarageRelay.ps1" %*
echo.
echo The relay stopped.
pause
