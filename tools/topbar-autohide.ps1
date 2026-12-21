# HoshinoOS - v0.11 (2026-12-20)
#   * Big Windows bar (styled native taskbar): visible ONLY while the Start menu is open
#     (Win key opens Start natively; Win again / click outside closes Start -> big bar hides
#     and the regular dock comes back). While the big bar is visible the regular dock is
#     forced hidden and bottom-edge hover cannot summon it.
#   * Big bar hidden: normal (non-maximized) app windows whose bottom sits on the 1032
#     work-area edge are extended to the full 1080 bottom (fills the 48px AppBar slot, no
#     blank strip); maximized windows are fitted to 0..1080. With the big bar visible they
#     are fitted to 0..1032 and the taskbar overlays the bottom 48px.
#   * Top bar: hidden if any window is maximized OR any normal window overlaps the top 42px
#     region; shown when the cursor is at the very top, OR when there is no maximized window
#     and no normal window in the top region. Revealed-by-edge stays while in the top zone /
#     a menu is open, with 450ms grace.
#   * Regular dock: original rules - visible when no window is maximized; on maximize only
#     when the cursor reaches the bottom edge (stays in bottom zone / open menu; 450ms grace).
#     It lives at 928..1032, above the big bar.
#   * Win key: native Start menu restored (disable-windows-shortcuts is disabled). Flow stays
#     Alt+Space. No AHK, no mode flag, no winrail filler.
param([switch]$Stop)

$root = 'C:\Users\tatsukini\Desktop\HoshinoOS'
$docs = Join-Path $root 'docs'
$stopFile = Join-Path $docs 'autohide.stop'
$pidFile = Join-Path $docs 'autohide.pid'
$logFile = Join-Path $docs 'autohide.log'
$dwellMs = 450
$pollMs = 80
$gameModeFile = Join-Path $docs 'game-mode.on'
$hudOffFile = Join-Path $docs 'hud.off'

# v0.21: logging must NEVER kill the helper. All log writes go through this safe wrapper.
function Write-Log([string]$m) {
    try { Add-Content -LiteralPath $logFile -Value ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $m) -Encoding UTF8 -ErrorAction Stop } catch {}
}

if ($Stop) {
    New-Item -ItemType File -Force -Path $stopFile | Out-Null
    Start-Sleep -Milliseconds 900
    if (Test-Path -LiteralPath $pidFile) {
        try { $old = [int](Get-Content -LiteralPath $pidFile -Raw); if ($old -ne $PID) { Get-Process -Id $old -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue } } catch {}
    }
    Remove-Item -LiteralPath $stopFile -Force -ErrorAction SilentlyContinue
    exit 0
}

