# Tatsukini-System-HoshinoOS-Theme

> **HoshinoOS for Windows 11** — Zebar 顶栏 + 自动隐藏悬浮 Dock + HoshinoOS 风格的原生 Windows 大底栏。
> 当前 **v0.21（2026-12-22）**：大幅降低侵入性——不再移动/缩放任何窗口、不再改 workarea 1080、游戏模式、静默守护、精简 Windhawk 注入。

[![License](https://img.shields.io/badge/license-Apache%202.0-5FD4DF.svg)](LICENSE)
![Platform](https://img.shields.io/badge/Windows%2011%2025H2-26200-0E2B37.svg)

---

## 它是什么

一套给 Windows 11 的「星野」主题壳层：

- **顶栏**（Zebar，1920×42）：**最左侧游戏模式按钮**、自绘光环品牌、工作区（GlazeWM 未启用时隐藏）、右侧系统托盘 / 音量 / 时钟。无最大化且顶部无遮挡时常显；鼠标到最顶可唤出；被窗口占用时让位。
- **小 Dock**（Zebar，436×104，`742,976`）：常驻自动隐藏；鼠标到屏幕最底出现，移出后 450ms 隐藏；大栏显示或游戏模式时强制隐藏。
- **大 Windows 栏**（原生任务栏，经 Windhawk Taskbar Styler `DockLike` 重绘，`0,1032,1920×48`）：
  - **开始菜单打开** 或 **有最大化窗口** 时显示；其余时间隐形（layered alpha=0）。
  - 最大化的窗口占 `0..1032`，大栏正好占 `1032..1080` 填满底部 — **不修改任何窗口尺寸/位置**。
- **游戏模式**（顶栏最左按钮 / `Ctrl+Alt+G`）：一键暂停全部自动操作，恢复原生 Windows 任务栏与普通窗口管理。
- **声音事件总线**（`daemon/soundd.py` + `sounds/`）、Windhawk 任务栏/时钟设置、完整安装/回滚文档。

> **v0.21 兼容性优先**：Windhawk 只保留 **Taskbar Styler、Taskbar Clock、Remove Shortcut Arrows**。
> 标题栏颜色 / 标题栏按钮 / 文件资源管理器 / 开始菜单 / 通知中心的重绘已禁用并恢复原生 ——
> 详见 [兼容性与已知限制](#兼容性与已知限制)。

---

## 快速使用

| 操作 | 行为 |
| --- | --- |
| **点顶栏最左「游戏模式」** | 进入游戏模式：隐藏顶栏/小 Dock，显示原生任务栏，停止窗口/大栏/壁纸等自动操作。顶栏也会隐藏，所以退出用热键或桌面快捷方式。 |
| **`Ctrl+Alt+G`**（或 `Ctrl+Alt+Shift+G`） | 切换游戏模式（进/出都行）。 |
| **桌面 `HoshinoOS 游戏模式开关.lnk`** | 切换游戏模式（顶栏不可用时的备用；点一次切换）。 |
| **按 Win** | 原生开始菜单 + 大栏（最大化时大栏本来就在）。关闭开始菜单后，若无最大化窗口大栏隐藏，小 Dock 回到自动隐藏。 |
| **最大化窗口** | 大栏显示并占底部 48px；窗口为真正 `WS_MAXIMIZE`（`-8,-8,1936x1048`），还原按钮正常；还原后大栏隐藏（若无开始菜单）。 |
| **鼠标触底** | 小 Dock 出现；移到 y<966 后 450ms 隐藏（在 Dock 顶 976 上方 10px 内保持）。最大化时不会唤出小 Dock（大栏常显）。 |
| **鼠标到屏幕最上** | 顶栏临时出现；无最大化/无顶部遮挡时顶栏常显。 |

### 游戏模式（v0.21）
- 入口：**顶栏最左按钮** / 桌面快捷方式 / `Ctrl+Alt+G`。
- 开启后：
  - 隐藏顶栏与小 Dock；**恢复原生 Windows 任务栏**（未重绘的、可正常点击的）
  - **停止所有窗口/工作区/大栏自动操作**（autohide 不再枚举窗口、不再改任务栏层/位置）
  - 不切桌面/虚拟桌面；**壁纸轮换跳过**；Watchdog 不补启 Zebar；UI 音效静默
  - 原生游戏全屏由 Windows 自己处理（独占全屏自动盖住任务栏）
- 退出：`Ctrl+Alt+G`、桌面快捷方式，或 `tools\game-mode.ps1 -Action off`。
- 游戏模式是**按会话**的：重启/重新登录（或手动重跑 `HoshinoOS Shell` 任务）会自动清除 `docs\game-mode.on`，回到正常主题；不会“卡在游戏模式”。

> 游戏模式进入后顶栏会隐藏，所以“顶栏最左按钮”只负责**进入**；退出请用热键或桌面快捷方式。

---

## 核心特性（v0.21）

### 1. 零窗口强改（解决“窗口被拉回 / 触底向上长高”）
v0.17–v0.20 曾为“最大化铺满 1080”做 `FillMaximizedWindows`、`ExtendWindowsToBottom`、workarea 1080 轮询 —— 会强制改窗口位置/高度，导致：
拖窗到底被拉回、下边触底窗口向上长高、最大化弹回、WebView/Web 应用异常。
**v0.21 全部移除**：
- 不调用 `ExtendWindowsToBottom` / `FillMaximizedWindows` / `FitMaximizedWindows`；不对普通窗口 `SetWindowPos`。
- **workarea 保持 Windows 原生 `0,0,1920,1032`**（仅启动/进入游戏模式时归一化一次，不循环重试）。
- 真最大化 = 系统原生 `-8,-8,1936x1048`（铺满 0..1032）；大栏在最大化时显示并占 `1032..1080` → 底部无空白、无细缝、无窗口强改。
- 窗口可以正常拖到屏幕底部，不再被拉回或长高。

### 2. 游戏模式（最大稳定性）
见上。进入后 autohide 只保留「读 flag + 热键」的极简循环（200ms 一次），所有覆盖层、任务栏切换、窗口枚举都停止。

### 3. 静默自启动（解决“定期脚本窗口打断游戏”）
- 三个计划任务统一改为 **`wscript.exe //B //Nologo run-hidden.vbs <脚本> [参数]`**：
  - `HoshinoOS Shell`（登录 +10s，最高权限，RestartCount=3 / 1min）
  - `HoshinoOS Watchdog`（登录 +30s，以及 **Once + 每 2 分钟 / P3650D** 的独立 TimeTrigger；最高权限；RestartCount=2）
  - `HoshinoOS Wallpaper`（登录 +20s，以及每 15 分钟；游戏模式下直接退出）
- `run-hidden.vbs` 是 GUI 的 `wscript.exe` 启动 PowerShell（`WindowStyle Hidden` + `sh.Run ..., 0, True`）→ **不再闪 PowerShell 控制台窗口**；任务设置 `Hidden=True`。
- Watchdog 只在缺失时补启（autohide / Zebar / soundd），不再每 2 分钟启动可见控制台；游戏模式只保 autohide/hotkey 与原生任务栏，不补启 Zebar。
- 进入游戏模式后，壁纸任务直接 `exit 0`（不切壁纸/桌面）。

### 4. 长期稳定性修复（v0.21）
- **根因**：v0.20 的 autohide 日志每个鼠标移动都写一行（state 含 cursor），日志数小时涨到 5MB+；22:08 日志轮转/写盘遇到 `System.IO.IOException (WinIOError)`，而落盘未保护、`catch` 里又写日志 → PowerShell 进程崩溃（WER 22:08:14 / 22:08:48 可证）；Watchdog 2 分钟后才恢复，期间 autohide 缺失；Explorer 也在 22:19 因 `COMCTL32.dll 0xc0000005` 崩溃重启。
- **修复**：
  - 所有 autohide 日志经 **Safe-Log**（`try/catch` 吞掉 IO 异常，绝不因写日志抛异常杀进程）；Watchdog 日志同样保护。
  - 状态日志**去掉 cursor/menu 等高频字段**：只在有意义的显隐切换时写一行；每 5 分钟 heartbeat；`autohide.log` >1MB 自动转 `.old`（原 4MB）。
  - 游戏模式极简分支；`startup.log` / `watchdog.log` 继续记录阶段与巡检。
  - `HoshinoOS Shell` 启动前等待 explorer/任务栏（≤30s）与 Windhawk（≤20s），`apply-taskbar-style` 最多重试 3 次并验证 Taskbar Styler enabled（v0.18 起保留）。
  - **Watchdog 触发器修复**：AtLogOn 触发器的 repetition 在 `Set-ScheduledTask` 后会停止排程；改为独立 `Once + every 2 min / 3650 days` TimeTrigger，重启/改任务后仍持续巡检。
  - **任务栏显示不再用 `ShowWindow`**：v0.20 `ShowWinbar(true)` 是“去掉 `WS_EX_LAYERED` + `ShowWindowAsync(5)`”，反复切换会令任务栏 XAML 空白（大栏消失、窗口 visible=True 但内容不画）；v0.21 保留 `WS_EX_LAYERED`，只通过 `SetLayeredWindowAttributes` 做 **alpha 0↔255** + 清/加 `WS_EX_TRANSPARENT`，不再 ShowWindow、不再摘 layered。
  - Explorer 稳定性：禁用 File Explorer Styler（OS26 Liquid Glass、XAML diagnostics）与 Caption Buttons Customizer（DWM/Explorer 注入）。

### 5. 兼容性修复（NEON SCOPE / MIXLINE 等 Web 软件）
高风险 Windhawk 模组已禁用（保留在 Windhawk 列表里，可随时手动再开）：
- ❌ `auto-custom-titlebar-colors` — include=`*`，**注入所有进程**（含 WebView2/Electron/Flutter 应用）改标题栏颜色；已禁用。
- ❌ `caption-buttons-customizer` — include=`dwm.exe,explorer.exe`，macOS 按钮、居中标题、Explorer tabs；DWM 级钩子影响所有窗口；已禁用。
- ❌ `windows-11-file-explorer-styler` — OS26 Liquid Glass，`xamlDiagnosticsHandling=alert`；已知 XAML diagnostics / Explorer 崩溃风险；已禁用。
- ❌ `windows-11-notification-center-styler`、`windows-11-start-menu-styler` — 系统 UI 注入；已禁用（开始菜单/通知恢复原生）。
- ✅ 保留：`windows-11-taskbar-styler`（大栏 DockLike 主题）、`taskbar-clock-customization`（时钟格式）、`remove-shortcut-arrows`（桌面箭头，低风险）。
- 叠加 **零窗口强改**（不再反复改 WebView2 窗口高度/位置），消除另一个导致 Web 应用卡死/自动保存超时的来源。
- 另已排除：TranslucentTB、ExplorerBgTool、ExplorerPatcher 残留；`CreateExplorerShellUnelevatedTask` 任务禁用。

> 修改后需**重启 Windows** 让任务栏 XAML、Windhawk 注入、Explorer 状态彻底恢复；NEON SCOPE / MIXLINE 也请重启后重试。

---

## 实测记录（2026-12-22 03:15–03:18）
- `startup.log` 03:15:17→03:15:27：explorer ready → Windhawk ready → apply verified attempts=1 → Zebar → soundd → autohide v0.21 pid=20544；任务结果 0。
- autohide v0.21：workarea 1080 → **1032** 归一成功；`max=True → big=True`（大栏可见，待重启后视觉验证）；**无 extended/fill-screen/workarea top= 日志**。
- 最大化 DSH：`331,96,1296x705 → -8,-8,1936x1048`，保持稳定；还原**精确回到 331,96,1296x705**（不再弹回/长高/改尺寸）。
- 游戏模式：顶栏按钮真实点击 → `game-mode.on` → `GAME MODE ON`；`Ctrl+Alt+G` → `GAME MODE OFF`；HTTP `/game/toggle` / `/game/status` 正常；桌面快捷方式参数正确。
- Watchdog：改为 wscript 静默 + 独立 TimeTrigger；手动运行 03:17:44 result=0；`NextRunTime` 正常排程；`consoleWindows` 查询为空。
- **待重启验证**：本会话任务栏 XAML 在前一轮 `ShowWindow` 切换后已坏（v0.20 遗留），v0.21 的大栏 alpha 显示、最大化填底、游戏模式原生任务栏需重启后确认。

---

## 兼容性与已知限制

1. **任务栏 XAML 只在“全新登录/重启后的首次渲染”可靠**：`ShowWindow` 隐藏/显示任务栏或重启 Explorer 可能让任务栏空白（窗口可见、不绘制）。v0.21 不再对任务栏调用 `ShowWindow`，仅 alpha 切换；若仍遇到空白 → 重启 Windows，不要反复重启 Explorer。
2. **大栏在最大化时也显示**（v0.21 新增，用于填满原生 1032 之外的 48px）；若你更喜欢最大化时只有窗口、无大栏，可改 `$wantBig = ($startOpen -or $max) -and (-not $game)` 去掉 `-or $max`，但底部 48px 会露出桌面（Windows 原生 workarea 行为）。
3. **Windhawk 精简**：Start/通知/Explorer/标题栏/标题栏按钮恢复原生；大栏的 DockLike 样式来自 Taskbar Styler，仍保留。想恢复某模组可 `windhawk-cli mod enable <id>`，但可能重新引入 Web 应用/Explorer 兼容问题（尤其 `auto-custom-titlebar-colors` 与 `caption-buttons-customizer`）。
4. **1920×1080 与用户路径写死**：`C:\Users\tatsukini\Desktop\HoshinoOS`、`tools/run-hidden.vbs`、Zebar/Windhawk/Python 路径、`topbar-autohide.ps1` 的 1920/1080/1032/976/742/436/top 42；换机器/分辨率/用户名请按 [docs/SETUP.md](docs/SETUP.md) 修改。
5. **没有运行 GlazeWM**（3.10.1 曾反复 0xC0000409）；窗口管理是原生 Windows；Zebar 仍工作。GlazeWM 的 `~/.glzr/glazewm/config.yaml` 仍保留，但 `startup_commands: []`。
6. **任务栏窗口存在 fake Shell_TrayWnd**（Zebar systray helper，标题同名）；脚本用 `FindWindow("Shell_TrayWnd","")` 空标题定位真正的 Explorer 任务栏。
7. **桌面图标显示**；无顶部窗口时顶栏会盖住顶部图标；窗口进入顶部或最大化时顶栏自动隐藏。
8. **重启/重登录后 `game-mode.on` 会被清除**（按会话）；如需常驻游戏模式可再点按钮。
9. **Explorer 崩溃史**：v0.21 已移出两个 Explorer 注入模组；若仍崩溃，请确认只启用 3 个保留模组，并把 Windows 错误报告里的 faulting module 告知我们。

---

## 环境要求

| 组件 | 版本 / 路径 |
| --- | --- |
| Windows 11 25H2 | Build 26200.9711；1920×1080 |
| Zebar | 3.3.1，`C:\Program Files\glzr.io\Zebar\zebar.exe`；pack 在 `%USERPROFILE%\.glzr\zebar\hoshinoos\` |
| Windhawk | v2.0 beta 1，`C:\Program Files\Windhawk\windhawk-cli.exe`；**只启用 3 个模组**（见上） |
| Python | 3.12（`soundd.py`；`--startup`） |
| 可选 | Flow Launcher（Alt+Space）、EarTrumpet、Auto Dark Mode、WinDynamicDesktop |

**不要同时启用**：TranslucentTB、ExplorerBgTool、ExplorerPatcher / StartAllBack 等注入 Explorer 的工具。完整冲突审计见 [docs/THIRD_PARTY_AND_CONFLICTS.md](docs/THIRD_PARTY_AND_CONFLICTS.md)。

---

## 仓库结构

```text
Tatsukini-System-HoshinoOS-Theme/
├─ README.md
├─ LICENSE / NOTICE                  Apache-2.0 + 第三方声明
├─ docs/
│  ├─ ARCHITECTURE.md               架构 / 实现 / v0.21 变更
│  ├─ SETUP.md                      安装、路径、任务、回滚、游戏模式、故障排查
│  ├─ CHANGELOG.md                  版本记录
│  ├─ THIRD_PARTY_AND_CONFLICTS.md  冲突审计
│  └─ screenshots/topbar_final.png   公开预览（仅 UI 裁切）
├─ tools/
│  ├─ topbar-autohide.ps1           ★ 顶栏 / 小Dock / 大栏 / 游戏模式 / 热键（核心）
│  ├─ ensure-shell.ps1              Watchdog（静默巡检，只补缺；游戏模式保原生）
│  ├─ shell-start.ps1 / start-shell.ps1  登录启动链（就绪等待、Windhawk 重试、startup.log）
│  ├─ apply-taskbar-style.ps1       Windhawk Taskbar Styler + 时钟 + 关 Win 拦截（不触碰其他模组）
│  ├─ game-mode.ps1                 游戏模式开关（-Action toggle|on|off）
│  ├─ run-hidden.vbs                无控制台窗口的 PowerShell 启动器（任务用）
│  ├─ hoshino-wallpaper.ps1         壁纸轮换（游戏模式跳过）
│  ├─ taskbar-hide.ps1 / desktop-icons.ps1 / shell-stop.ps1 / rollback-shell.ps1
│  ├─ topbar-workarea.ps1 / win-key-flow.ahk   [legacy，不再启动]
│  └─ make_sounds.py
├─ zebar/hoshinoos/
│  ├─ bar.html / dock.html / warmup.html / winrail.html
│  ├─ zpack.json / zebar.js / assets/
├─ daemon/soundd.py                 声音总线 + 游戏模式 HTTP 开关（/game/status,/game/toggle,/game/on）
├─ sounds/                          events.json + wav/ + ogg/
├─ windhawk/                        Windhawk 数据/模组/设置备份（最新为精简后）
└─ config/                          GlazeWM / Zebar 示例
```

> 本地运行日志（`docs\*.log`、`docs\autohide.log.old` 等）不入库；`windhawk` 备份按 v0.21 精简状态更新。

---

## 安装 / 还原 / 回滚

完整步骤见 **[docs/SETUP.md](docs/SETUP.md)**（路径/分辨率调整、Windhawk、Zebar 部署、计划任务、游戏模式、回滚、故障排查）。

要点：
1. 把仓库放入 `C:\Users\tatsukini\Desktop\HoshinoOS`（或改所有 `$root`/路径常量）。
2. Windhawk 只启用 3 个模组（Taskbar Styler / Clock / Remove Shortcut Arrows）；设置见 `windhawk/`。
3. 把 `zebar\hoshinoos\*` 复制到 `%USERPROFILE%\.glzr\zebar\hoshinoos\`。
4. 三个计划任务用 `wscript.exe //B //Nologo "...\tools\run-hidden.vbs" "...\tools\<script>.ps1"`（由 SETUP 提供注册命令；`Hidden=True`；Watchdog 要有独立 2 分钟 TimeTrigger）。
5. 重启一次 Windows。

**回滚**：`tools\shell-stop.ps1` 停外壳；`tools\rollback-shell.ps1` 更完整恢复；Windhawk 关掉 3 个模组即回原生；游戏模式随时 `Ctrl+Alt+G`。

---

## 版本记录

- **v0.1–v0.5**：Zebar 顶栏 / 悬浮 Dock / 声音总线 / Flow / 顶栏自动隐藏基础。
- **v0.6–v0.12**：大底栏探索、Windows 栏 layered 隐形、原生动作中心误判修正、SearchHost 开始菜单、顶栏窗口避让、Dock 回到底部自动隐藏。
- **v0.13–v0.14**：修正开机 `O:\Temp` 导致 `Add-Type` 失败；禁 TranslucentTB/ExplorerBgTool/ExplorerPatcher 残留；大栏 layered 方案确认。
- **v0.15–v0.17**：始终 1080 方向；layered 隐藏任务栏；大栏/小 Dock 首次成功；workarea 横跳、最大化留白探索（后证明窗口强改有副作用）。
- **v0.18**：Watchdog、Shell 任务失败重启、`startup.log`、就绪等待、Windhawk apply 重试、日志轮转。
- **v0.19**：点最大化弹回/细缝 → 恢复真最大化；Dock 保持区阈值 920→966；autohide 进程匹配 `-File.*`。
- **v0.20**：任务栏显示由“去 layered + ShowWindow”改为 alpha 0↔255（避免 XAML 空白；实测仍需重启验证）。
- **v0.21（当前）**：
  - **移除全部窗口/工作区强改**：不再 `ExtendWindowsToBottom` / `FillMaximizedWindows` / workarea 1080 轮询；workarea 固定 1032；最大化时大栏填满底部 48px；窗口拖到底不再回弹/长高。
  - **游戏模式**：顶栏最左按钮 + `Ctrl+Alt+G` + 桌面快捷方式；进入后原生任务栏、无覆盖层、无窗口/壁纸自动化、不切桌面。
  - **静默自启动**：三个任务改 `wscript + run-hidden.vbs`；Watchdog 独立 2 分钟 TimeTrigger（修 Set-ScheduledTask 后 repetition 停排）；消除定期脚本窗口。
  - **稳定性**：Safe-Log（IO 异常不再杀 autohide）、状态日志去 cursor、1MB 轮转、heartbeat；修 22:08 PowerShell 崩溃根因。
  - **兼容性**：禁用 5 个高风险 Windhawk 模组（全局标题栏/DWM 按钮/Explorer/Start/通知），只留 Taskbar Styler + Clock + Remove arrows；配合零窗口强改修复 NEON SCOPE / MIXLINE 等 Web 应用。
  - 实测见上；任务栏 XAML 恢复与大栏视觉需重启后复核。

---

## 许可证与致谢

- 本项目：**Apache License 2.0** — 见 [LICENSE](LICENSE)、[NOTICE](NOTICE)。
- 第三方（Windhawk 及模组作者、Zebar/GlazeWM、Flow Launcher、EarTrumpet、Auto Dark Mode、WinDynamicDesktop 等）归各自作者所有，本仓库不打包其二进制（`windhawk/` 仅为配置备份）。
- 感谢 Windhawk 社区模组作者、glzr.io（Zebar/GlazeWM）以及 DeepSeek Harness 的协助。
