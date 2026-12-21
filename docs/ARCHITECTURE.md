# 架构与实现细节

> **v0.21 重要变更见文末 §13**：窗口/工作区强改已全部移除；大栏在「开始菜单 或 最大化窗口」时显示；
> 新增游戏模式（顶栏最左 + Ctrl+Alt+G + soundd /game/*）；Watchdog 静默 + 独立 2min TimeTrigger；
> Windhawk 只保留 3 个模组。§5/§12 中关于 workarea 1080 / Extend / Fill 的描述已被 §13 取代。

> 对应版本 **v0.17**（2026-12-20）。核心文件：`tools/topbar-autohide.ps1`、
> `tools/shell-start.ps1`、`tools/apply-taskbar-style.ps1`、`zebar/hoshinoos/`、
> `tools/taskbar-styler-settings.json`。

## 1. 组件总览

```text
┌──────────────────────────── 1920×1080 ─────────────────────────────┐
│ Zebar bar  0,0 1920×42   (top_most)  — 顶栏（光环品牌/托盘/时钟）   │
│  Hide via ShowWindow(false) / ShowWindow(true) 随规则              │
│                                                                     │
│                     普通/最大化应用窗口（0..1080）                  │
│                                                                     │
│ Zebar dock 742,976 436×104 (top_most) — 小 Dock，默认隐藏           │
│  bottom-edge reveal, dwell 450ms；大栏打开时强制隐藏               │
│                                                                     │
│ 原生任务栏 Shell_TrayWnd 0,1032 1920×48 (top_most，始终存在)       │
│  默认 layered+transparent+alpha0（隐形）；Start 打开时还原 → 大栏   │
└─────────────────────────────────────────────────────────────────────┘
```

- **Zebar**（3.3.1）负责顶栏、小 Dock（WebView/HTML/CSS/JS）；`zebar.js` 是上游运行时 bundle。
- **原生 Windows 任务栏**负责大栏：由 **Windhawk Taskbar Styler 1.11.2** 以 `DockLike` 主题 + HoshinoOS 配色重绘，时钟由 **Taskbar Clock Customization 1.8.1** 处理；开始/搜索/跳转列表/托盘/右键菜单全部原生。
- **Windhawk 其他模组**：Start Menu Styler（StartMenuExperienceHost/SearchHost）、Notification Center Styler（ShellExperienceHost）、File Explorer Styler / Auto Custom Titlebar Colors / Caption Buttons Customizer / Remove Shortcut Arrow Icons（explorer）。`disable-windows-shortcuts` 停用（Win 键恢复原生）；`taskbar-icon-size` / `taskbar-labels` / `taskbar-dock-animation` 停用（避免 52px 高/超宽标签/动画干扰）。
- **PowerShell 常驻** `topbar-autohide.ps1`（Windows PowerShell 5.1，由 `shell-start.ps1` 以隐藏窗口启动，约 80ms 轮询）负责所有显隐/坐标/层叠/全屏化逻辑。
- **`daemon/soundd.py`** 监听 `127.0.0.1:57822`，读取 `sounds/events.json` 触发 ogg/wav 音效；`sounds/` 亦可独立使用。

## 2. 启动链

计划任务（本机）：

- `HoshinoOS Shell`（最高权限，登录触发）→ `powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "...\tools\start-shell.ps1"` → `shell-start.ps1`。
- `HoshinoOS Wallpaper`（可选）→ `tools\hoshino-wallpaper.ps1 -Next`。

`tools/shell-start.ps1` 顺序：

1. 幂等清理：停旧 `topbar-autohide.ps1`、AHK、所有 `zebar.exe`；删除 `docs\autohide.stop` 等。
2. `apply-taskbar-style.ps1`：写 `taskbar-styler-settings.json` → `windhawk-cli mod settings write`；启用 `windows-11-taskbar-styler`、`taskbar-clock-customization`；停用 `disable-windows-shortcuts`；设时钟（`ShowSeconds=0`, `TimeFormat=HH':'mm`, `DateFormat=MM'.'dd`, `TopLine=%time%`, `BottomLine=%date%`）。
3. `taskbar-hide.ps1 -Action show`：确保真任务栏可见（并 `ABM_SETSTATE(2)` 防止 auto-hide 收起）。
4. Zebar：`warmup`（1×1 透明，先开一个让首个 WebView 不空白）→ 3s → `dock` → 2s → `bar`。
5. `daemon/soundd.py --startup`（若 57822 未监听）。
6. `desktop-icons.ps1 -Action show`：显示桌面图标。
7. 启动 `topbar-autohide.ps1`（若未运行）。

> `start-shell.ps1` 顶部的注释是早期历史（提到 Win→Flow / workarea 42 / GlazeWM 崩溃）；当前实际行为以本文与 `topbar-autohide.ps1` 为准。
> `tools/win-key-flow.ahk` 与 `tools/topbar-workarea.ps1` 为遗留文件，不再启动；`winrail.html` 亦不再启动（仅保留）。

## 3. 窗口识别

| 目标 | 方法 |
| --- | --- |
| 真任务栏 | `FindWindow("Shell_TrayWnd", "")` —— **标题必须为空**。Zebar 的 systray helper 会创建一个类名与标题都为 `Shell_TrayWnd` 的隐藏窗口；用 `FindWindow("Shell_TrayWnd", null)` 可能认错（get rect 得到 0x0 / 假窗口）。 |
| 顶栏 / Dock | `FindWindow("Tauri Window", "Zebar - hoshinoos / bar" / " / dock")` |
| 开始菜单 | 可见的 `SearchHost` 或 `StartMenuExperienceHost` 顶层窗口；**或前台窗口进程为 `SearchHost` / `StartMenuExperienceHost`**（本机 Win11 25H2 的开始/搜索面板由 SearchHost 承载，标题“搜索”）。 |
| 开始菜单检测过滤 | `DwmGetWindowAttribute(DWMWA_CLOAKED=14)` 跳过 cloaked 窗口（UWP 关闭后仍 `IsWindowVisible=true` 但被 DWM 隐藏；Settings 就是这样）。 |
| 顶栏阻挡 / 最大化 | 枚举顶层窗口；跳过 `Progman`/`WorkerW`/`Shell_TrayWnd`/`Shell_SecondaryTrayWnd`/`Tauri Window`/`Shell_InputSwitchTopLevelWindow`；跳过进程 `StartMenuExperienceHost`、`SearchHost`、`ShellExperienceHost`、`TextInputHost`、`LockApp`、`TabTip`；跳过 cloaked、最小化、无标题、`WS_EX_TOOLWINDOW`（仅 TopRegionBlocked 用）。`HasMaximizedWindow()` 认 `IsZoomed` **或** `w≥sw-2 && h≥sh-2`（覆盖被转成全屏普通窗口的情况）。`TopRegionBlocked(42)`：任一看得见的普通窗口与 `y<42` 相交。 |
| 游戏前台 | `GameForeground()` 列表：cs2/csgo/tslgame/pubg/valheim/r5apex/eldenring/Minecraft.Windows/javaw/Roblox/Genshin/StarRail/ZZZ/Overwatch/VALORANT/DeltaForce/dota2/LoL 等。 |
| Dock 位置 | `GetWindowRect`（回退 742,928,1178,1032；v0.12 后 Dock 在 `742,976,436×104`）。 |
| 光标/边界 | `GetCursorPos`；顶边 `y≤5`、顶区 `y≤46`、底边 `y≥1074`、底部区 `y≥966`（v0.19；Dock 顶 976 上方 10px）。 |

## 4. 显隐状态机（`topbar-autohide.ps1` 每轮计算）

### 顶栏

```text
$max        = HasMaximizedWindow()
$topBlocked = TopRegionBlocked(42)
$topBase    = (-not $max) -and (-not $topBlocked)

if ($game)                                    → hide
elseif ($topEdge -or ($barShown -and ($inBarArea -or $menu))) → show（保持，计时清空）
elseif ($topBase)                             → show
elseif ($barShown)                            → 450ms 宽限后 hide
else                                          → hide
```

`inBarArea = y≤46`，`topEdge = y≤5`，`menu = FindWindow("#32768")`。

### 小 Dock

```text
$wantBig = $startOpen -and -not $game
if ($game -or $wantBig)                          → hide（强制）
elseif ($bottomEdge -or ($dockShown -and ($inBottomArea -or $menu))) → show
elseif ($dockShown)                              → 450ms 宽限后 hide
else                                             → hide
```

**注意**：v0.12 起 Dock 无论有没有最大化都自动隐藏（不再有 `not $max → show`）。

### 大栏

```text
$startOpen = StartMenuVisible() -or StartHostForeground()
$wantBig   = $startOpen -and -not $game
```

`ShowWinbar(bool)`：

- **show**：`GetWindowLong/SetWindowLong` 去掉 `WS_EX_LAYERED|WS_EX_TRANSPARENT`；`ShowWindowAsync(h,5)`（已 visible 时无副作用）；`ABM_SETSTATE(2)`（ABS_ALWAYSONTOP，防 auto-hide）。
- **hide**：`SetWindowLong` 加 `WS_EX_LAYERED(0x80000)|WS_EX_TRANSPARENT(0x20)`；`SetLayeredWindowAttributes(h,0,alpha=0,LWA_ALPHA=2)`；**不调用 ShowWindow**。
- 每轮：若 `-not $wantBig` 且任务栏可见但未 layered（例如 Explorer 重启后），重新 `ShowWinbar(false)`。
- ShowWinbar(true) 后 `Start-Sleep 150ms` + `EnsureTaskbarVisible()`（若 rect 顶 ≥1072 则 ABM_SETSTATE(2)）。
- 小 Dock 在 `wantBig` 时强制 `wantDock=false`（触底也不出）。

> 为什么不用 ShowWindow 隐藏：本机 Win11 25H2 上，原生任务栏一旦 `ShowWindow(0)` 再 `ShowWindow(5)`（或重启 Explorer 后），XAML 便不再绘制（窗口 visible/rect 正常但全透明或空白），热应用 Taskbar Styler、重启 Explorer 都无法恢复，只能重新登录。`SetWindowPos` 移动任务栏会被 Explorer 立刻拉回 1032；`DwmSetWindowAttribute(CLOAK)` 设置不生效；layered 是唯一可行的“保留渲染的隐藏”。

## 5. workarea / 最大化 / 无空白

- 系统 workarea 被 Explorer 的任务栏 AppBar 硬锁在 `0,0,1920,1032`；`SHAppBarMessage(ABM_REMOVE)` 返回 0；`SPI_SETWORKAREA(0,1080)` 返回 True 但值立刻被拉回 1032（偶尔成功也会被拉回）。
- **不再调用或重试 `SetWorkArea`**：避免 1032↔1080 的横跳（v0.15/v0.16 曾每 1.2s 重试导致）。
- 每轮：
  1. `FillMaximizedWindows(1080)`：枚举真正 `IsZoomed` 的窗口（排除 shell/cloaked/跳过进程）→ `ShowWindowAsync(h, 9 / SW_RESTORE)` → 等 140ms → `SetWindowPos(h, 0, 0, 0, 1920, 1080, SWP_NOZORDER|SWP_NOACTIVATE)`。窗口变成**普通但铺满 0..1080** 的窗口 → 不会被 Windows 吸附回 1032（否则最大化的 rect 会是 `-8,-8,1936x1048`，底部 1040..1080 留白）。`HasMaximizedWindow()` 的全屏尺寸判定让顶栏/Dock 规则把它当最大化。
  2. `ExtendWindowsToBottom(1032,1080)`：非最大化窗口若 `bottom` 在 1000..1079（且宽≥300、高≥250）→ 高度延伸到底 1080。
- 效果：workarea 数值稳定 1032；窗口视觉区域稳定 1080；大栏显示时也不缩窗口，只覆盖底部 48px。

## 6. Windhawk 任务栏主题（`tools/taskbar-styler-settings.json`）

- theme：`DockLike`；`styleConstants`：`DockTopGap=3`、`DockBottomGap=5`、`DockBackground` 为 `AcrylicBrush TintColor="#0E2B37" TintOpacity="0.86"`、`FallbackColor="#E60B2029"`。
- 14 组 `controlStyles`（76 键）：悬浮栏圆角 14/9、青色边框 `#665FD4DF`、hover `#2E5FD4DF`、active 粉 `#2EFF9EB5`、运行指示青/粉、托盘/时钟/文字色、透明搜索框、隐藏原生 Start glyph 并改为**星形光环** `ImageBrush`：`C:/Users/tatsukini/Desktop/HoshinoOS/zebar/hoshinoos/assets/hoshino_halo.png`（换路径需改此处绝对路径）。
- 时钟：`ShowSeconds=0`、`TimeFormat=HH':'mm`、`DateFormat=MM'.'dd`、`TopLine=%time%`、`BottomLine=%date%`。
- 备份：`windhawk/hoshinoos-windhawk-userdata.json` 是 `windhawk-cli data export` 生成的**JSON 文本**（不是 zip；`data inspect <path>` / `data import <path>` 可直接用）。`windhawk/*.runtime.json` 为当前运行设置快照。

## 7. Zebar 组件

- `zpack.json`：`bar`（top_center, 100%×42, offsetY 0）、`dock`（bottom_center, 436×104, offsetY **-48px**）、`warmup`（bottom_left 1×1）、`winrail`（bottom_center 100%×48，legacy 不再启动）。`bar.includeFiles` 含 `assets/*.png`。
- `bar.html`：品牌光环图 `assets/hoshino_halo.png`；Zebar provider：systray/audio/clock 等；`window.addEventListener('contextmenu', e=>e.preventDefault())`。`dock.html` 同样禁用浏览器右键。
- `winrail.html`：旧 48px 深青底衬（已不启动；v0.9 起被移除；保留仅作历史）。
- 注意 Zebar 3.3.1 首个 WebView 可能空白 → `warmup` 预热。

## 8. 启动环境与编码坑

- **TEMP**：本机 `TEMP=O:\Temp`（O 盘/内存盘在开机瞬间未就绪）→ `Add-Type` 报 “系统找不到指定的路径”，autohide 退出，导致“大栏+Dock 同显、顶栏不出现”。`shell-start.ps1` 顶部与 `topbar-autohide.ps1` 在 Add-Type 前强制 `$env:TEMP=$env:TMP='C:\Users\tatsukini\AppData\Local\Temp'`。
- **编码**：Windows PowerShell 5.1 读取无 BOM 的 UTF-8 时按 ANSI 处理；`topbar-autohide.ps1` 重写为**纯 ASCII**，避免中文注释在 5.1 下破坏 here-string；Add-Type 包 try/catch 并写 `docs/_typeerr.log`。
- **计划任务**：以最高权限运行（`shell-start` 内提权，无需 UAC）；修改脚本时若命令本身含 `topbar-autohide.ps1` 字符串，可能被 `shell-start` 的清理步骤误杀（开发注意）。
- **不要随便重启 Explorer**：本机会话级损坏，任务栏不再绘制；只能重新登录/重启。

## 9. 可观测性

- 运行日志（本地，不入库）：`docs/autohide.log`（状态变化 + 300+ 行事件；含 `start=`、`big=`、`fill-screen`、`workarea top=`、`extended` 等），`docs/taskbar-style.log`，`docs/_typeerr.log`，`daemon/soundd.log`。
- 验证要点：`start=True ... tb=True big=True dock=False`（大栏已触发）；`fill-screen normal windows: N`（最大化已转满屏）；`workarea` 不再有重试行；`trayEx=0x800A8`（layered 隐藏）。

## 10. 关键变更时间线（技术向）

- v0.6–v0.10：winrail 底轨 → 常驻大栏 → 顶栏只触顶 → 回退到双模式；反复探索 workarea/auto-hide/任务栏渲染；发现 `FindWindow` 假 `Shell_TrayWnd`、`ABM_SETSTATE(2)`、`ShowWindow` 空白等问题。
- v0.11–v0.12：SearchHost 前身检测、DWM cloaked、顶栏 topBlocked、Dock 回底/永远自动隐藏、图标恢复。
- v0.13–v0.14：TEMP/O:\Temp 根因；TranslucentTB XAML diagnostics；SearchHost 开始菜单确认（`StartHostForeground`）。
- v0.15：始终 1080 方向 + layered 任务栏隐藏（首次大栏成功）；v0.16：审计/移除 ExplorerBgTool、禁用 EP 残留任务、TranslucentTB 自启。
- v0.17：去掉 SetWorkArea 重试（消除横跳）+ `FillMaximizedWindows` 全屏化（消除底部空白）；用户确认大栏/小 Dock 成功。

## 11. v0.18 开机自启动加固

- **计划任务**
  - `HoshinoOS Shell`：`AtLogOn` 延迟 PT10S；最高权限；`IgnoreNew`；`RestartCount=3` / `RestartInterval=PT1M`；`ExecutionTimeLimit=PT0S`；`StartWhenAvailable=true`。
  - `HoshinoOS Watchdog`：`AtLogOn` 延迟 PT30S + `Repetition.Interval=PT2M`（无结束时间）；最高权限；`IgnoreNew`；5 分钟执行上限；动作 `tools\ensure-shell.ps1`。
  - `HoshinoOS Wallpaper`：登录 + 每 15 分钟（可选）。
- **`ensure-shell.ps1` 判定逻辑**
  - 若存在 `shell-start.ps1` / `start-shell.ps1` 的 powershell 进程 → `skip: shell-start in progress`，退出（避免抢跑/重复启动）。
  - autohide：`autohide.pid` 指向的进程存活 **或** 命令行匹配 `*topbar-autohide.ps1*`（排除 `-Stop`）→ alive；否则启动，等待 900ms 后用新 pidfile 验证 alive。
    - 注意：**提权进程的 WMI CommandLine 在非提权查询时可能为空**；所以不能只靠 CommandLine 判断 alive，必须结合 pidfile。
  - Zebar：无 `zebar` 进程 → warmup(3s) → dock(2s) → bar；有进程但 `FindWindow("Tauri Window","Zebar - hoshinoos / bar|/ dock")` 缺失 → 只启动缺失的 widget。
  - soundd：57822 未监听 → 启动 `daemon\soundd.py --startup`。
  - 日志：`docs\watchdog.log`（每次 `check: autohide=<bool> pid=<pid> pidAlive=<bool> cmdCount=<n> zebarProc=... barWin=... dockWin=... actions=...`）；>1MB 转 `.old`。
- **`shell-start.ps1` 阶段（`docs\startup.log`）**：`shell-start begin` → `explorer/taskbar ready` → `old helpers stopped` → `windhawk ready` → `apply verified` → `taskbar-hide show done` → `zebar widgets launched` → `soundd started`（如需要）→ `autohide requested (wasRunning=...) pid=... alive=...` → `shell-start done`。
  - 等待 explorer+`Shell_TrayWnd` ≤30s；等待 Windhawk 进程+CLI ≤20s；apply 重试最多 3 次（每次 700ms 后 `windhawk-cli mod list` 验证 `windows-11-taskbar-styler ... enabled`）。
- **日志轮转**：autohide.log >4MB、startup.log >512KB、watchdog.log >1MB → 改名 `.old`。
- **验证记录**：watchdog 空跑 `actions=none`（修复 pid 判定后）；`autohide.stop` 停掉 autohide → watchdog 日志 `autohide missing -> starting` → `autohide after start pid=4284 alive=True` → 新 autohide 写日志并恢复 layered（ex=0x800A8）；加固版 shell-start 手动触发 10s 完成（startup.log 02:11:45→02:11:55），apply verified attempts=1。
- **开机实测（加固前）**：01:38:34 开机 → `apply-taskbar-style` 01:39:06 成功 → `autohide v0.11 start` 01:39:16 → 01:39:20 `start=True big=True`；用户确认大栏/小 Dock 成功。加固版完整开机还需下次重启观察 `startup.log`/`watchdog.log`。

## 12. v0.19 修正：真最大化 + workarea 1080；Dock 阈值 966；进程匹配

> 本节**取代** §5 中 `FillMaximizedWindows` / workarea 1032 的描述。

- **为什么点最大化会弹回+细缝**：§5 的 `FillMaximizedWindows(1080)` 每轮把 `IsZoomed` 窗口 `SW_RESTORE` 成普通窗口并设 `0,0,1920,1080`。点最大化按钮 → OS 先正常最大化 → 下一轮 autohide 把它恢复成普通窗口：视觉上“迅速回到未全屏”，普通窗口 DWM 边框/圆角在左/右/下留下细缝，标题栏按钮变“最大化”；同时应用（DSH）可能会恢复自己保存的普通窗口 bounds（曾见 -452,42,1920x1080）。
- **新实现**（`topbar-autohide.ps1`）：
  - **不再调用 `FillMaximizedWindows`**（函数保留但未用）；真 `WS_MAXIMIZE` 保持。
  - 维护 `SetWorkArea(0,1080)`：若 `WorkArea() != 0,0,1920,1080` 且距上次尝试 >2s → `SetWorkArea(0,1080)`；成功/实际值变化写 `workarea top=0 bottom=1080 ok=... now=...`。实测现在可成功并稳定 1080（不再横跳；之前失败与转换后非 zoomed/状态有关，**不要**再把最大化窗口转普通窗口）。
  - 真最大化窗口由 Windows 原生放置为 `-8,-8,1936x1096`（workarea 1080 + 隐藏边框）；标题栏按钮为“还原”；无边框细缝。
  - `ExtendWindowsToBottom(1032,1080)` 保留（普通窗口底边 1000..1079 延伸到底）。
  - `HasMaximizedWindow()` 仍认 `IsZoomed` 或屏幕大小窗口；顶栏/Dock 规则不变。
- **Dock 保持区**：`$inBottomArea = $cy -ge 966`（原 920）。旧阈值让光标在 Dock 顶 976 上方 56px 内（如 960/969）仍算“底部区”，看起来就是“移出 Dock 但不消失，直到点击别处”。新阈值：离开到 <966 后 450ms 隐藏（实测 cursor=990,960 → 下一状态 dock=False；窗口实际 `IsWindowVisible=False`）。
- **autohide 实例识别**：`ensure-shell.ps1` 与 `shell-start.ps1` 用 `CommandLine -match '-File.*topbar-autohide\.ps1'`（不再 `-like '*topbar-autohide.ps1*'`）；否则其它提到脚本名的命令会被误算（曾致 watchdog `cmdCount=1` 误判不启动）。
- **验证（02:21–02:22）**：autohide pid 16924；`workarea=0,0,1920,1080` 多次采样稳定；DSH 还原 `182,87,1535x656` → 最大化 `zoom=True -8,-8,1936x1096` 持续 3s；无 `fill-screen` 日志；Dock 在 y=960 后隐藏。


## 13. v0.21 大降侵入（取代 §5 / §12 的窗口与工作区做法）

### 13.1 移除窗口/工作区强改
- **删除调用**：`ExtendWindowsToBottom(1032,1080)`、`FillMaximizedWindows`、`FitMaximizedWindows` 不再在任何路径调用（C# 定义暂留作历史参考，无调用）；不再对普通窗口 `SetWindowPos`；不再轮询 `SetWorkArea(0,1080)`。
- **workarea**：只在 autohide 启动、进入游戏模式时若 `WorkArea() != 0,0,1920,1032` 则 `SetWorkArea(0,1032)` 一次；不再循环重试。Windows 原生任务栏 AppBar 自己保持 1032。
- **大栏规则**：`$wantBig = ($startOpen -or $max) -and (-not $game)`；游戏模式另走极简分支（强制原生任务栏、无大栏规则）。最大化窗口为真 `WS_MAXIMIZE`，由系统布局 `-8,-8,1936x1048`（0..1032），任务栏显示时占 1032..1080 → 底部无空白，**不缩窗口**。
- **Dock**：保持 `y≥966`；最大化时 `wantBig=true` → Dock 强制隐藏、触底不出。
- **效果**：拖窗到底不被拉回；下边触底不再被 `Extend` 向上长高；最大化/还原精确往返（实测 DSH `331,96,1296x705 ↔ -8,-8,1936x1048`）；Web 应用不再被反复改窗口尺寸。

### 13.2 游戏模式（autohide + soundd + bar.html + game-mode.ps1 + wallpaper）
- 标志：`docs\game-mode.on`；入口：
  - 顶栏最左 `#gameBtn` → `fetch http://127.0.0.1:57822/game/toggle`（soundd 写/删 flag，`/game/status` 查询；CORS 已支持）。
  - `Ctrl+Alt+G` / `Ctrl+Alt+Shift+G`：autohide C# `RegisterHotKey`（0x4003/0x4007, 'G'），`PeekMessage` 在循环里取 WM_HOTKEY 并切换 flag。
  - `tools\game-mode.ps1 -Action toggle|on|off`；桌面 `HoshinoOS 游戏模式开关.lnk`（wscript + run-hidden.vbs + game-mode.ps1 -Action toggle）。
- **autohide 极简分支**（读到 flag 即进入，每 200ms 只轮询热键/flag）：
  - `ShowBar(false)`、`ShowDock(false)`；`ShowWinbar(true)`（原生任务栏可见，alpha255）；workarea 归一到 1032 一次。
  - 不检测 Start/max/top/cursor；不再写状态；不修改任何窗口或桌面；不启动/切换任何虚拟桌面。
  - 退出：flag 移除后自动回到正常规则，写 `GAME MODE OFF; resume normal rules`。
- `soundd.py`：新增 `GAME_FLAG=ROOT/docs/game-mode.on`；`/game/status`→`{ok,on}`；`/game/toggle` 翻转；`/game/on?on=1|0` 设定；`play_event` 在游戏模式直接返回 `{played:false, reason:game_mode}`。
- `hoshino-wallpaper.ps1`：顶部若 `game-mode.on` 存在直接 `exit 0`（不切壁纸/桌面）。
- `shell-start.ps1`：启动时移除 `game-mode.on`（按会话，重启/重跑 Shell 任务自动恢复主题）。
- `ensure-shell.ps1`：游戏模式只保 autohide/hotkey 与 `ShowNativeTaskbar()`（HoshinoWatch C#：keep layered，alpha255，clear transparent），**跳过 Zebar 补启**；仍保 soundd（保证 /game 端点）。
- 顶栏按钮在游戏模式中随顶栏隐藏（进入后隐藏），退出用热键/桌面快捷方式。`bar.html` 每 2.5s 轮询 `/game/status` 更新按钮 `.on` 高亮（正常模式可见）。

### 13.3 静默计划任务与 Watchdog
- 新文件 `tools\run-hidden.vbs`：`wscript.exe //B //Nologo run-hidden.vbs "<ps1>" [args...]` → `WScript.Shell.Run("powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File ...", 0, True)`；GUI wscript 无控制台，PowerShell 隐藏。
- 任务动作全部改为 `wscript.exe //B //Nologo "C:\...\tools\run-hidden.vbs" "C:\...\tools\<script>.ps1" [args]`；`Settings.Hidden=True`：
  - `HoshinoOS Shell`：AtLogOn +10s；Highest；RestartCount=3/1min。
  - `HoshinoOS Watchdog`：AtLogOn +30s **+ 独立 Once TimeTrigger（Start=2026-12-22 03:18:41, RepetitionInterval=PT2M, RepetitionDuration=P3650D）**；Highest；RestartCount=2/1min。修复 `Set-ScheduledTask` 后 AtLogOn trigger repetition 停排（曾 03:14:38 后不再运行）。
  - `HoshinoOS Wallpaper`：AtLogOn +20s + TimeTrigger every 15min / P3650D；Limited。
- `ensure-shell` / `shell-start` 启动 autohide 也优先用 `wscript run-hidden.vbs`。

### 13.4 稳定性修复（autohide 日志引发崩溃）
- 22:08:14 / 22:08:48 WER：`powershell.exe` `System.IO.IOException / System.IO.__Error.WinIOError`（崩溃）；对应 autohide 22:08:41→22:08:48 死、22:10:41 才被 Watchdog 拉回。此前日志含 `cursor=`，鼠标一动就写一行，2.4–5.3MB/几小时；轮转/写盘失败 → 异常；`catch` 里再次 `Add-Content` → 二次抛出杀死进程。
- 修复：`Write-Log` 全程 try/catch；状态日志去掉 `cursor/menu/inBottom/inBar/top/bottom` 高频字段（改 `max game start topBlocked tb big bar dock workarea`）；仅状态变化写 + 每 300s heartbeat；`autohide.log` 1MB 轮转；`ensure-shell` 的 Log、`_typeerr` 写、autohide stop 写全部 Safe；catch 仅 Safe-Log。
- `ShowWinbar(true)`（v0.20 起）：保留 layered、清 transparent、alpha 255；不再 `ShowWindowAsync(5)`、不去 layered（反复 ShowWindow 会导致任务栏 XAML 空白）。隐藏：alpha 0 + `WS_EX_TRANSPARENT`。若本会话已坏 → 只能重启 Windows/重新登录恢复。
- 实测：无 extended/fill；Watchdog 03:18:41 自动运行成功、next 03:20:41；consoleWindows 查询为空；autohide 20544 存活。

### 13.5 Windhawk 精简（兼容性）
- 禁用：`auto-custom-titlebar-colors`（include `*` 全局注入；标题栏颜色）、`caption-buttons-customizer`（dwm/explorer；macOS 按钮/居中标题）、`windows-11-file-explorer-styler`（OS26 Liquid Glass、xamlDiagnostics alert）、`windows-11-notification-center-styler`、`windows-11-start-menu-styler`。
- 保留：`windows-11-taskbar-styler`、`taskbar-clock-customization`、`remove-shortcut-arrows`。
- 理由：WebView2/Flutter/Electron/Web 应用（NEON SCOPE、MIXLINE 等）与 Explorer 稳定性优先；Start/通知/Explorer/标题栏恢复原生。
- 需重启验证：NEON SCOPE、MIXLINE 与任务栏 XAML 恢复。

## 14. v0.22：真 1080 最大化（workarea 1080）+ 大栏仅开始菜单 + 兜底

- **背景**：v0.21 为避免 workarea 相关风险把 workarea 固定在 1032，并让大栏在“最大化 或 开始菜单”时显示以填 1032..1080。实测当任务栏 XAML 未恢复（或希望全屏窗口真正铺满）时，底部出现 48px 空白，且最大化窗口只有 1032 高。
- **正常模式 workarea = `0,0,1920,1080`**：
  - 启动时 `$waStart != 1080` → `SetWorkArea(0,1080)`，日志 `workarea startup -> 1080 ok=...`。
  - 主循环：`WorkArea() != 1080` 且距上次尝试 >2s → `SetWorkArea(0,1080)`；实际值变化才写 `workarea -> 1080 ok=... now=...`（无窗口改写）。
  - 真 `WS_MAXIMIZE` 由系统布局 `-8,-8,1936x1096`（0..1080）；**不 SW_RESTORE、不 SetWindowPos、不 Extend**。
  - 大栏 `$wantBig = ($startOpen -or ($max -and ($waNow -ne '0,0,1920,1080'))) -and (-not $game)`：平时只在开始菜单显示；只有 workarea 仍非 1080 且有最大化窗口时，才回退显示大栏填 `1032..1080`（保证无空白）。
  - 游戏模式分支：workarea 归一到 1032（若 ≠1032），原生任务栏；退出后正常循环把 workarea 设回 1080。
- **实测 03:47**：autohide 15940 启动 `workarea startup -> 1080 ok=True`；DSH max `-8,-8,1936x1096`（底 1088）稳定；截图 `_v022_max_bottom.png` 无空白；还原 `540,302,1296x705` → 再 max `1936x1096`；开始菜单 `big=True` → Esc `big=False`；游戏模式 ON `1032 / 1936x1048` → OFF `1080 / 1936x1096`。
- **仍未重启验证**：任务栏 XAML 恢复、大栏视觉（alpha 方案）、NEON SCOPE / MIXLINE。

## 15. v0.23：游戏 HUD + Win+G 遮罩 + 游戏模式不改 workarea

- **游戏模式不再改 workarea**：移除 game mode 分支里的 1032 切换；启动/主循环始终瞄准 `0,0,1920,1080`；进入游戏模式只 `ShowWinbar(true)` 原生任务栏、隐藏 bar/dock、显示 HUD、停自动化。实测 Ctrl+Alt+G 进出后 workarea 都 1080、DSH 保持 `1936x1096`；退出时 `max=False bar=True workarea=1080`。
- **HUD widget**：`zebar/hoshinoos/hud.html`（300×104）；`zpack.json` `widgets` 加 `hud`（top_most/transparent/top_right 300×104）；`shell-start`/`ensure-shell` 启停/补启 hud；`ShowHud`（C#）：`WS_EX_TRANSPARENT|WS_EX_NOACTIVATE`，`SetWindowPos(HWND_TOPMOST,1606,14,300,104)`，ShowWindowAsync(4/0)；普通模式确保隐藏（`$hudShown`）；游戏模式按 `$hudOn = -not exists docs\hud.off` 显示/隐藏。
- **键盘钩子**：`SetWindowsHookEx(WH_KEYBOARD_LL, ..., GetModuleHandle(null), 0)`，回调里：
  - 跟踪 Win down/up（吞 Win-up 以阻止开始菜单；同时复位 `_winDown`）；Ctrl/Alt down/up 跟踪 + GetAsyncKeyState（0x11/0xA2/0xA3、0x12/0xA4/0xA5）。
  - G down：若 `_winDown` → `_hudToggleReq=true`、吞 G、设 `_swallowWinUp=true`；否则若 Ctrl+Alt → `_gameToggleReq=true`、吞 G、`_gameChord=true`。G up：若 `_swallowWinUp||_gameChord` 吞并复位 `_gameChord`（`_swallowWinUp` 由 Win-up 清）。
  - `PollHotkeys()`：`PeekMessage(0..0)` 泵消息（hook 需要）；`ConsumeGameToggle()`/`ConsumeHudToggle()` → bitmask；hook 失败才回退 `RegisterHotKey`。
  - 曾踩坑：用 `GetAsyncKeyState(VK_LWIN)` 因 Win-up 被吞而残留 → 之后 Ctrl+Alt+G 被误当 Win+G；改回 `_winDown` 跟踪后正常。
- **Win+G 解绑**：`apply-taskbar-style.ps1` 设置 `disable-windows-shortcuts`：`DisableWinKey=0`, `DisableCtrlEsc=0`, `DisableWinG=1` 并 enable（不再 disable）；Windhawk enabled = taskbar-styler, clock, remove-shortcut-arrows, disable-windows-shortcuts（仅 Win+G）。Win 单独按仍原生 Start（实测 `start=True`）。
- **FPS**：`hud_collector.py` 解析 PresentMon CSV（MsBetweenPresents→Presented FPS；MsBetweenDisplayChange→Displayed FPS；2.5s 窗口、每 0.4s 写 `hud_metrics.json`）。`soundd /hud`：读 metrics；前景 PID 优先；否则最活跃非系统 app；DWM 刷新率；dwm 输出回退；JSON 字段 refresh/computed/output/target/gameMode/collector/age_s/err。`soundd` 的自己的 PresentMon collector 已停用（不再启动线程）；`/game/*` 仍由 soundd 写 flag；`play_event` 游戏模式静音。
- **权限踩坑记录（Windows 11 25H2）**：PresentMon ETW 启动仅 RunAs/UAC 提权交互进程成功；Task Scheduler（即使 Highest、elevated 启动、admin=True）、SYSTEM（session 0：failed to create hotkey window；session 1 via CreateProcessAsUser：仍 access denied）、WTSQueryUserToken+linked elevated token via CreateProcessAsUser 全部失败；系统 Performance Log Users 组成员添加也失败（net 1317 / Add-LocalGroupMember not found）。最终：桌面快捷方式 `HoshinoOS FPS 采集（管理员）` → `start-hud-elevated.vbs`（ShellExecute runas）→ 隐藏 ps1 → `python hud_collector.py --direct`（cmd /c PresentMon > CSV；文件 tail 自动 UTF-16/UTF-8）；collector 启动失败/退出→err 写入 metrics；不启动 collector 时 HUD 只显示刷新率并提示。SYSTEM `HoshinoOS HUD Collector` 任务已 Unregister。
- **测试**：UAC 快捷方式启动 collector；PresentMon 进程 cmd→PresentMon；`/hud` computed 78.1/output 2.7 cloudmusic、2.0/1.6 msedgewebview2；Win+G 与 Ctrl+Alt+G 独立；退出游戏模式 PresentMon 停止、HUD 隐藏、workarea 1080；再进恢复。

## 16. v0.24：workarea 横跳修复（停止 SetWorkArea）

- **重启后实测（04:11:34 开机）**：autohide v0.23 04:12:19 启动：`workarea startup -> 1080 ok=True now=0,0,1920,1032`；循环每 2s `SetWorkArea(0,1080)` 返回 ok 但 AppBar 毫秒级拉回 1032；外部采样在 04:14:32 恰逢 1080、04:14:52 回 1032；日志因 `$waAfter` 读回 1032 不写变化，状态也不记录瞬时 1080 → 用户看到 1080↔1032 横跳/窗口抖。重启后任务栏 XAML 已恢复（24H2/25H2 fresh boot 渲染正常）。
- **v0.24 改动**：删除所有 PowerShell `[HoshinoAutoHide]::SetWorkArea(...)` 调用（startup 与 loop 两处；game mode 已无）与 `$lastWork/$lastWorkTry`；不再尝试 1080。`$wantBig = ($startOpen -or $max) -and (-not $game)`；`$pollMs=120`；`PollHotkeys` 每轮最多 64 条消息。C# `SetWorkArea` 方法保留但无调用。
- **结果**：workarea 完全由 AppBar 原生决定，稳定 `0,0,1920,1032`（v0.24 启动后 16×500ms + 5×400ms 采样唯一值）；restore/max/GameMode ON/OFF 均不变。最大化 `1936x1048`（底 1040），big 大栏在 1032..1080 覆盖（ex=0x80088），无空白；还原后 big=False bar=True（ex=0x800A8 隐藏任务栏）；Start 菜单 big=True→Esc big=False；Win+G/Ctrl+Alt+G 仍正常；CPU 单核 ~23.4%（80→120ms 后）。
- **结论/取舍**：Windows 11 taskbar AppBar 最终不允许 workarea 保持 1080；此前“稳定 1080”仅特定隐藏状态成立。“稳定优先”：原生 1032 + 最大化显示大栏填底；无横跳、无窗口强改、无空白。

## 17. v0.25：auto-hide 让 workarea 原生 1080；Start 大栏用 SWP_NOSENDCHANGING

- 背景：v0.24 的 1032 方案被用户否决（“我要 1080”）。AppBar 会立刻打回 `SetWorkArea(0,1080)`；`ABM_SETSTATE(3)` 返回 0 无效；`ABM_REMOVE` 返回 0；`WM_SETTINGCHANGE` 广播无效；直接写 `StuckRects3 Settings[8]=3` 会被运行中的 Explorer 覆盖回 2；改后 `Stop-Process explorer` 重启 Explorer → tray 自动隐藏到 y=1078、**workarea=1080**、byte8=3 保持（随后任务栏 XAML 空白，重启系统恢复）。
- **v0.25 改动**：`shell-start.ps1` 删掉 `taskbar-hide.ps1 -Action show`（ABM_SETSTATE(2) 会关 auto-hide）；autohide 删掉 big 时的 `EnsureTaskbarVisible()`（ABM_SETSTATE(2)）；仍无 SetWorkArea。`$wantBig = $startOpen -and (-not $game)`。`ShowWinbar(true)` 在 alpha255 后加 `SetWindowPos(h, -1, 0,1032,1920,48, 0x0450)`（TOPMOST|NOACTIVATE|SHOWWINDOW|NOSENDCHANGING）——普通 SetWindowPos 会被 auto-hide 立即弹回 1078；NOSENDCHANGING 可保持；`ShowWinbar(false)` 仍 alpha0/transparent，auto-hide 回 1078。
- **实测（05:57:16 开机；用户运行 1 分钟后）**：autohide 05:57:59 启动（v0.25）；Start 05:58:04 与本次验证 big=True→tray 1032 ex=0x80088；Esc→tray 1078 ex=0x800A8；workarea 8 次采样均 0,0,1920,1080；DSH 还原 236,123,1296x828 ↔ max -8,-8,1936x1096；Win+G/Ctrl+Alt+G 正常；游戏模式 workarea 1080（HUD shown；collector_offline 时 /hud refresh 75, computed/output null 提示管理员快捷方式）。大栏截图 `_v025_final_start.png` 正常渲染。
- **后续**：启动链任何脚本不得再调用 `taskbar-hide.ps1 -Action show` 或 ABM_SETSTATE(2)，否则 auto-hide 失效回到 1032。Explorer 重启会令 XAML 空白，需重启。
