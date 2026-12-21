# CHANGELOG

## v0.25 — 2026-12-22 06:05（任务栏 auto-hide → workarea 原生 1080 稳定；Start 大栏用 SWP_NOSENDCHANGING 升起）

- **目标回到 1080**：v0.24 的“原生 1032 + 最大化大栏填底”只是规避横跳，用户明确要 1080。v0.25 改用 Windows 原生**任务栏自动隐藏**：`HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\StuckRects3` 的 `Settings[8]=3`；AppBar 自行将 workarea 设为 `0,0,1920,1080`，autohide **完全不调用 SetWorkArea**（删除启动/循环调用，`SetWorkArea` 方法仅保留定义）。`ABM_SETSTATE`/`ABM_REMOVE`/注册表广播在 Win11 均无效且会被 Explorer 覆盖；需重启（或重启 Explorer）让 auto-hide 生效。
- **启动链**：`shell-start.ps1` 不再调用 `taskbar-hide.ps1 -Action show`（该脚本 ABM_SETSTATE(2) 会关闭 auto-hide 恢复 1032）；autohide 删除 `EnsureTaskbarVisible()` 调用；`show` 大栏不再依赖 ABM_SETSTATE；`StuckRects3 byte8=3` 重启后保持。
- **大栏显示（Start）**：auto-hide 任务栏隐藏时在 y=1078；Start 打开不会自动升起，`SetWindowPos` 普通调用会被弹回；改用 `SetWindowPos(h, TOPMOST, 0,1032,1920,48, SWP_NOSENDCHANGING(0x0400)|SWP_NOACTIVATE|SWP_SHOWWINDOW)` 可保持升起；`ShowWinbar(true)` 先 alpha255 + 该 SetWindowPos；`ShowWinbar(false)` alpha0 + SWP_TRANSPARENT，auto-hide 自动回 y=1078。大栏规则 `$wantBig = $startOpen -and (-not $game)`（最大化时不再显示大栏；max 满 1096）。
- **实测（05:57 重启，06:03–06:04）**：workarea `0,0,1920,1080`（8×500ms 采样唯一值）；start 收起/展开、最大/还原、游戏模式 ON/OFF 全程 1080；DSH 还原 `236,123,1296×828` ↔ 最大化 `-8,-8,1936×1096`；Start tray 1078→1032, ex 0x800A8→0x80088；Esc 后 1032→1078；大栏渲染正常（`_v025_final_start.png`）；Win+G 遮罩（hud.off 切换）、Ctrl+Alt+G 游戏模式正常；游戏模式 tray 1032 alpha255、HUD 显示（FPS 需管理员快捷方式，collector_offline）。`auto-hide` 开启时鼠标移至底边也会显示任务栏（原生行为）。
- **清理**：VRChat 缓存 25.0GB（Cache-WindowsPlayer + TextureDiskCache，世界/个人数据/日志/Tools 保留）；NVIDIA DXCache/GLCache；O:\Temp 的 WinGet/.net/PCL/GameRuntimeDoctor/wezterm 等；旧主题 zip（保留 v0.23）；删除 `docs/hud_presentmon.csv`（584MB 旧采集残留）。FL Studio Mobile 采样/工程、`llm.vhdx`、`550W_TEMP.vhd` 未动。清理后 C: 26.74GB free→重启后 8.46GB 为用户自己部署 Horizon Minecraft 所致。
- **备注**：重启 Explorer 后任务栏 XAML 会空白，需重启恢复；auto-hide 设置重启后保持。v0.24 的“1032 方案”未发布。

## v0.24 — 2026-12-22 04:18（重启后 workarea 1080↔1032 横跳修复）