Remove-Item -LiteralPath $stopFile -Force -ErrorAction SilentlyContinue
$safeTemp = 'C:\Users\tatsukini\AppData\Local\Temp'
if (-not (Test-Path -LiteralPath $safeTemp)) { New-Item -ItemType Directory -Force -Path $safeTemp | Out-Null }
$env:TEMP = $safeTemp
$env:TMP = $safeTemp
try {
Add-Type @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class HoshinoAutoHide {
    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] public struct APPBARDATA { public int cbSize; public IntPtr hWnd; public uint uCallbackMessage; public uint uEdge; public RECT rc; public IntPtr lParam; }
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc cb, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int index);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int index, int value);
    [DllImport("user32.dll")] public static extern bool SetLayeredWindowAttributes(IntPtr h, uint key, byte alpha, uint flags);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
    [DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr h, int cmd);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
    [DllImport("user32.dll")] public static extern int GetSystemMetrics(int n);
    [DllImport("user32.dll")] public static extern bool SystemParametersInfo(int action, int param, out RECT rect, int winIni);
    [DllImport("user32.dll", SetLastError = true)] public static extern bool SystemParametersInfo(int action, int param, IntPtr pv, int winIni);
    [DllImport("shell32.dll")] public static extern UIntPtr SHAppBarMessage(uint msg, ref APPBARDATA p);
    [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr hwnd, int attr, out int value, int size);

    static readonly string[] Games = { "cs2", "csgo", "tslgame", "tslgame_be", "pubg", "execgame", "valheim", "r5apex", "eldenring", "Minecraft.Windows", "javaw", "RobloxPlayerBeta", "GenshinImpact", "YuanShen", "StarRail", "ZenlessZoneZero", "Overwatch", "VALORANT-Win64-Shipping", "DeltaForce", "dota2", "League of Legends", "LeagueClientUx" };

    static bool SkipClass(string cls) {
        return cls == "Progman" || cls == "WorkerW" || cls == "Shell_TrayWnd" || cls == "Shell_SecondaryTrayWnd" || cls == "Tauri Window" || cls == "Shell_InputSwitchTopLevelWindow";
    }
    // Skip shell/IME processes (do NOT skip UWP apps such as Settings / SystemSettings).
    static bool SkipProcess(uint pid) {
        try {
            string pn = System.Diagnostics.Process.GetProcessById((int)pid).ProcessName;
            return pn == "StartMenuExperienceHost" || pn == "SearchHost" || pn == "ShellExperienceHost" || pn == "TextInputHost" || pn == "LockApp" || pn == "TabTip";
        } catch { return false; }
    }
    // UWP apps stay IsWindowVisible=true after closing but are DWM-cloaked.
    static bool Cloaked(IntPtr h) {
        try { int c; if (DwmGetWindowAttribute(h, 14, out c, 4) == 0 && c != 0) return true; } catch {}
        return false;
    }

    public static bool HasMaximizedWindow() {
        int sw = GetSystemMetrics(0), sh = GetSystemMetrics(1);
        bool found = false;
        EnumWindows(delegate(IntPtr h, IntPtr l) {
            if (found) return false;
            if (!IsWindowVisible(h) || IsIconic(h)) return true;
            if (Cloaked(h)) return true;
            uint pid0; GetWindowThreadProcessId(h, out pid0); if (SkipProcess(pid0)) return true;
            var cb = new StringBuilder(128); GetClassName(h, cb, cb.Capacity);
            if (SkipClass(cb.ToString())) return true;
            var tb = new StringBuilder(256); GetWindowText(h, tb, tb.Capacity);
            if (tb.ToString() == "HoshinoOS TopBar AppBar") return true;
            if (IsZoomed(h)) { found = true; return false; }
            RECT r; GetWindowRect(h, out r);
            if (r.Right - r.Left >= sw - 2 && r.Bottom - r.Top >= sh - 2) { found = true; return false; }
            return true;
        }, IntPtr.Zero);
        return found;
    }

    public static bool GameForeground() {
        try {
            IntPtr fg = GetForegroundWindow();
            uint pid; GetWindowThreadProcessId(fg, out pid);
            if (pid == 0) return false;
            string pn = System.Diagnostics.Process.GetProcessById((int)pid).ProcessName.ToLower();
            foreach (var g in Games) if (pn == g.ToLower()) return true;
        } catch {}
        return false;
    }

    public static bool MenuOpen() { IntPtr h = FindWindow("#32768", null); return h != IntPtr.Zero && IsWindowVisible(h); }

    // v0.21: global game-mode hotkey (Ctrl+Alt+G / Ctrl+Alt+Shift+G) handled in the loop.
    [DllImport("user32.dll", SetLastError = true)] public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);
    [StructLayout(LayoutKind.Sequential)] public struct MSG { public IntPtr hwnd; public uint message; public IntPtr wParam; public IntPtr lParam; public uint time; public POINT pt; }
    [DllImport("user32.dll")] public static extern bool PeekMessage(out MSG lpMsg, IntPtr hWnd, uint wMsgFilterMin, uint wMsgFilterMax, uint wRemoveMsg);
    public const int HOTKEY_GAME = 0x484F;
    public const int HOTKEY_GAME_ALT = 0x4850;
    public const int HOTKEY_HUD = 0x4851;
    public static bool RegisterGameHotkey() {
        bool a = RegisterHotKey(IntPtr.Zero, HOTKEY_GAME, 0x4003, 0x47);      // Ctrl+Alt+G
        bool b = RegisterHotKey(IntPtr.Zero, HOTKEY_GAME_ALT, 0x4007, 0x47); // Ctrl+Alt+Shift+G
        return a || b;
    }
    public static bool RegisterHudHotkey() {
        return RegisterHotKey(IntPtr.Zero, HOTKEY_HUD, 0x4008, 0x47); // Win+G (MOD_WIN | MOD_NOREPEAT)
    }
    // Win+G is reserved by Windows/Game Bar (RegisterHotKey -> 1409), so intercept it with a
    // low-level keyboard hook. Win alone still opens Start natively; Win+G is swallowed and toggles HUD.
    [DllImport("user32.dll", SetLastError = true)] public static extern IntPtr SetWindowsHookEx(int idHook, LowLevelKeyboardProc lpfn, IntPtr hMod, uint dwThreadId);
    [DllImport("user32.dll")] public static extern bool UnhookWindowsHookEx(IntPtr hhk);
    [DllImport("user32.dll")] public static extern IntPtr CallNextHookEx(IntPtr hhk, int nCode, IntPtr wParam, IntPtr lParam);
    [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int vKey);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr GetModuleHandle(string lpModuleName);
    public delegate IntPtr LowLevelKeyboardProc(int nCode, IntPtr wParam, IntPtr lParam);
    [StructLayout(LayoutKind.Sequential)] public struct KBDLLHOOKSTRUCT { public uint vkCode; public uint scanCode; public uint flags; public uint time; public IntPtr dwExtraInfo; }
    static LowLevelKeyboardProc _hookProc;
    static IntPtr _hookHandle = IntPtr.Zero;
    static bool _gDown = false, _swallowWinUp = false, _hudToggleReq = false, _gameToggleReq = false, _gameChord = false, _ctrlDown = false, _altDown = false, _winDown = false;
    static IntPtr _KeyboardHook(int nCode, IntPtr wParam, IntPtr lParam) {
        if (nCode >= 0) {
            var k = (KBDLLHOOKSTRUCT)Marshal.PtrToStructure(lParam, typeof(KBDLLHOOKSTRUCT));
            int msg = wParam.ToInt32();
            bool down = (msg == 0x0100 || msg == 0x0104);
            bool up = (msg == 0x0101 || msg == 0x0105);
            if (k.vkCode == 0x5B || k.vkCode == 0x5C) { // LWIN / RWIN
                if (down) _winDown = true;
                if (up) {
                    if (_swallowWinUp) { _winDown = false; _swallowWinUp = false; return (IntPtr)1; }
                    _winDown = false;
                }
                return CallNextHookEx(_hookHandle, nCode, wParam, lParam);
            }
            if (k.vkCode == 0x11 || k.vkCode == 0xA2 || k.vkCode == 0xA3) { _ctrlDown = down; return CallNextHookEx(_hookHandle, nCode, wParam, lParam); }
            if (k.vkCode == 0x12 || k.vkCode == 0xA4 || k.vkCode == 0xA5) { _altDown = down; return CallNextHookEx(_hookHandle, nCode, wParam, lParam); }
            if (k.vkCode == 0x47) { // G
                if (down) {
                    bool winNow = _winDown;
                    if (winNow) {
                        if (!_gDown) _hudToggleReq = true;
                        _gDown = true; _swallowWinUp = true;
                        return (IntPtr)1;
                    }
                    bool ctrlNow = _ctrlDown || ((GetAsyncKeyState(0x11) & 0x8000) != 0) || ((GetAsyncKeyState(0xA2) & 0x8000) != 0) || ((GetAsyncKeyState(0xA3) & 0x8000) != 0);
                    bool altNow = _altDown || ((GetAsyncKeyState(0x12) & 0x8000) != 0) || ((GetAsyncKeyState(0xA4) & 0x8000) != 0) || ((GetAsyncKeyState(0xA5) & 0x8000) != 0);
                    if (ctrlNow && altNow) {
                        if (!_gDown) _gameToggleReq = true;
                        _gDown = true; _gameChord = true;
                        return (IntPtr)1;
                    }
                } else if (up) {
                    if (_gDown) {
                        bool swallow = _swallowWinUp || _gameChord;
                        _gDown = false;
                        if (_gameChord) _gameChord = false;
                        if (swallow) return (IntPtr)1;
                    }
                }
            }
        }
        return CallNextHookEx(_hookHandle, nCode, wParam, lParam);
    }
    public static bool InstallHudKeyHook() {
        _hookProc = _KeyboardHook;
        _hookHandle = SetWindowsHookEx(13, _hookProc, GetModuleHandle(null), 0); // WH_KEYBOARD_LL
        return _hookHandle != IntPtr.Zero;
    }
    public static bool ConsumeHudToggle() { bool v = _hudToggleReq; _hudToggleReq = false; return v; }
    public static bool ConsumeGameToggle() { bool v = _gameToggleReq; _gameToggleReq = false; return v; }
    // bit 1 = game-mode toggle hotkey, bit 2 = HUD mask toggle hotkey (Win+G)
    public static int PollHotkeys() {
        MSG m; int mask = 0;
        while (PeekMessage(out m, IntPtr.Zero, 0, 0, 1)) {
            int id = m.wParam.ToInt32();
            if (m.message == 0x0312) {
                if (id == HOTKEY_GAME || id == HOTKEY_GAME_ALT) mask |= 1;
                if (id == HOTKEY_HUD) mask |= 2;
            }
        }
        if (ConsumeGameToggle()) mask |= 1;
        if (ConsumeHudToggle()) mask |= 2;
        return mask;
    }

    public static int[] Cursor() { POINT p; if (!GetCursorPos(out p)) return new int[] { -1, -1 }; return new int[] { p.X, p.Y }; }
    public static bool CursorAtTop(int edge) { int[] p = Cursor(); return p[0] >= 0 && p[1] <= edge; }
    public static bool CursorAtBottom(int edge) { int[] p = Cursor(); return p[0] >= 0 && p[1] >= GetSystemMetrics(1) - 1 - edge; }

    public static int[] DockRect() {
        IntPtr h = FindWindow("Tauri Window", "Zebar - hoshinoos / dock");
        RECT r;
        if (h != IntPtr.Zero && GetWindowRect(h, out r)) return new int[] { r.Left, r.Top, r.Right, r.Bottom };
        return new int[] { 742, 928, 1178, 1032 };
    }

    // Start menu (Win key / Start button) is open -> show the big Windows bar.
    public static bool StartMenuVisible() {
        bool found = false;
        EnumWindows(delegate(IntPtr h, IntPtr l) {
            if (found) return false;
            if (!IsWindowVisible(h)) return true;
            if (Cloaked(h)) return true;
            uint pid; GetWindowThreadProcessId(h, out pid);
            try {
                string pn = System.Diagnostics.Process.GetProcessById((int)pid).ProcessName;
                if (pn == "StartMenuExperienceHost" || pn == "SearchHost") { found = true; return false; }
            } catch {}
            return true;
        }, IntPtr.Zero);
        return found;
    }
    // This Windows 11 build opens the Start/search panel under SearchHost (title "搜索")
    // and that process becomes the foreground window. Fallback for when its window is not
    // enumerated as a regular visible top-level window.
    public static bool StartHostForeground() {
        try {
            IntPtr fg = GetForegroundWindow();
            uint pid; GetWindowThreadProcessId(fg, out pid);
            if (pid == 0) return false;
            string pn = System.Diagnostics.Process.GetProcessById((int)pid).ProcessName;
            return pn == "SearchHost" || pn == "StartMenuExperienceHost";
        } catch { return false; }
    }

    // Any visible normal (non-maximized) app window overlapping the top `height` pixels?
    public static bool TopRegionBlocked(int height) {
        int sw = GetSystemMetrics(0);
        bool blocked = false;
        EnumWindows(delegate(IntPtr h, IntPtr l) {
            if (blocked) return false;
            if (!IsWindowVisible(h) || IsIconic(h) || IsZoomed(h)) return true;
            if (Cloaked(h)) return true;
            uint pid0; GetWindowThreadProcessId(h, out pid0); if (SkipProcess(pid0)) return true;
            var cb = new StringBuilder(128); GetClassName(h, cb, cb.Capacity);
            if (SkipClass(cb.ToString())) return true;
            var tb = new StringBuilder(256); GetWindowText(h, tb, tb.Capacity);
            if (tb.Length == 0 || tb.ToString() == "HoshinoOS TopBar AppBar") return true;
            int ex = GetWindowLong(h, -20);
            if ((ex & 0x80) != 0) return true; // WS_EX_TOOLWINDOW
            RECT r; GetWindowRect(h, out r);
            if (r.Right - r.Left >= sw - 2 && r.Bottom - r.Top >= 1000) return true;
            if (r.Right > 0 && r.Left < sw && r.Top < height && r.Bottom > 0) { blocked = true; return false; }
            return true;
        }, IntPtr.Zero);
        return blocked;
    }

    // Stretch ordinary windows whose bottom rests on the 1032 work-area edge down to toY.
    public static int ExtendWindowsToBottom(int fromY, int toY) {
        int count = 0;
        EnumWindows(delegate(IntPtr h, IntPtr l) {
            if (!IsWindowVisible(h) || IsIconic(h) || IsZoomed(h)) return true;
            if (Cloaked(h)) return true;
            uint pid0; GetWindowThreadProcessId(h, out pid0); if (SkipProcess(pid0)) return true;
            var cb = new StringBuilder(128); GetClassName(h, cb, cb.Capacity);
            if (SkipClass(cb.ToString())) return true;
            var tb = new StringBuilder(256); GetWindowText(h, tb, tb.Capacity);
            if (tb.Length == 0) return true;
            RECT r; GetWindowRect(h, out r);
            int w = r.Right - r.Left, ht = r.Bottom - r.Top;
            if (w < 300 || ht < 250) return true;
            if (r.Bottom >= 1000 && r.Bottom <= toY - 2 && r.Top < 900) {
                if (SetWindowPos(h, IntPtr.Zero, r.Left, r.Top, w, toY - r.Top, 0x0014)) count++;
            }
            return true;
        }, IntPtr.Zero);
        return count;
    }

    static void RaiseTopmost(IntPtr h) { if (h != IntPtr.Zero) SetWindowPos(h, (IntPtr)(-1), 0, 0, 0, 0, 0x0013); }
    public static void ShowBar(bool show) { IntPtr h = FindWindow("Tauri Window", "Zebar - hoshinoos / bar"); if (h != IntPtr.Zero) ShowWindowAsync(h, show ? 4 : 0); }
    public static void ShowDock(bool show) {
        IntPtr h = FindWindow("Tauri Window", "Zebar - hoshinoos / dock");
        if (h != IntPtr.Zero) { ShowWindowAsync(h, show ? 4 : 0); if (show) RaiseTopmost(h); }
    }
    // v0.23 game HUD overlay (Zebar hud widget). Top-right, click-through, no focus.
    public static void ShowHud(bool show) {
        IntPtr h = FindWindow("Tauri Window", "Zebar - hoshinoos / hud");
        if (h == IntPtr.Zero) return;
        if (show) {
            int ex = GetWindowLong(h, -20);
            SetWindowLong(h, -20, ex | 0x20 | 0x08000000); // WS_EX_TRANSPARENT | WS_EX_NOACTIVATE
            SetWindowPos(h, (IntPtr)(-1), 1606, 14, 300, 104, 0x0010); // topmost, no activate, move+size
            ShowWindowAsync(h, 4);
            RaiseTopmost(h);
        } else {
            ShowWindowAsync(h, 0);
        }
    }

    // Real Explorer taskbar: empty title (Zebar's fake helper window has title Shell_TrayWnd).
    public static bool TaskbarVisible() { IntPtr h = FindWindow("Shell_TrayWnd", ""); return h != IntPtr.Zero && IsWindowVisible(h); }
    public static bool TaskbarLayered() { IntPtr h = FindWindow("Shell_TrayWnd", ""); return h != IntPtr.Zero && (GetWindowLong(h, -20) & 0x80000) != 0; }
    public static int TaskbarHeight() {
        IntPtr h = FindWindow("Shell_TrayWnd", "");
        if (h == IntPtr.Zero || !IsWindowVisible(h)) return 0;
        RECT r;
        if (GetWindowRect(h, out r)) return r.Bottom - r.Top;
        return 48;
    }
    public static bool EnsureTaskbarVisible() {
        IntPtr h = FindWindow("Shell_TrayWnd", "");
        if (h == IntPtr.Zero || !IsWindowVisible(h)) return false;
        RECT r;
        if (!GetWindowRect(h, out r)) return false;
        if (r.Top < GetSystemMetrics(1) - 8) return false;
        var a = new APPBARDATA();
        a.cbSize = Marshal.SizeOf(typeof(APPBARDATA));
        a.hWnd = h;
        a.lParam = (IntPtr)2;
        SHAppBarMessage(10, ref a);
        return true;
    }
    public static void ShowWinbar(bool show) {
        IntPtr h = FindWindow("Shell_TrayWnd", "");
        if (h == IntPtr.Zero) return;
        if (show) {
            // v0.20: keep WS_EX_LAYERED and never call ShowWindow here. Repeatedly removing
            // WS_EX_LAYERED + ShowWindowAsync(5) eventually blanks the taskbar XAML in this
            // session (big bar disappears while the window still reports visible). Instead,
            // keep the already-rendered layered surface alive and just make it opaque and
            // clickable: alpha 0 -> 255, clear WS_EX_TRANSPARENT.
            int ex = GetWindowLong(h, -20);
            SetWindowLong(h, -20, (ex | 0x80000) & ~0x20);
            SetLayeredWindowAttributes(h, 0, 255, 2); // LWA_ALPHA, alpha 255
        } else {
            // Hide by making the rendered taskbar fully transparent and click-through.
            int ex = GetWindowLong(h, -20);
            SetWindowLong(h, -20, ex | 0x80020); // WS_EX_LAYERED | WS_EX_TRANSPARENT
            SetLayeredWindowAttributes(h, 0, 0, 2); // LWA_ALPHA, alpha 0
        }
    }

    public static string WorkArea() { RECT r; SystemParametersInfo(0x0030, 0, out r, 0); return r.Left + "," + r.Top + "," + r.Right + "," + r.Bottom; }
    public static bool SetWorkArea(int top, int bottom) {
        IntPtr p = Marshal.AllocHGlobal(Marshal.SizeOf(typeof(RECT)));
        try {
            RECT r; r.Left = 0; r.Top = top; r.Right = GetSystemMetrics(0); r.Bottom = bottom;
            Marshal.StructureToPtr(r, p, false);
            return SystemParametersInfo(0x002F, 0, p, 3);
        } finally { Marshal.FreeHGlobal(p); }
    }

    public static int FitMaximizedWindows(int workTop, int workBottom) {
        int sw = GetSystemMetrics(0);
        int count = 0;
        EnumWindows(delegate(IntPtr h, IntPtr l) {
            if (!IsWindowVisible(h) || !IsZoomed(h)) return true;
            if (Cloaked(h)) return true;
            uint pid0; GetWindowThreadProcessId(h, out pid0); if (SkipProcess(pid0)) return true;
            var cb = new StringBuilder(128); GetClassName(h, cb, cb.Capacity);
            if (SkipClass(cb.ToString())) return true;
            SetWindowPos(h, IntPtr.Zero, 0, workTop, sw, workBottom - workTop, 0x0034);
            count++;
            return true;
        }, IntPtr.Zero);
        return count;
    }
    // Windows snaps a true maximized (WS_MAXIMIZE) window back to the 1032 AppBar work area,
    // leaving a blank strip even if we SetWindowPos it to 1080. Convert each zoomed window
    // into an ordinary window covering the full 0..1080 screen instead. HasMaximizedWindow()
    // already treats a screen-sized ordinary window as "maximized" for the bar/dock rules.
    public static int FillMaximizedWindows(int fullHeight) {
        int sw = GetSystemMetrics(0);
        int count = 0;
        EnumWindows(delegate(IntPtr h, IntPtr l) {
            if (!IsWindowVisible(h) || !IsZoomed(h)) return true;
            if (Cloaked(h)) return true;
            var cb = new StringBuilder(128); GetClassName(h, cb, cb.Capacity);
            if (SkipClass(cb.ToString())) return true;
            uint pid0; GetWindowThreadProcessId(h, out pid0); if (SkipProcess(pid0)) return true;
            ShowWindowAsync(h, 9); // SW_RESTORE
            System.Threading.Thread.Sleep(140);
            SetWindowPos(h, IntPtr.Zero, 0, 0, sw, fullHeight, 0x0014); // NOSIZE? no: NOZORDER|NOACTIVATE
            count++;
            return true;
        }, IntPtr.Zero);
        return count;
    }
}
"@ -ErrorAction Stop
} catch {
    try { Add-Content -LiteralPath (Join-Path $docs '_typeerr.log') -Value ($_ | Out-String) -Encoding UTF8 } catch {}
    throw
}

