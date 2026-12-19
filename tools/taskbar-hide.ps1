# HoshinoOS Shell — hide / restore native Windows taskbar (Shell_TrayWnd)
# Used by GlazeWM startup_commands and shutdown_commands. Reversible; no registry changes.
param([ValidateSet('hide','show','toggle')][string]$Action = 'hide')

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class HoshinoTaskbar {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] public struct APPBARDATA { public int cbSize; public IntPtr hWnd; public uint uCallbackMessage; public uint uEdge; public RECT rc; public IntPtr lParam; }
    [DllImport("shell32.dll")] public static extern UIntPtr SHAppBarMessage(uint msg, ref APPBARDATA p);
    [DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Unicode)]
    public static extern IntPtr FindWindow(string lpClassName, string lpWindowName);
    [DllImport("user32.dll", SetLastError=true)]
    public static extern bool ShowWindowAsync(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll", SetLastError=true)]
    public static extern bool IsWindowVisible(IntPtr hWnd);
    // Force the taskbar out of auto-hide / back to its normal bottom slot (y=1032, h=48).
    public static void EnsureShown(IntPtr h) {
        var a = new APPBARDATA();
        a.cbSize = Marshal.SizeOf(typeof(APPBARDATA));
        a.hWnd = h;
        a.lParam = (IntPtr)2; // ABS_ALWAYSONTOP
        SHAppBarMessage(10, ref a); // ABM_SETSTATE
    }
}
"@

$classes = @('Shell_TrayWnd', 'Shell_SecondaryTrayWnd')
foreach ($cls in $classes) {
    # The real Explorer taskbar has an empty title; Zebar's systray helper has a hidden
    # window with CLASS "Shell_TrayWnd" and title "Shell_TrayWnd" — don't touch that one.
    $h = if ($cls -eq 'Shell_TrayWnd') { [HoshinoTaskbar]::FindWindow($cls, '') } else { [HoshinoTaskbar]::FindWindow($cls, $null) }
    if ($h -eq [IntPtr]::Zero) { continue }
    $visible = [HoshinoTaskbar]::IsWindowVisible($h)
    $doHide = switch ($Action) {
        'hide' { $true }
        'show' { $false }
        'toggle' { $visible }
    }
    [HoshinoTaskbar]::ShowWindowAsync($h, $(if ($doHide) { 0 } else { 5 })) | Out-Null
    if (-not $doHide) { [HoshinoTaskbar]::EnsureShown($h) }
}