- **现象（重启后）**：04:11:34 开机；autohide v0.23 04:12:19 启动；`workarea startup -> 1080 ok=True now=0,0,1920,1032`（返回 ok 但值仍是 1032）；随后循环每 2s 重试，`SetWorkArea` 短暂生效又被 AppBar 毫秒级拉回 → 外部采样看到 1080↔1032 横跳、窗口抖动（日志因写后才读仍为 1032 而几乎不记录）。重启后任务栏 XAML 已恢复渲染（天气/光环开始/搜索/图标/托盘正常）。
- **修复**：删除 PowerShell 侧**所有** `[HoshinoAutoHide]::SetWorkArea(...)` 调用（启动归一化 + 循环节流重试；game mode 已无）；不再尝试 1080。workarea 完全交给 Windows AppBar → 稳定 `0,0,1920,1032`。
- **大栏规则**：`$wantBig = ($startOpen -or $max) -and (-not $game)` —— 开始菜单或最大化时显示大栏，占 1032..1080 填满底部；最大化窗口 `-8,-8,1936x1048`（底 1040）与任务栏重叠 8px 无空白；还原/开始菜单关闭后隐藏。仍零窗口强改。
- **验证**：autohide v0.24（pid 12416→1856）；8s×16 采样 + 后续 5 次采样全部 `0,0,1920,1032`；还原 DSH `312,106,1296x828`（big=False bar=True）→ 最大化 `1936x1048`（big=True bar 后隐藏）→ 均 1032；游戏模式 ON/OFF 均 1032；Win+G 遮罩切换、Ctrl+Alt+G 游戏模式退出/进入均正常；开始菜单 big 切换正常。截图 `docs/screenshots/_v024_max_bottom.png`（本地）。
- **顺带优化**：poll 80→120ms，`PollHotkeys` 每次最多泵 64 条消息；CPU 由 ~28.6% 降至 ~23.4%（单核百分比）。workarea 不再重试后无额外窗口抖动。
- **结论**：Windows 11 taskbar AppBar 最终不允许 workarea 保持 1080；此前“稳定 1080”只在特定隐藏状态/旧会话出现，不可靠。现选择稳定优先：原生 1032 + 最大化大栏填底，无横跳无空白。游戏模式同样不改 workarea。

## v0.23 — 2026-12-22 04:10（游戏 HUD + Win+G 遮罩 + 游戏模式不改 workarea）

- **游戏模式 workarea 修正**：进/出游戏模式不再改 workarea，始终 0..1080（v0.21/0.22 曾临时切 1032，已移除）；游戏模式仅隐藏顶栏/小 Dock、显示原生任务栏、停自动化、HUD 显示。
- **游戏 HUD**：新 Zebar `hud` widget（300×104，`1606,14`，topmost、click-through/noactivate）：刷新率（DWM rateRefresh，75Hz）/ 计算帧率 Presented FPS / 实际输出帧率 Displayed FPS / 目标进程。`Win+G` 切换 `docs\hud.off` 遮罩；默认开、仅游戏模式显示；退出游戏模式 HUD 隐藏。
- **Win+G 解绑 Xbox Game Bar**：`disable-windows-shortcuts` 由禁用改为启用，设置 `DisableWinKey=0 / DisableCtrlEsc=0 / DisableWinG=1`（apply-taskbar-style 每次启动写入）；Win/开始菜单保持原生。
- **低级键盘钩子（WH_KEYBOARD_LL）**：Win+G 被系统占用（RegisterHotKey 1409），改由 autohide hook 接管：G down 时实时判断 Win（跟踪 `_winDown`，吞 Win-up 防开始菜单）/ Ctrl+Alt（跟踪+GetAsyncKeyState）；Win+G=HUD mask，Ctrl+Alt+G（+Shift 亦可）=游戏模式；Win 单独按仍 `start=True`。之前 `GetAsyncKeyState(Win)` 因吞 Win-up 残留导致 Ctrl+Alt+G 被误判为 Win+G，已改为显式跟踪。
- **FPS 采集**：`daemon/hud_collector.py`（PresentMon 2.6.1 MIT，tools/presentmon/ 附 LICENSE/THIRD_PARTY）：游戏模式内启 `PresentMon --output_stdout --no_console_stats --stop_existing_session --session_name HoshinoOS-HUD-<pid>`，解析 MsBetweenPresents / MsBetweenDisplayChange，聚合 2.5s → `docs/hud_metrics.json`；退出游戏模式停 PresentMon + `logman stop`；soundd `/hud` 读指标 + 前景 PID 选择 + DWM 刷新率；`/game/*` 已有、play_event 游戏模式静音。
- **重要限制与最终方案**：Windows 11 上 PresentMon 仅能在 RunAs/UAC 提权的交互进程启动（Task Scheduler 最高权限用户任务、SYSTEM、WTSQueryUserToken linked token、CreateProcessAsUserW 均 ETW access denied；SYSTEM 在 session 0 另报 failed to create hotkey window）。因此提供桌面快捷方式 `HoshinoOS FPS 采集（管理员）.lnk` → `tools/start-hud-elevated.vbs`（ShellExecute runas）→ 隐藏 `start-hud-elevated.ps1` → `python hud_collector.py --direct`。失败的 SYSTEM `HoshinoOS HUD Collector` 任务已移除；不启动采集器时 HUD 显示刷新率，FPS 显示 `--` 并提示管理员快捷方式。
- **实测**：shortcut UAC 启动 collector（admin=True direct=True）→ PresentMon 运行（cmd→PresentMon session 1）→ `/hud` 真实数据 `computed=78.1 output=2.7 target=cloudmusic.exe` / `2.0/1.6 msedgewebview2`；Win+G `hud.off` 切换 & HUD 显隐；Ctrl+Alt+G 退出/进入游戏模式；退出后 PresentMon 停止、HUD 隐藏、workarea 仍 1080；再进恢复 HUD+FPS。截图 docs/screenshots/hud_live.png、bar_gamebtn.png。
- 仍待重启：任务栏 XAML 恢复/大栏视觉、NEON SCOPE / MIXLINE 重试。

