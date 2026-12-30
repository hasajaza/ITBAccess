@echo off
rem Starts check_start.ps1 in the 32-bit PowerShell of Windows, see installer\common.ps1.
title ITB Access
set "SHELL32=%SystemRoot%\SysWOW64\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%SHELL32%" set "SHELL32=powershell.exe"
"%SHELL32%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0installer\check_start.ps1" %*
