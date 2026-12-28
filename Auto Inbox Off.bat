@echo off
title VzDevDemo
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\add-demos.ps1" -Disable
pause
