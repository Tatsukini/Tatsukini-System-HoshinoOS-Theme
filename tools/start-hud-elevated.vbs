' HoshinoOS HUD FPS collector - start elevated once (UAC prompt), then hidden.
' Double-click the desktop shortcut "HoshinoOS FPS 采集（管理员）".
Option Explicit
Dim sh
Set sh = CreateObject("Shell.Application")
sh.ShellExecute "powershell.exe", "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""C:\Users\tatsukini\Desktop\HoshinoOS\tools\start-hud-elevated.ps1""", "C:\Users\tatsukini\Desktop\HoshinoOS", "runas", 0