Set-Content -LiteralPath $pidFile -Value $PID -Encoding ASCII
$lastAppliedBar = $null
$lastAppliedDock = $null
$lastBigBar = $null
$barShown = $false
$dockShown = $false
$bigBarShown = $false
$barLeaveSince = $null
$dockLeaveSince = $null
$lastWork = ''
$lastWorkTry = [DateTime]::MinValue
$lastState = ''
$logThrottle = [DateTime]::MinValue
$inGameMode = $false
$lastHeartbeat = [DateTime]::UtcNow
$hudShown = $null

try {
    if ((Test-Path -LiteralPath $logFile) -and ((Get-Item -LiteralPath $logFile).Length -gt 1048576)) {
        Move-Item -LiteralPath $logFile -Destination ($logFile + '.old') -Force -ErrorAction SilentlyContinue
    }
} catch {}

Write-Log ("autohide v0.23 start pid={0} workarea={1}" -f $PID, [HoshinoAutoHide]::WorkArea())
$hudHookOk = [HoshinoAutoHide]::InstallHudKeyHook()
$hotkeyOk = $hudHookOk
$hudHotkeyOk = $false
if (-not $hudHookOk) {
    # Fallback only if the low-level hook could not be installed (RegisterHotKey alone cannot bind Win+G).
    $hotkeyOk = [HoshinoAutoHide]::RegisterGameHotkey()
    $hudHotkeyOk = [HoshinoAutoHide]::RegisterHudHotkey()
}
Write-Log ("keyboard hook: Win+G=HUD mask, Ctrl+Alt+G=game mode | hook={0} fallbackGame={1} fallbackHud={2}" -f $hudHookOk, $hotkeyOk, $hudHotkeyOk)
# v0.22/v0.23: workarea 0..1080 in BOTH normal and game mode (game mode must not change workarea).
# Real maximized windows fill 1080 natively (no SW_RESTORE / SetWindowPos on apps). Fallback:
# if 1080 cannot be set while a window is maximized, show the big bar to fill 1032..1080.
$waStart = [HoshinoAutoHide]::WorkArea()
if ($waStart -ne '0,0,1920,1080') {
    try {
        $ok = [HoshinoAutoHide]::SetWorkArea(0, 1080)
        Write-Log ("workarea startup -> 1080 ok={0} now={1}" -f $ok, [HoshinoAutoHide]::WorkArea())
    } catch {}
}

