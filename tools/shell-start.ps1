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
$startLog = Join-Path $docs 'startup.log'
function Start-Log([string]$m) {
    Add-Content -LiteralPath $startLog -Value ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $m) -Encoding UTF8
}
try {
    if ((Test-Path -LiteralPath $startLog) -and ((Get-Item -LiteralPath $startLog).Length -gt 524288)) {
        Move-Item -LiteralPath $startLog -Destination ($startLog + '.old') -Force -ErrorAction SilentlyContinue
    }
} catch {}
Start-Log ("shell-start begin pid={0} user={1} temp={2}" -f $PID, $env:USERNAME, $env:TEMP)
# Game mode is a per-session override; a fresh shell start (logon / manual task) always resets it.
if (Test-Path -LiteralPath (Join-Path $docs 'game-mode.on')) {
    Remove-Item -LiteralPath (Join-Path $docs 'game-mode.on') -Force -ErrorAction SilentlyContinue
    Start-Log 'game-mode reset on shell start'
}

# Wait for the shell/taskbar to exist (boot race). Up to 30s.
try {
    Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class HoshinoStartup {
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
}
"@ -ErrorAction Stop
} catch { Start-Log ("add-type failed: " + $_.Exception.Message) }
$ready = $false
for ($i = 0; $i -lt 60; $i++) {
    if ((Get-Process explorer -ErrorAction SilentlyContinue) -and ([HoshinoStartup]::FindWindow('Shell_TrayWnd', '') -ne [IntPtr]::Zero)) { $ready = $true; break }
    Start-Sleep -Milliseconds 500
}
Start-Log ("explorer/taskbar ready={0} waitedMs={1}" -f $ready, ($i * 500))

Remove-Item (Join-Path $docs 'winbar-mode.on') -Force -ErrorAction SilentlyContinue
New-Item -ItemType File -Force -Path (Join-Path $docs 'autohide.stop') | Out-Null
Start-Sleep -Milliseconds 1100
Remove-Item (Join-Path $docs 'autohide.stop') -Force -ErrorAction SilentlyContinue
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -match '-File.*topbar-autohide\.ps1' -and $_.CommandLine -notlike '*-Stop*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Get-CimInstance Win32_Process -Filter "Name='AutoHotkey64.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*win-key-*.ahk*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Get-Process zebar -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 500
Start-Log 'old helpers stopped'

# 0b) Apply the HoshinoOS taskbar style (Windhawk Taskbar Styler DockLike + colors,
#     clock format). This runs elevated here, so no UAC prompt is needed.
$applyStyle = Join-Path $root 'tools\apply-taskbar-style.ps1'
$cli = 'C:\Program Files\Windhawk\windhawk-cli.exe'
$whReady = $false
for ($i = 0; $i -lt 40; $i++) {
    if ((Test-Path -LiteralPath $cli) -and (Get-Process windhawk -ErrorAction SilentlyContinue)) { $whReady = $true; break }
    Start-Sleep -Milliseconds 500
}
Start-Log ("windhawk ready={0} waitedMs={1}" -f $whReady, ($i * 500))
if (Test-Path -LiteralPath $applyStyle) {
    $applied = $false
    for ($try = 1; $try -le 3; $try++) {
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $applyStyle
        Start-Sleep -Milliseconds 700
        $modsOut = & $cli mod list 2>&1 | Out-String
        if ($modsOut -match 'windows-11-taskbar-styler\s+\S+\s+enabled') { $applied = $true; break }
        Start-Log ("apply verify failed (attempt {0}); retrying" -f $try)
        Start-Sleep -Seconds 2
    }
    Start-Log ("apply verified={0} attempts={1}" -f $applied, $try)
} else {
    Start-Log 'apply-taskbar-style.ps1 missing'
}

# 1) v0.25: do NOT call taskbar-hide.ps1 -Action show here. That script calls ShowWindow +
#    ABM_SETSTATE(ABS_ALWAYSONTOP), which would turn off Windows taskbar auto-hide and bring
#    back the 1032 work area. With auto-hide enabled (StuckRects3 Settings[8]=3) Windows itself
#    keeps workarea 0..1080 and hides the taskbar; autohide only toggles its layered alpha
#    (alpha 255 while Start menu is open, alpha 0 otherwise).
Start-Log 'taskbar-hide skipped (taskbar auto-hide -> native workarea 1080)'

# 2) launch Zebar widgets. Zebar 3.3.1 can leave the FIRST WebView blank on startup,
#    so open a 1x1 transparent warmup widget first, then dock, then the top bar.
if (Test-Path -LiteralPath $zebar) {
    Start-ZebarWidget 'warmup'
    Start-Sleep -Seconds 3
    Start-ZebarWidget 'dock'
    Start-Sleep -Seconds 2
    Start-ZebarWidget 'bar'
    Start-ZebarWidget 'hud'
    Start-Log 'zebar widgets launched (warmup, dock, bar, hud)'
}

# 3) start the local sound event bus (HoshinoOS Sound Bus) if not already listening.
$python = 'C:\Users\tatsukini\AppData\Local\Programs\Python\Python312\python.exe'
$soundd = Join-Path $root 'daemon\soundd.py'
$listening = Get-NetTCPConnection -LocalPort 57822 -State Listen -ErrorAction SilentlyContinue
if ((Test-Path -LiteralPath $python) -and (Test-Path -LiteralPath $soundd) -and -not $listening) {
    Start-Process -FilePath $python -ArgumentList @($soundd, '--startup') -WorkingDirectory (Join-Path $root 'daemon') -WindowStyle Hidden
    Start-Log 'soundd started'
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
    Where-Object { $_.CommandLine -match '-File.*topbar-autohide\.ps1' -and $_.CommandLine -notlike '*-Stop*' }
if (-not $autohideRunning) {
    $runner = Join-Path $root 'tools\run-hidden.vbs'
    if (Test-Path -LiteralPath $runner) {
        Start-Process wscript.exe -ArgumentList @('//B','//Nologo',$runner,$autohide) -WindowStyle Hidden
    } else {
        Start-Process powershell.exe -ArgumentList @('-NoProfile','-WindowStyle','Hidden','-ExecutionPolicy','Bypass','-File',('"' + $autohide + '"')) -WindowStyle Hidden
    }
    Start-Sleep -Milliseconds 900
}
$ahPid = Get-Content -LiteralPath (Join-Path $docs 'autohide.pid') -ErrorAction SilentlyContinue
$ahAlive = [bool](Get-Process -Id ([int]$ahPid) -ErrorAction SilentlyContinue)
Start-Log ("autohide requested (wasRunning={0}) pid={1} alive={2}" -f [bool]$autohideRunning, $ahPid, $ahAlive)
Start-Log 'shell-start done'