## v0.22 — 2026-12-22 03:48（真 1080 最大化 + 大栏仅开始菜单 + workarea 1080 兜底）

- 反馈：v0.21 的“最大化时大栏填 1032..1080”方案在任务栏 XAML 未恢复（或 DSH 全屏）时，底部显示一条 48px 空白；且最大化只能拿到 1032 高。
- 调整：正常模式 workarea 设回 **0,0,1920,1080**（启动时设置；被 AppBar 重置时每 2s 节流重试，日志 `workarea -> 1080 ok=...`）；真 `WS_MAXIMIZE` 原生铺满 **`-8,-8,1936x1096`**（0..1080）——**不写普通窗口、不 SW_RESTORE、不 Extend**。
- 大栏规则回到 **只在开始菜单打开时显示**；若 `workarea != 1080` 且存在最大化窗口，则自动回退显示大栏填 `1032..1080`（避免任何空白）。
- 游戏模式仍 workarea 1032 + 原生任务栏 + 零自动化；退出恢复 1080。
- 实测（03:47）：autohide 15940；`workarea startup -> 1080 ok=True`；DSH `max=True rect=-8,-8,1936x1096`（底 1088），截图 `_v022_max_bottom.png` 无空白；还原 `540,302,1296x705` → 再最大化 `1936x1096`；开始菜单 `big=True`→Esc `big=False`；游戏模式 ON `1936x1048/1032` → OFF `1936x1096/1080`。
- 仍待重启：任务栏 XAML 恢复、大栏视觉、NEON SCOPE / MIXLINE 重试。

## v0.21 — 2026-12-22 03:20（大降侵入：零窗口强改 + 游戏模式 + 静默守护 + 兼容性）

