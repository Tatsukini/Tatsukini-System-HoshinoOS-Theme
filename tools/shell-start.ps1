# HoshinoOS Shell — started by GlazeWM startup_commands (also safe to run manually)
$ErrorActionPreference = 'Continue'
$root = 'C:\Users\tatsukini\Desktop\HoshinoOS'
$zebar = 'C:\Program Files\glzr.io\Zebar\zebar.exe'
$pack = 'hoshinoos'

# At boot TEMP may point to O:\Temp before that drive is ready, which makes Add-Type fail
# with "system cannot find the path specified". Use a guaranteed local temp for all helpers.
$safeTemp = 'C:\Users\tatsukini\AppData\Local\Temp'
if (-not (Test-Path -LiteralPath $safeTemp)) { New-Item -ItemType Directory -Force -Path $safeTemp | Out-Null }
$env:TEMP = $safeTemp
$env:TMP = $safeTemp

function Start-ZebarWidget([string]$name) {
    Start-Process -FilePath $zebar -ArgumentList @('start-widget-preset','--pack',$pack,'--widget-name',$name,'--preset','default') -WindowStyle Hidden
}

# 0) Make repeated runs idempotent: stop previous HoshinoOS autohide helper, Zebar
#    widgets and Win-key AHK first (this script runs elevated from the Shell task).
$docs = Join-Path $root 'docs'
Remove-Item (Join-Path $docs 'winbar-mode.on') -Force -ErrorAction SilentlyContinue
New-Item -ItemType File -Force -Path (Join-Path $docs 'autohide.stop') | Out-Null
Start-Sleep -Milliseconds 1100
Remove-Item (Join-Path $docs 'autohide.stop') -Force -ErrorAction SilentlyContinue
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*topbar-autohide.ps1*' -and $_.CommandLine -notlike '*-Stop*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Get-CimInstance Win32_Process -Filter "Name='AutoHotkey64.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*win-key-*.ahk*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Get-Process zebar -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 500

# 0b) Apply the HoshinoOS taskbar style (Windhawk Taskbar Styler DockLike + colors,
#     clock format). This runs elevated here, so no UAC prompt is needed.
$applyStyle = Join-Path $root 'tools\apply-taskbar-style.ps1'
if (Test-Path -LiteralPath $applyStyle) { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $applyStyle }

# 1) show the native Windows bar (styled HoshinoOS via Windhawk). It is shown together with
#    the regular dock when no window is maximized and auto-hides on maximize (autohide).
& (Join-Path $root 'tools\taskbar-hide.ps1') -Action show

# 2) launch Zebar widgets. Zebar 3.3.1 can leave the FIRST WebView blank on startup,
#    so open a 1x1 transparent warmup widget first, then dock, then the top bar.
if (Test-Path -LiteralPath $zebar) {
    Start-ZebarWidget 'warmup'
    Start-Sleep -Seconds 3
    Start-ZebarWidget 'dock'
    Start-Sleep -Seconds 2
    Start-ZebarWidget 'bar'
}

# 3) start the local sound event bus (HoshinoOS Sound Bus) if not already listening.
$python = 'C:\Users\tatsukini\AppData\Local\Programs\Python\Python312\python.exe'
$soundd = Join-Path $root 'daemon\soundd.py'
$listening = Get-NetTCPConnection -LocalPort 57822 -State Listen -ErrorAction SilentlyContinue
if ((Test-Path -LiteralPath $python) -and (Test-Path -LiteralPath $soundd) -and -not $listening) {
    Start-Process -FilePath $python -ArgumentList @($soundd, '--startup') -WorkingDirectory (Join-Path $root 'daemon') -WindowStyle Hidden
}

# 4) Win key -> native styled Start menu (disable-windows-shortcuts is disabled by
#    apply-taskbar-style.ps1). Flow Launcher stays on Alt+Space. No AHK helper.

# 5) show the desktop icon layer: bottom space is freed (dock auto-hides; big bar only on
#    Win) and the top bar hides itself whenever a window occupies the top strip.
& (Join-Path $root 'tools\desktop-icons.ps1') -Action show

# 6) auto-hide: top bar + dual bottom bars (regular dock + styled Windows bar) together;
#    cursor reveal with dwell/grace; full-screen fit when bottom bars are hidden on maximize.
$autohide = Join-Path $root 'tools\topbar-autohide.ps1'
$autohideRunning = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*topbar-autohide.ps1*' -and $_.CommandLine -notlike '*-Stop*' }
if (-not $autohideRunning) {
    Start-Process powershell.exe -ArgumentList @('-NoProfile','-WindowStyle','Hidden','-ExecutionPolicy','Bypass','-File',('"' + $autohide + '"')) -WindowStyle Hidden
    Start-Sleep -Milliseconds 400
}
