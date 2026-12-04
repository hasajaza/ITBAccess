' ITB Access - launches the speech companion with no visible window.
'
' The mod used to start PowerShell through cmd with start /B, which makes
' the child share the parent console. Into the Breach is a GUI process with
' no console, so Windows created one, and it stayed open for the whole
' session. WScript.Shell.Run with window style 0 starts the companion
' genuinely hidden instead.

Dim sh, here, cmd
Set sh = CreateObject("WScript.Shell")
here = Left(WScript.ScriptFullName, InStrRev(WScript.ScriptFullName, "\"))
cmd = "powershell -NoProfile -ExecutionPolicy Bypass -File """ & here & "speak.ps1"""
sh.Run cmd, 0, False