### 问题根因（两天使用反馈）
- **窗口拖到底被拉回 / 下边触底向上长高**：`ExtendWindowsToBottom(1032,1080)` 每 80ms 把底边在 1000..1079 的普通窗口高度强改成 1080；`workarea` 在 Explorer 重启后变 1080 又与 `Fill/Fit` 互相拉扯。日志 `extended normal windows to 1080: 1` 反复出现。
- **定期脚本窗口**：`HoshinoOS Watchdog` 每 2 分钟、`HoshinoOS Wallpaper` 每 15 分钟用 `powershell.exe -WindowStyle Hidden`（仍闪控制台）；`Hidden=False`。
- **长期稳定性**：autohide 状态日志含 cursor → 鼠标动一下写一行，日志 5MB+；22:08:14 / 22:08:48 PowerShell 因 `System.IO.IOException (WinIOError)` 崩溃（WER 可证），`catch` 里再 `Add-Content` 导致二次抛出/进程死亡；Watchdog 2 分钟后才拉回，22:19:42 Explorer 又因 COMCTL32 0xc0000005 崩溃重启。
- **兼容性**：`auto-custom-titlebar-colors` include=`*` 注入所有进程；`caption-buttons-customizer` 注入 dwm/explorer（macOS 按钮/居中标题/Explorer tabs）；`windows-11-file-explorer-styler` OS26 Liquid Glass + `xamlDiagnosticsHandling=alert`；这些对 WebView2/Flutter/Electron 与 Explorer 高风险；加上窗口强改，NEON SCOPE 20:49 “Final autosave flush timed out / 未返回详情”、MIXLINE gRPC `Too many pings` 等异常。

### 修复
- **零窗口强改**：autohide 不再调用 `ExtendWindowsToBottom` / `FillMaximizedWindows` / `FitMaximizedWindows`；workarea 仅启动/进入游戏模式时归一化为 native `0,0,1920,1032` 一次，不再循环重试；不 SetWindowPos 普通窗口。真最大化 `-8,-8,1936x1048`；**大栏规则改为「开始菜单 或 有最大化窗口」** → 任务栏占 1032..1080 填满底部，无空白、无细缝、无窗口强改。
- **游戏模式**：顶栏最左新增手柄按钮（`bar.html`，`fetch /game/toggle`）；`soundd.py` 新增 `/game/status`、`/game/toggle`、`/game/on`，游戏模式静默 `play_event`；`docs\game-mode.on` 为标志；autohide 进入极简分支（隐藏顶栏/小 Dock、`ShowWinbar(true)` 原生任务栏、workarea 1032、仅轮询热键/flag，200ms）；`Ctrl+Alt+G`（及 `Ctrl+Alt+Shift+G`）全局热键；`tools\game-mode.ps1` + 桌面 `HoshinoOS 游戏模式开关.lnk`；`hoshino-wallpaper.ps1` 游戏模式直接退出；Watchdog 游戏模式不补启 Zebar、只保 autohide/hotkey 与原生任务栏；`shell-start` 登录重置 `game-mode.on`（按会话）。
- **静默启动**：新增 `tools/run-hidden.vbs`（wscript GUI → PowerShell 隐藏，`sh.Run ..., 0, True`）；三个任务改 `wscript.exe //B //Nologo run-hidden.vbs <script>` 且 `Hidden=True`；`ensure-shell`/`shell-start` 启 autohide 也走 run-hidden。**Watchdog 增加独立 Once TimeTrigger（every 2min, P3650D）** —— 修复 `Set-ScheduledTask` 后 AtLogOn 触发器 repetition 停止排程的问题（原 03:14:38 后不再运行）。
- **稳定性**：autohide 引入 `Write-Log`（try/catch 吞 IO 异常）；状态日志取消 cursor/menu/inBottom 高频字段（仅有意义切换 + 每 5 分钟 heartbeat）；`autohide.log` >1MB 转 `.old`；`ensure-shell` Log 保护；`_typeerr` 写保护；`catch` 仅 Safe-Log；仍保留 pidfile+进程匹配、启动就绪等待、Windhawk apply 重试与验证。
- **任务栏显示**：`ShowWinbar(true)` 改为保留 `WS_EX_LAYERED`，清 `WS_EX_TRANSPARENT`，`SetLayeredWindowAttributes alpha=255`；不再去 layered/ShowWindow（v0.20 反复 ShowWindow 曾让任务栏 XAML 空白）；隐藏仍 alpha=0 + transparent。
- **Windhawk 精简**：禁用 `auto-custom-titlebar-colors`、`caption-buttons-customizer`、`windows-11-file-explorer-styler`、`windows-11-notification-center-styler`、`windows-11-start-menu-styler`；只保留 `windows-11-taskbar-styler`、`taskbar-clock-customization`、`remove-shortcut-arrows`。
- **实测（03:15–03:18）**：v0.21 启动 10s 成功；workarea 1032；无 extended/fill 日志；DSH `331,96,1296x705 ↔ -8,-8,1936x1048` 精确往返；按钮点击→`GAME MODE ON`、`Ctrl+Alt+G`→`GAME MODE OFF`；HTTP 端点 normal；Watchdog 手动/wscript 成功、NextRunTime 排程、consoleWindows 为空；桌面快捷方式参数正确。
- **待验证**：任务栏 XAML 在旧会话已被 v0.20 弄坏，v0.21 大栏视觉（最大化填底）与游戏模式原生任务栏需重启后确认；NEON SCOPE / MIXLINE 需重启后重试。


