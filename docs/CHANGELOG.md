# CHANGELOG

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