while (-not (Test-Path -LiteralPath $stopFile)) {
    try {
        # ---- hotkeys: Ctrl+Alt+G toggles game mode; Win+G toggles HUD mask (docs\hud.off) ----
        $hk = [HoshinoAutoHide]::PollHotkeys()
        if ($hk -band 1) {
            if (Test-Path -LiteralPath $gameModeFile) { Remove-Item -LiteralPath $gameModeFile -Force -ErrorAction SilentlyContinue }
            else { Set-Content -LiteralPath $gameModeFile -Value 'on' -Encoding ASCII }
        }
        if ($hk -band 2) {
            if (Test-Path -LiteralPath $hudOffFile) { Remove-Item -LiteralPath $hudOffFile -Force -ErrorAction SilentlyContinue }
            else { Set-Content -LiteralPath $hudOffFile -Value 'on' -Encoding ASCII }
            Write-Log ("Win+G: HUD mask -> " + $(if (Test-Path -LiteralPath $hudOffFile) { 'off' } else { 'on' }))
        }
        $gameMode = Test-Path -LiteralPath $gameModeFile
        $hudOn = -not (Test-Path -LiteralPath $hudOffFile)
        if ($gameMode) {
            # v0.21+ game mode: native shell only. No dock/bar, no big-bar rules, no window/workarea
            # automation, no desktop switching. Workarea is NOT changed (stays 1080). HUD optional.
            if (-not $inGameMode) {
                $inGameMode = $true
                if (-not $hotkeyOk) { $hotkeyOk = [HoshinoAutoHide]::RegisterGameHotkey() }
                if (-not $hudHotkeyOk) { $hudHotkeyOk = [HoshinoAutoHide]::RegisterHudHotkey() }
                $lastState = ''
                Write-Log ("GAME MODE ON; native taskbar, no window/workarea automation, workarea={0}" -f [HoshinoAutoHide]::WorkArea())
            }
            if ($lastBigBar -ne $true) { [HoshinoAutoHide]::ShowWinbar($true); $lastBigBar = $true; $bigBarShown = $true }
            if ($lastAppliedBar -ne $false) { [HoshinoAutoHide]::ShowBar($false); $lastAppliedBar = $false; $barShown = $false; $barLeaveSince = $null }
            if ($lastAppliedDock -ne $false) { [HoshinoAutoHide]::ShowDock($false); $lastAppliedDock = $false; $dockShown = $false; $dockLeaveSince = $null }
            if ($hudOn) {
                if ($hudShown -ne $true) { [HoshinoAutoHide]::ShowHud($true); $hudShown = $true; Write-Log 'HUD shown (game mode)' }
            } elseif ($hudShown -ne $false) {
                [HoshinoAutoHide]::ShowHud($false); $hudShown = $false; Write-Log 'HUD hidden (mask off)'
            }
            Start-Sleep -Milliseconds 200
            continue
        }
        if ($inGameMode) {
            $inGameMode = $false
            $lastState = ''
            if ($hudShown -ne $false) { [HoshinoAutoHide]::ShowHud($false); $hudShown = $false }
            Write-Log 'GAME MODE OFF; resume normal rules'
        }
        $max = [HoshinoAutoHide]::HasMaximizedWindow()
        $game = [HoshinoAutoHide]::GameForeground()
        $startOpen = [HoshinoAutoHide]::StartMenuVisible() -or [HoshinoAutoHide]::StartHostForeground()
        $topBlocked = [HoshinoAutoHide]::TopRegionBlocked(42)
        $cur = [HoshinoAutoHide]::Cursor()
        $cx = $cur[0]; $cy = $cur[1]
        $topEdge = ($cy -ge 0 -and $cy -le 5)
        $bottomEdge = [HoshinoAutoHide]::CursorAtBottom(5)
        $menu = [HoshinoAutoHide]::MenuOpen()
        $inBarArea = ($cy -ge 0 -and $cy -le 46)
        $dr = [HoshinoAutoHide]::DockRect()
        $inDockArea = ($cy -ge ($dr[1] - 8) -and $cy -le $dr[3] -and $cx -ge ($dr[0] - 10) -and $cx -le ($dr[2] + 10))
        # Stay-zone for the revealed dock: only the dock itself (top 976) plus a tiny margin.
        $inBottomArea = ($cy -ge 966 -and $cy -le 1080)

        $now = [DateTime]::UtcNow
        # v0.22: keep workarea at 0..1080 (throttled retry 2s) so true WS_MAXIMIZE fills 1096
        # natively; no window resizing at all. Fallback: if workarea is still 1032 while a window
        # is maximized, show the big bar (taskbar 1032..1080) so there is no blank bottom strip.
        $waNow = [HoshinoAutoHide]::WorkArea()
        if ($waNow -ne '0,0,1920,1080') {
            if (([DateTime]::UtcNow - $lastWorkTry).TotalSeconds -gt 2) {
                $lastWorkTry = [DateTime]::UtcNow
                $ok = [HoshinoAutoHide]::SetWorkArea(0, 1080)
                $waAfter = [HoshinoAutoHide]::WorkArea()
                if ($waAfter -ne $lastWork) {
                    $lastWork = $waAfter
                    Write-Log ("workarea -> 1080 ok={0} now={1}" -f $ok, $waAfter)
                }
                $waNow = $waAfter
            }
        } else {
            $lastWork = $waNow
        }
        # Big bar = Start menu open; or fallback when max + workarea 1080 unavailable.
        $wantBig = ($startOpen -or ($max -and ($waNow -ne '0,0,1920,1080'))) -and (-not $game)

        # ---- top bar ----
        $topBase = (-not $max) -and (-not $topBlocked)
        if ($game) { $wantBar = $false; $barLeaveSince = $null }
        elseif ($topEdge -or ($barShown -and ($inBarArea -or $menu))) { $wantBar = $true; $barLeaveSince = $null }
        elseif ($topBase) { $wantBar = $true; $barLeaveSince = $null }
        elseif ($barShown) {
            if ($null -eq $barLeaveSince) { $barLeaveSince = $now }
            $wantBar = (($now - $barLeaveSince).TotalMilliseconds -lt $dwellMs)
        } else { $wantBar = $false }

        # ---- regular dock: ALWAYS auto-hide (regardless of maximize); reveal on bottom edge ----
        if ($game -or $wantBig) { $wantDock = $false; $dockLeaveSince = $null }
        elseif ($bottomEdge -or ($dockShown -and ($inBottomArea -or $menu))) { $wantDock = $true; $dockLeaveSince = $null }
        elseif ($dockShown) {
            if ($null -eq $dockLeaveSince) { $dockLeaveSince = $now }
            $wantDock = (($now - $dockLeaveSince).TotalMilliseconds -lt $dwellMs)
        } else { $wantDock = $false }

        # ---- big Windows bar = Start menu open (or fallback for max when workarea 1080 failed) ----
        if ($wantBig -ne $lastBigBar) {
            [HoshinoAutoHide]::ShowWinbar($wantBig)
            $lastBigBar = $wantBig
            $bigBarShown = $wantBig
            if ($wantBig) {
                Start-Sleep -Milliseconds 150
                if ([HoshinoAutoHide]::EnsureTaskbarVisible()) {
                    Write-Log 'taskbar was auto-hidden -> ABM_SETSTATE(ALWAYSONTOP)'
                }
            }
        }
        # After an Explorer restart the taskbar comes back visible & un-layered; re-hide it
        # whenever the big bar is not supposed to be shown.
        if (-not $wantBig -and (-not $bigBarShown) -and [HoshinoAutoHide]::TaskbarVisible() -and (-not [HoshinoAutoHide]::TaskbarLayered())) {
            [HoshinoAutoHide]::ShowWinbar($false)
        }
        $wantDock = $wantDock -and (-not $wantBig)
        if ($wantDock -ne $lastAppliedDock) {
            [HoshinoAutoHide]::ShowDock($wantDock)
            $lastAppliedDock = $wantDock; $dockShown = $wantDock
            if (-not $wantDock) { $dockLeaveSince = $null }
        }
        if ($wantBar -ne $lastAppliedBar) {
            [HoshinoAutoHide]::ShowBar($wantBar)
            $lastAppliedBar = $wantBar; $barShown = $wantBar
            if (-not $wantBar) { $barLeaveSince = $null }
        }
        if ($hudShown -ne $false) { [HoshinoAutoHide]::ShowHud($false); $hudShown = $false }

        # v0.21/v0.22: NO window manipulation here (no Fill/Fit/Extend/SetWindowPos).
        # workarea is only nudged to 1080 (never any app window touched).

        # State log WITHOUT cursor (only meaningful transitions -> tiny log, far less disk I/O).
        $state = "max=$max game=$game start=$startOpen topBlocked=$topBlocked tb=$([HoshinoAutoHide]::TaskbarVisible()) big=$bigBarShown bar=$barShown dock=$dockShown hud=$hudShown workarea=$([HoshinoAutoHide]::WorkArea())"
        if ($state -ne $lastState) {
            $lastState = $state
            Write-Log $state
        }
        if (([DateTime]::UtcNow - $lastHeartbeat).TotalSeconds -gt 300) {
            $lastHeartbeat = [DateTime]::UtcNow
            Write-Log ("heartbeat: {0}" -f $state)
        }
    } catch {
        if (([DateTime]::UtcNow - $logThrottle).TotalSeconds -gt 2) {
            $logThrottle = [DateTime]::UtcNow
            Write-Log ("err: " + $_.Exception.Message)
        }
    }
    Start-Sleep -Milliseconds $pollMs
}

Write-Log ("autohide stop; workarea={0}" -f [HoshinoAutoHide]::WorkArea())
Remove-Item -LiteralPath $pidFile -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $stopFile -Force -ErrorAction SilentlyContinue
