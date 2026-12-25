@echo off
rem ITB Access - lets Ctrl + Up and Ctrl + Down through JAWS, in Into the
rem Breach only. Optional. The mod works without it: Page Up and Page Down
rem do the same job on the island map.
rem
rem To undo it:
rem     jaws_keys.cmd remove

title Into the Breach keys for JAWS
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0jaws_keys.ps1" %*
