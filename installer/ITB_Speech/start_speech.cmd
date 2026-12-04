@echo off
rem Manual start for the ITB Access speech companion.
rem Only needed if the mod could not launch it automatically.
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0speak.ps1"
