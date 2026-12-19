# HoshinoOS - watchdog / health check (run by the "HoshinoOS Watchdog" scheduled task).
# Only repairs what is missing; does NOT kill Zebar / Explorer / running autohide.
# - autohide helper missing  -> start it (elevated via the task)
# - Zebar missing            -> start warmup -> dock -> bar (same order as shell-start)
# - Zebar running, widget gone -> start the missing widget(s)
# - soundd port not listening -> start soundd
# Skips while shell-start/start-shell is in progress to avoid racing a full restart.
$ErrorActionPreference = 'Continue'
$root = 'C:\Users\tatsukini\Desktop\HoshinoOS'
$docs = Join-Path $root 'docs'
$logFile = Join-Path $docs 'watchdog.log'
$zebar = 'C:\Program Files\glzr.io\Zebar\zebar.exe'
$pack = 'hoshinoos'
$safeTemp = 'C:\Users\tatsukini\AppData\Local\Temp'
if (-not (Test-Path -LiteralPath $safeTemp)) { New-Item -ItemType Directory -Force -Path $safeTemp | Out-Null }
$env:TEMP = $safeTemp
$env:TMP = $safeTemp

function Log([string]$m) {
    Add-Content -LiteralPath $logFile -Value ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $m) -Encoding UTF8
}
try {
    if ((Test-Path -LiteralPath $logFile) -and ((Get-Item -LiteralPath $logFile).Length -gt 1048576)) {
        Move-Item -LiteralPath $logFile -Destination ($logFile + '.old') -Force -ErrorAction SilentlyContinue
    }
} catch {}

# Skip if a full shell restart is in progress.
try {
    $shellBusy = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -match 'shell-start\.ps1|start-shell\.ps1' }
    if ($shellBusy) { Log 'skip: shell-start in progress'; exit 0 }
} catch {}

try {
    Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class HoshinoWatch {
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
}
"@ -ErrorAction Stop
} catch { Log ("add-type failed: " + $_.Exception.Message); exit 1 }

$actions = @()

# --- autohide helper ---
$ahPath = Join-Path $root 'tools\topbar-autohide.ps1'
$ahPid = 0
try { $ahPid = [int](Get-Content -LiteralPath (Join-Path $docs 'autohide.pid') -Raw -ErrorAction SilentlyContinue) } catch {}
$ahPidAlive = ($ahPid -gt 0) -and [bool](Get-Process -Id $ahPid -ErrorAction SilentlyContinue)
$ahProcs = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -match '-File.*topbar-autohide\.ps1' -and $_.CommandLine -notlike '*-Stop*' }
$ahCount = @($ahProcs).Count
$ahAlive = $ahPidAlive -or ($ahCount -gt 0)
if (-not $ahAlive) {
    Log 'autohide missing -> starting'
    Start-Process powershell.exe -ArgumentList @('-NoProfile','-WindowStyle','Hidden','-ExecutionPolicy','Bypass','-File',('"' + $ahPath + '"')) -WindowStyle Hidden
    Start-Sleep -Milliseconds 900
    $actions += 'autohide-started'
    try { $ahPid = [int](Get-Content -LiteralPath (Join-Path $docs 'autohide.pid') -Raw -ErrorAction SilentlyContinue) } catch {}
    $ahPidAlive = ($ahPid -gt 0) -and [bool](Get-Process -Id $ahPid -ErrorAction SilentlyContinue)
    $ahAlive = $ahPidAlive
    Log ("autohide after start pid={0} alive={1}" -f $ahPid, $ahAlive)
} elseif ($ahCount -gt 1 -and -not $ahPidAlive) {
    Log ("warning: {0} autohide processes running" -f $ahCount)
}

# --- Zebar widgets ---
$zebarExists = Test-Path -LiteralPath $zebar
if ($zebarExists) {
    $zp = Get-Process zebar -ErrorAction SilentlyContinue
    if (-not $zp) {
        Log 'zebar missing -> starting warmup/dock/bar'
        Start-Process -FilePath $zebar -ArgumentList @('start-widget-preset','--pack',$pack,'--widget-name','warmup','--preset','default') -WindowStyle Hidden
        Start-Sleep -Seconds 3
        Start-Process -FilePath $zebar -ArgumentList @('start-widget-preset','--pack',$pack,'--widget-name','dock','--preset','default') -WindowStyle Hidden
        Start-Sleep -Seconds 2
        Start-Process -FilePath $zebar -ArgumentList @('start-widget-preset','--pack',$pack,'--widget-name','bar','--preset','default') -WindowStyle Hidden
        $actions += 'zebar-started'
    } else {
        $bar = [HoshinoWatch]::FindWindow('Tauri Window', 'Zebar - hoshinoos / bar')
        $dock = [HoshinoWatch]::FindWindow('Tauri Window', 'Zebar - hoshinoos / dock')
        if ($bar -eq [IntPtr]::Zero) {
            Log 'bar window missing -> starting bar'
            Start-Process -FilePath $zebar -ArgumentList @('start-widget-preset','--pack',$pack,'--widget-name','bar','--preset','default') -WindowStyle Hidden
            $actions += 'bar-started'
        }
        if ($dock -eq [IntPtr]::Zero) {
            Log 'dock window missing -> starting dock'
            Start-Process -FilePath $zebar -ArgumentList @('start-widget-preset','--pack',$pack,'--widget-name','dock','--preset','default') -WindowStyle Hidden
            $actions += 'dock-started'
        }
    }
}

# --- soundd (optional) ---
try {
    $listening = Get-NetTCPConnection -LocalPort 57822 -State Listen -ErrorAction SilentlyContinue
    $python = 'C:\Users\tatsukini\AppData\Local\Programs\Python\Python312\python.exe'
    $soundd = Join-Path $root 'daemon\soundd.py'
    if (-not $listening -and (Test-Path -LiteralPath $python) -and (Test-Path -LiteralPath $soundd)) {
        Log 'soundd not listening -> starting'
        Start-Process -FilePath $python -ArgumentList @($soundd, '--startup') -WorkingDirectory (Join-Path $root 'daemon') -WindowStyle Hidden
        $actions += 'soundd-started'
    }
} catch {}

$barV = [HoshinoWatch]::FindWindow('Tauri Window', 'Zebar - hoshinoos / bar')
$dockV = [HoshinoWatch]::FindWindow('Tauri Window', 'Zebar - hoshinoos / dock')
Log ("check: autohide={0} pid={1} pidAlive={2} cmdCount={3} zebarProc={4} barWin={5} dockWin={6} actions={7}" -f $ahAlive, $ahPid, $ahPidAlive, $ahCount, [bool](Get-Process zebar -ErrorAction SilentlyContinue), ($barV -ne [IntPtr]::Zero), ($dockV -ne [IntPtr]::Zero), (($actions -join ',') -replace '^$','none'))
exit 0