## v0.19 — 2026-12-20 02:35（最大化弹回/细缝 + Dock 不隐藏）

- **最大化 bug**：v0.17–v0.18 的 `FillMaximizedWindows` 用 `SW_RESTORE` 把 zoomed 窗口转成普通全屏窗口。结果：点标题栏最大化按钮 → OS 先真最大化 → autohide 立刻恢复为普通窗口（看起来“迅速弹回未全屏”），普通窗口的 DWM 边框/圆角在左/右/下留 1–2px 细缝，按钮也变回“最大化”；且 DSH 自己还会恢复到旧的普通窗口位置（曾出现 -452,42,1920x1080）。
  - 修复：**删掉 FillMaximizedWindows 的转换调用**；让 `SetWorkArea(0,1080)` 生效/保持（被重置时每 2s 节流重试）；真 `WS_MAXIMIZE` 窗口由系统原生铺满 `-8,-8,1936x1096`，保留隐藏边框与“还原”按钮。
  - 实测：还原 `182,87,1535x656` → 最大化 `-8,-8,1936x1096` 稳定保持 3s；workarea 持续 1080；无 fill-screen；截图 `_maxfinal.png` 无细缝。
- **小 Dock 移出后不隐藏**：`inBottomArea` 阈值是 `y≥920`，Dock 顶在 976 → 鼠标移到 920..975（例如 960/969）仍被当成“底部区”，所以不隐藏，直到点击别处（光标离开或菜单）。改为 **`y≥966`**（Dock 顶上方 10px）；日志实测 `cursor=990,960 → inBottom=False → 下一状态 dock=False`，窗口可见性 `dockVis=False`。
- **watchdog/shell-start 的 autohide 进程匹配**：从 `CommandLine -like '*topbar-autohide.ps1*'` 改为 **`-match '-File.*topbar-autohide\.ps1'`**，避免其它提到脚本名的命令被误算成 autohide 实例（实测中曾导致 watchdog 误判 cmdCount=1 不启动）；pidfile+进程存活仍保留。
- 当前：autohide 16924 存活；workarea 0,0,1920,1080；DSH `zoom=True -8,-8,1936x1096`；autohide.log 无 fill-screen；`workarea` 稳定；Dock 隐藏。


## v0.18 — 2026-12-20 02:12（开机自启动加固）

- 开机自启动稳定性审计：01:38 开机（加固前）实跑成功（taskbar-style 01:39:06 → autohide 01:39:16 → start=True）；当前单 autohide 稳定；旧格式日志确认是 12/19 历史段，不是重复控制器。
- 新增 `tools/ensure-shell.ps1` + 计划任务 **`HoshinoOS Watchdog`**（登录+30s、每 2 分钟；最高权限；IgnoreNew）：只补缺——autohide 缺失→启动；Zebar 缺失→warmup→dock→bar；Zebar 在但窗口缺失→补窗口；soundd 未监听→启动；shell-start 进行中跳过；日志 `docs/watchdog.log`。
  - autohide 判定用 **pidfile+进程存活 或 命令行匹配**（修复提权进程 CommandLine 在非提权查询下为空导致的误判/重复启动风险）。
