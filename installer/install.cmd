@echo off
rem ITB Access - one-step installer.
rem
rem Press this file. It installs the Into the Breach Mod Loader, the ITB
rem Access Speech mod and NVDA controller client, and says what it is
rem doing aloud as it goes.
rem
rem The game folder is found by itself. To skip the search, give it:
rem     install.cmd "D:\Games\Into the Breach"

title Into the Breach accessibility installer
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" %*
