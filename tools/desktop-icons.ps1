# HoshinoOS — reliably hide / show the desktop icon layer (SysListView32).
# Windows 11 25H2 ignores the classic HideIcons registry value here; this hides the actual list view instead.
# Does NOT touch files, registry, wallpaper or desktop double-click behavior.
param([ValidateSet('hide','show')][string]$Action = 'hide')

Add-Type @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class HoshinoDesktopIcons {
    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc cb, IntPtr lParam);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string cls, string title);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr hWnd, int cmd);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);

    public static IntPtr FindDesktopListView() {
        IntPtr found = IntPtr.Zero;
        EnumWindows(delegate(IntPtr top, IntPtr l) {
            if (found != IntPtr.Zero) return false;
            var sb = new StringBuilder(64);
            GetClassName(top, sb, sb.Capacity);
            string cls = sb.ToString();
            if (cls != "Progman" && cls != "WorkerW") return true;
            IntPtr def = FindWindowEx(top, IntPtr.Zero, "SHELLDLL_DefView", null);
            if (def == IntPtr.Zero) return true;
            IntPtr lv = FindWindowEx(def, IntPtr.Zero, "SysListView32", null);
            if (lv != IntPtr.Zero) { found = lv; return false; }
            return true;
        }, IntPtr.Zero);
        return found;
    }
}
"@

$lv = [IntPtr]::Zero
for ($i = 0; $i -lt 20 -and $lv -eq [IntPtr]::Zero; $i++) {
    $lv = [HoshinoDesktopIcons]::FindDesktopListView()
    if ($lv -eq [IntPtr]::Zero) { Start-Sleep -Milliseconds 500 }
}
if ($lv -eq [IntPtr]::Zero) { exit 0 }  # no desktop list view (e.g. early logon) — harmless
[HoshinoDesktopIcons]::ShowWindowAsync($lv, $(if ($Action -eq 'hide') { 0 } else { 5 })) | Out-Null