- `HoshinoOS Shell` 设置失败重启：RestartCount=3、RestartInterval=1min（需管理员；已通过 RunAs 写入）。
- `shell-start.ps1`：`docs/startup.log` 阶段日志；等待 explorer/Shell_TrayWnd（≤30s）；等待 Windhawk（≤20s）；`apply-taskbar-style` 最多重试 3 次并验证模组 enabled；TEMP 安全修复保留。
- `topbar-autohide.ps1`：日志 >4MB 自动轮转 `.old`；`startup.log` >512KB、`watchdog.log` >1MB 同理。
- 实测：watchdog 空跑 `actions=none`；停 autohide 后 watchdog 自动恢复（新 pid 存活、任务栏仍 layered）；加固版 `HoshinoOS Shell` 手动触发约 10s 完成（startup.log：ready / windhawk ready / apply verified attempts=1 / autohide alive）。
- 待下次重启复核自动启动（加固版尚未经历一次完整开机）。

本主题在 2026-12-19 晚 ~ 2026-12-20 凌晨集中开发。这里保留主要版本节点（完整开发日志未入库）。

## v0.17 — 2026-12-20 01:54（当前）

- **修复 workarea 在 1032↔1080 横跳**：不再调用/重试 `SetWorkArea`（AppBar 会把 1080 拉回 1032，重试导致横跳）。
- **最大化窗口不再留白**：新增 `FillMaximizedWindows(1080)`——每轮把真正 `WS_MAXIMIZE` 窗口 `SW_RESTORE` 后设为普通窗口 `0,0,1920,1080`，避免被吸附到 1032（实际只到 1040）；`HasMaximizedWindow()` 继续把全屏普通窗口视为最大化。普通窗口底边 1000..1079 仍延伸到底。
- 用户确认：**大栏 + 小 Dock 功能成功**；workarea 横跳修复。
- 审计后清理：TranslucentTB 禁自启；ExplorerBgTool 反注册；ExplorerPatcher 残留任务禁用（详见 THIRD_PARTY_AND_CONFLICTS）。
- 该版本发布到 GitHub（tag `v0.17`）。

## v0.16 — 2026-12-20 01:38

- 自定义化软件冲突审计与清理（见上）。
- Explorer 重启后：任务栏如未 layered 且大栏应隐藏 → 自动重新 layered；workarea 被重置时重试设 1080（后被 v0.17 移除，避免横跳）。
- 实测 workarea 仍可能被 AppBar 锁回 1032；Fit 保证窗口 1080。

## v0.15 — 2026-12-20 01:33

- 按用户要求「不用底部大栏可见就 1032，一直保持 1080」：尝试始终 1080，去掉大栏可见时 1032 分支。
- **任务栏隐藏改为 WS_EX_LAYERED + WS_EX_TRANSPARENT + alpha=0**（不再 ShowWindow 隐藏/显示）——解决“大栏被触发了但任务栏 XAML 空白/不渲染”的问题。**首次大栏成功**。
- `SetWorkArea(0,1080)` 一度成功（workarea 0,0,1920,1080），但 Explorer 重启后又被 AppBar 拉回 1032；引发后续横跳。

## v0.14 — 2026-12-20 01:30

- 发现本机 Win11 开始/搜索面板 = **SearchHost**（标题“搜索”），不是 StartMenuExperienceHost；`StartMenuVisible()` 改为 SearchHost / StartMenuExperienceHost 任一可见窗口即真；新增 `StartHostForeground()`（前台进程为 SearchHost/StartMenuExperienceHost 也真）。
- 日志首次出现 `start=True ... big=True ... tb=True dock=False`——大栏触发逻辑正确；但当前会话任务栏因之前 ShowWindow 空白，画面仍看不到 → 引出 v0.15 layered 方案。
- 停止浪费时间的窗口监测/OSK 测试，清理临时脚本。

