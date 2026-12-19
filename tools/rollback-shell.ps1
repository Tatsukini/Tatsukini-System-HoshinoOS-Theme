# HoshinoOS Shell — rollback UI shell / titlebar mods to native Windows look
# Run as administrator (right-click -> Run with PowerShell, or elevated pwsh).
$ErrorActionPreference = 'Continue'
$root = 'C:\Users\tatsukini\Desktop\HoshinoOS'
$cli = 'C:\Program Files\Windhawk\windhawk-cli.exe'
Remove-Item (Join-Path $root 'docs\winbar-mode.on') -Force -ErrorAction SilentlyContinue

Write-Host '[1/8] Stopping HoshinoOS Sound Bus (specific script only)...'
Get-CimInstance Win32_Process -Filter "Name='python.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*HoshinoOS\daemon\soundd.py*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

Write-Host '[2/8] Stopping Win->Flow AHK helper...'
Get-CimInstance Win32_Process -Filter "Name='AutoHotkey64.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*win-key-flow.ahk*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

Write-Host '[3/8] Releasing AppBar top work-area reservation & showing desktop icons...'
$autohide = Join-Path $root 'tools\topbar-autohide.ps1'
$workarea = Join-Path $root 'tools\topbar-workarea.ps1'
if (Test-Path -LiteralPath $autohide) { & powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File $autohide -Stop }
if (Test-Path -LiteralPath $workarea) { & powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File $workarea -Stop }
& (Join-Path $root 'tools\desktop-icons.ps1') -Action show

Write-Host '[4/8] Stopping Zebar...'
Get-Process zebar -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

Write-Host '[5/8] Restoring native taskbar...'
& (Join-Path $root 'tools\taskbar-hide.ps1') -Action show

Write-Host '[6/8] Stopping GlazeWM...'
Get-Process glazewm,glazewm-watcher -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

Write-Host '[7/8] Removing logon task...'
try { Unregister-ScheduledTask -TaskName 'HoshinoOS Shell' -Confirm:$false -ErrorAction Stop } catch { Write-Host "  (task not present: $($_.Exception.Message))" }

Write-Host '[8/8] Disabling v0.3 Windhawk UI mods & re-enabling Taskbar Styler...'
foreach ($m in @('caption-buttons-customizer','auto-custom-titlebar-colors','windows-11-file-explorer-styler','remove-shortcut-arrows','disable-windows-shortcuts')) {
    & $cli mod disable $m 2>&1 | Out-Null
}
& $cli mod enable windows-11-taskbar-styler 2>&1 | Out-Null

Write-Host ''
Write-Host 'Done. Native taskbar, standard caption buttons, Start menu and desktop icons restored;'
Write-Host 'GlazeWM/Zebar/soundd/AHK/AppBar stopped; HoshinoOS Shell logon task removed.'
Write-Host 'Note: WezTerm + Hoshino Gallery + wallpaper rotation task (HoshinoOS Wallpaper) are kept;'
Write-Host 'stop/remove those separately if you want a completely stock shell.'
