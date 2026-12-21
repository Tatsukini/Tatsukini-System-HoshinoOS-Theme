' HoshinoOS silent launcher (v0.21)
' Usage: wscript.exe //B //Nologo run-hidden.vbs "C:\path\script.ps1" [args...]
' Starts PowerShell with a hidden window (no console flash for scheduler tasks).
Option Explicit
Dim sh, i, cmd
Set sh = CreateObject("WScript.Shell")
If WScript.Arguments.Count = 0 Then WScript.Quit 2
cmd = "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & WScript.Arguments(0) & """"
For i = 1 To WScript.Arguments.Count - 1
    cmd = cmd & " """ & WScript.Arguments(i) & """"
Next
sh.Run cmd, 0, True
