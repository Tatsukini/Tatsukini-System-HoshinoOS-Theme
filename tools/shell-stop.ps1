# HoshinoOS Shell — restore native taskbar and close Zebar when GlazeWM exits
$ErrorActionPreference = 'Continue'
$root = 'C:\Users\tatsukini\Desktop\HoshinoOS'
Remove-Item (Join-Path $root 'docs\winbar-mode.on') -Force -ErrorAction SilentlyContinue
# stop sound daemon (specific script only; never kills unrelated Python)
Get-CimInstance Win32_Process -Filter "Name='python.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*HoshinoOS\daemon\soundd.py*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
# stop Win->Flow AHK helper (specific script only)
Get-CimInstance Win32_Process -Filter "Name='AutoHotkey64.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*win-key-flow.ahk*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
# restore the desktop icon layer (if it was hidden)
& (Join-Path $root 'tools\desktop-icons.ps1') -Action show
$autohide = Join-Path $root 'tools\topbar-autohide.ps1'
if (Test-Path -LiteralPath $autohide) { & powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File $autohide -Stop }
# release the 42px top work-area reservation
$workarea = Join-Path $root 'tools\topbar-workarea.ps1'
if (Test-Path -LiteralPath $workarea) { & powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File $workarea -Stop }
Get-Process zebar -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
& (Join-Path $root 'tools\taskbar-hide.ps1') -Action show