## v0.13 — 2026-12-20 01:19

- 重启后 autohide 不启动的根因：`TEMP=O:\Temp` 开机瞬间未就绪 → `Add-Type: 系统找不到指定的路径` → 强制 `TEMP/TMP=C:\Users\tatsukini\AppData\Local\Temp`（shell-start 与 autohide）。
- Windhawk 弹窗根因：TranslucentTB 的 `ExplorerTAP.dll` 抢 XAML diagnostics → 禁 TranslucentTB 自启、结束进程。
- 重跑 shell 后 autohide 正常。

## v0.12 — 2026-12-20 01:12

- 小 Dock 回到底部原位 `742,976`（取消上移 48px）；**不再常驻**：无论是否最大化都自动隐藏，仅触底显示。
- 图标恢复显示；底部空间放开（普通窗口延伸至 1080、最大化 fit 1080）。
- 顶栏保持 v0.11 窗口规则。
- DWM cloaked 过滤：UWP 关闭后仍 IsWindowVisible → 不再误判 topBlocked（Settings 案例）。

## v0.11 — 2026-12-20 01:09

- 按 0:40 反馈回到双模式互斥：大栏只在打开开始菜单时显示；小 Dock 强制隐藏且触底不出；Win 键原生开始菜单。
- 顶栏规则：最大化窗口或顶部 42px 内有普通窗口 → 隐藏；鼠标到最顶或无最大化且顶部无窗口 → 显示。
- 顶部 AppBar/工作区顶部 42 不可用 → 顶栏 auto-hide 避让；最初 1 秒截图的大栏+小 Dock 同显是 autohide 没启动的瞬态（v0.13 修）。
- 大栏隐藏时曾用窗口延伸补底部空白；winrail 被移除（v0.9）；旧底衬/旧 AHK 保留但不再启动。

## v0.10 — 2026-12-20 00:47

- 曾尝试“大 Windows 栏常驻 + 顶栏只触顶 + 图标恢复”（用户要求解决底部空白/顶栏压标题栏/Win 键被 mod 禁用）。后续反馈要求 Win-only，被 v0.11/v0.12 取代。
- `disable-windows-shortcuts` 停用 → Win 原生开始菜单；AHK 停用。

## v0.9 — 2026-12-20 00:44

- 去掉“啥都没有的大底栏”：彻底移除 winrail 底衬（不再启动）；用户接受底部暂时透明/延伸。
- 自动隐藏修复：`ABM_SETSTATE(2)` 拉回被 auto-hide 收起（0,1078）的任务栏（0,1032）。

## v0.8 — 2026-12-20 00:40

- 按澄清：大栏与小 Dock 双模式互斥；小 Dock 原规则；Win 模式强制隐藏 Dock；Win→开始菜单 + 大栏；自绘光环替代星星开始图标（`hoshino_halo.png`）；禁用顶栏/Dock 浏览器右键菜单。

## v0.7 — 2026-12-20 00:38

- 尝试大栏常驻 + 常规 Dock 上移 48px 同时显示（后按 0:40 反馈回退）；`ShowWinbar`/ABM 保底；顶部 AppBar/SPI 顶部 42 不可用的结论；桌面图标隐藏（后恢复）。

## v0.6 — 2026-12-20 00:34

- 首次实现“常规 Dock + Win 键唤出原生 HoshinoOS 风格 Windows 栏”：winrail 覆盖原生栏、原生始终渲染、`ABM_SETSTATE` 修复 auto-hide；Taskbar Styler DockLike 主题成功渲染。

## v0.1–v0.5 — 2026-12-19 晚

- HoshinoOS Zebar 顶栏 / 悬浮 Dock；托盘/音量/时钟；声音事件总线 `soundd.py` + `sounds/`；Flow Launcher 替代 Win；顶栏自动隐藏/停留区/菜单保持；`ABM` 与工作区基础；壁纸任务；Windhawk 若干主题模组。
