@echo off
title VzDevDemo
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\add-demos.ps1" -Publish
pause
