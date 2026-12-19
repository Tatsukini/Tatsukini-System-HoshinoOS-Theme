# HoshinoOS — reserve a 42px top work-area strip for the top bar via SPI_SETWORKAREA.
# (Windows AppBar SHAppBarMessage proved unreliable across suspend/resume: ABM_NEW began
#  failing with a stale registration; SPI_SETWORKAREA is simple, immediate and persistent.)
# Desktop icons, new windows and maximized windows start at y=42. -Stop restores 0.
param([int]$Height = 42, [switch]$Stop)

$root = 'C:\Users\tatsukini\Desktop\HoshinoOS'
$docs = Join-Path $root 'docs'
$stopFile = Join-Path $docs 'workarea.stop'
$pidFile = Join-Path $docs 'workarea.pid'
$logFile = Join-Path $docs 'workarea.log'
$screenW = 1920
$screenH = 1080

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class HoshinoWorkArea {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    [DllImport("user32.dll", SetLastError = true)] public static extern bool SystemParametersInfo(int action, int param, IntPtr pv, int winIni);
    public static string Get() {
        IntPtr p = Marshal.AllocHGlobal(Marshal.SizeOf(typeof(RECT)));
        try {
            SystemParametersInfo(0x0030, 0, p, 0);
            RECT r = (RECT)Marshal.PtrToStructure(p, typeof(RECT));
            return r.L + "," + r.T + "," + r.R + "," + r.B;
        } finally { Marshal.FreeHGlobal(p); }
    }
    public static bool Set(int top, int width, int height) {
        IntPtr p = Marshal.AllocHGlobal(Marshal.SizeOf(typeof(RECT)));
        try {
            RECT r; r.L = 0; r.T = top; r.R = width; r.B = height;
            Marshal.StructureToPtr(r, p, false);
            return SystemParametersInfo(0x002F, 0, p, 3); // SPI_SETWORKAREA, SPIF_UPDATEINIFILE|SPIF_SENDCHANGE
        } finally { Marshal.FreeHGlobal(p); }
    }
}
"@

if ($Stop) {
    New-Item -ItemType File -Force -Path $stopFile | Out-Null
    Start-Sleep -Milliseconds 900
    if (Test-Path -LiteralPath $pidFile) {
        try { $old = [int](Get-Content -LiteralPath $pidFile -Raw); if ($old -ne $PID) { Get-Process -Id $old -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue } } catch {}
    }
    [HoshinoWorkArea]::Set(0, $screenW, $screenH) | Out-Null
    Remove-Item -LiteralPath $stopFile -Force -ErrorAction SilentlyContinue
    exit 0
}

Remove-Item -LiteralPath $stopFile -Force -ErrorAction SilentlyContinue
Set-Content -LiteralPath $pidFile -Value $PID -Encoding ASCII
[HoshinoWorkArea]::Set($Height, $screenW, $screenH) | Out-Null
Add-Content -LiteralPath $logFile -Value ("[{0}] set top={1} workarea={2} pid={3}" -f (Get-Date -Format 'HH:mm:ss'), $Height, [HoshinoWorkArea]::Get(), $PID) -Encoding UTF8

while (-not (Test-Path -LiteralPath $stopFile)) {
    Start-Sleep -Milliseconds 500
    try {
        $cur = [HoshinoWorkArea]::Get()
        if ($cur -ne ("0," + $Height + "," + $screenW + "," + $screenH)) {
            [HoshinoWorkArea]::Set($Height, $screenW, $screenH) | Out-Null
            Add-Content -LiteralPath $logFile -Value ("[{0}] reapply workarea={1}" -f (Get-Date -Format 'HH:mm:ss'), [HoshinoWorkArea]::Get()) -Encoding UTF8
        }
    } catch {}
}
[HoshinoWorkArea]::Set(0, $screenW, $screenH) | Out-Null
Add-Content -LiteralPath $logFile -Value ("[{0}] released workarea={1}" -f (Get-Date -Format 'HH:mm:ss'), [HoshinoWorkArea]::Get()) -Encoding UTF8
Remove-Item -LiteralPath $pidFile -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $stopFile -Force -ErrorAction SilentlyContinue
