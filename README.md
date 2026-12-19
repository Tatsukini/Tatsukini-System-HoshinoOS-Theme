# Tatsukini System — HoshinoOS Theme

> 一套为 Windows 11（25H2 / Build 26200）打造的 HoshinoOS 深青玻璃主题外壳：
> **Zebar 顶栏 + 自动隐藏悬浮 Dock + HoshinoOS 风格的原生 Windows 任务栏（Win 键唤醒）**，
> 配合 Windhawk 模组完成任务栏 / 开始菜单 / 通知中心 / 文件资源管理器的统一重绘。

![HoshinoOS 顶栏](docs/screenshots/topbar_final.png)

当前版本：**v0.19**（2026-12-20） · 许可证：[Apache-2.0](LICENSE) · 第三方声明：[NOTICE](NOTICE)

> 本仓库是这份 HoshinoOS 外壳的**最新可运行副本**：脚本、Zebar 组件、Windhawk 设置、
> 音效、文档与干净的 UI 截图。运行日志、个人桌面/聊天截图、Quark 清理记录等已剔除。
> 脚本与配置按 **1920×1080** 与当前机器的用户目录 `C:\Users\tatsukini\Desktop\HoshinoOS`
> 写死；换机器/分辨率/路径请先看 [docs/SETUP.md](docs/SETUP.md) 的“路径与分辨率”一节。

---

## 目录

- [它长什么样 / 怎么用](#它长什么样--怎么用)
- [核心特性](#核心特性)
- [交互规则（最终版 v0.17）](#交互规则最终版-v017)
- [它是怎么工作的（速览）](#它是怎么工作的速览)
- [开机自启动与稳定性（v0.18）](#开机自启动与稳定性v018)
- [环境要求](#环境要求)
- [仓库结构](#仓库结构)
- [安装 / 还原](#安装--还原)
- [兼容性与已知限制](#兼容性与已知限制)
- [版本记录](#版本记录)
- [许可证与致谢](#许可证与致谢)

---

## 它长什么样 / 怎么用

| 组件 | 说明 |
| --- | --- |
| **顶栏** | Zebar 顶栏（1920×42）：自绘**星野光环**品牌、`ARG SHELL`、右侧系统托盘 / 音量 / 时钟（`HH:mm` + `MM.dd`）。默认无最大化窗口且顶部无窗口时显示；规则见下。 |
| **小 Dock（常规底栏）** | Zebar 悬浮 Dock（436×104，`742,976`，7 个应用图标）。**始终自动隐藏**，鼠标到屏幕最底才出现。 |
| **大 Windows 栏（Win 栏）** | 原生 Windows 任务栏经 Windhawk **Taskbar Styler `DockLike`** 重绘：悬浮深青玻璃、天气、**光环开始按钮**、搜索、应用图标/运行指示、完整系统托盘、时钟。**只在打开开始菜单时显示**。 |
| **开始菜单 / 通知中心 / 文件资源管理器** | 由 Windhawk 的 Start Menu Styler / Notification Center Styler / File Explorer Styler / Caption Buttons / Auto Titlebar Colors 等统一成 HoshinoOS 风格。 |

**一句话操作：**

- **按 Win** → 打开经过美化的开始菜单，**同时底部弹出大 Windows 栏**（此时小 Dock 强制隐藏，鼠标触底也不会出现）。
- **再按 Win 或点击栏外** → 开始菜单关闭 → 大栏隐藏；小 Dock 恢复为“自动隐藏”状态（鼠标到最底才出现）。
- **鼠标到屏幕最上** → 顶栏出现；有最大化窗口或普通窗口占据顶部 42px 时顶栏自动隐藏（鼠标到顶时仍可唤出）。
- **鼠标到屏幕最下** → 小 Dock 出现；移开 450ms 后隐藏。
- **Flow Launcher** 仍为 `Alt + Space`；**Win 键本身不再被模组拦截**（`disable-windows-shortcuts` 已停用）。
- 桌面图标保持显示；最大化/全屏窗口铺满 **0..1080**（见“兼容性与已知限制”）。

---

## 核心特性

- **双底栏、互斥显隐**：小 Dock（Zebar）与大栏（原生任务栏）不同时出现；大栏打开时小 Dock 强制隐藏且触底不出。
- **大栏按 Win 触发**：在大栏隐藏时，通过 `WS_EX_LAYERED + WS_EX_TRANSPARENT + alpha=0` 把原生任务栏“隐形但保留渲染”；Win→开始菜单出现时仅去掉 layered → 任务栏瞬间显现，**不再用 `ShowWindow` 隐藏/重显（那样会让任务栏 XAML 空白）**。
- **开始菜单识别**：本机 Win11 的 Start/Search 面板由 `SearchHost`（标题“搜索”）承载；检测“可见的 `SearchHost` / `StartMenuExperienceHost` 窗口”或“前台进程是它们”。DWM cloaked 窗口会被过滤。
- **顶栏智能避让**：有最大化窗口、或任何普通窗口进入顶部 42px → 顶栏隐藏；鼠标到最顶可临时唤出；无最大化且顶部无窗口 → 常显。UWP 应用（如设置）也计入。
- **真最大化 + workarea 1080**：workarea 设为 `0,0,1920,1080`（被重置时节流重设）；真正的 `WS_MAXIMIZE` 窗口原生铺满 `-8,-8,1936x1096` —— 保留正常最大化的隐藏边框/还原按钮，不再用 `SW_RESTORE` 转普通窗口（不会“弹回+细缝”）；普通窗口底边 1000..1079 仍延伸至 1080。
- **统一视觉**：Windhawk Taskbar Styler DockLike 主题 + HoshinoOS 深青/青边/粉青高亮/星野光环；Taskbar Clock Customization；Start/Notification/Explorer/标题栏/按钮/快捷方式箭头等主题模组。
- **HoshinoOS 声音事件总线**：`daemon/soundd.py` 监听 `127.0.0.1:57822`，`sounds/events.json` + ogg/wav 音效（UI 点击/悬停/错误/通知/启动/关机等）。
- **自绘图标**：`zebar/hoshinoos/assets/hoshino_halo.png`（粉金发光斜椭圆环 + 高光弧 + 星芒），用于顶栏品牌与大栏开始按钮；旧的 `hoshino_start.png` 仅作备用。
- **干净右键**：Zebar 页面禁用 WebView 浏览器右键菜单；原生大栏保留系统任务栏/开始/应用跳转/托盘的原生右键菜单。
- **可回滚**：`tools/shell-stop.ps1`、`tools/rollback-shell.ps1`、`tools/taskbar-hide.ps1`、Windhawk 模组开关与备份数据都在仓库里。

---

## 交互规则（最终版 v0.17）

### 顶栏（42px，位于 `0,0,1920x42`）

| 条件 | 行为 |
| --- | --- |
| 存在最大化窗口（真正的 zoomed，或被转成全屏 1080 的普通窗口） | 隐藏（鼠标到最上方 `y≤5` 可临时显示） |
| 任意可见普通窗口与顶部 42px 区域重叠 | 隐藏（鼠标到最上方可临时显示） |
| 无最大化窗口 **且** 顶部区域无普通窗口 | **常显** |
| 鼠标到最上方（`y≤5`）或顶栏区域 `y≤46` 内 | 显示；离开顶栏区域且不满足常显条件 → 450ms 后隐藏 |

- 游戏前台（见 `topbar-autohide.ps1` 中 `Games` 列表）时全部隐藏。
- 桌面图标显示；顶栏显示时会盖住顶部图标（用户已接受；顶栏在窗口进入顶部区域时自动让位）。

### 小 Dock（436×104，`742,976`）

| 条件 | 行为 |
| --- | --- |
| 默认（无论有无最大化窗口） | **隐藏** |
| 鼠标到屏幕最底（`y≥1074`） | 显示 |
| 鼠标在 Dock 区域（`y≥966`，Dock 顶 976 上方 10px）或菜单打开 | 保持显示 |
| 指针离开底部区域 | 450ms 后隐藏 |
| 大栏（Win / 开始菜单）显示时 | **强制隐藏；触底也不唤出** |
| 游戏前台 | 隐藏 |

### 大 Windows 栏（原生任务栏，`0,1032,1920x48`）

| 条件 | 行为 |
| --- | --- |
| 默认（开始菜单未打开） | 隐藏（layered + 透明 + 点击穿透；任务栏窗口仍存活并保持渲染） |
| 按 Win → 开始菜单 / 搜索面板打开 | 大栏出现；小 Dock 强制隐藏 |
| 再按 Win / 点击栏外 / 开始菜单关闭 | 大栏隐藏；小 Dock 回到自动隐藏 |
| 大栏显示时最大化/满屏窗口 | 仍为 0..1080（不缩到 1032）；大栏覆盖底部 48px（“不用管有没有遮挡”） |

> 注：开始菜单与大栏**同时出现**；本主题没有把 Win 键改成“只弹大栏不弹开始菜单”。Win 键已恢复原生行为。

### 显示 / 最大化

- 屏幕：1920×1080；`SetWorkArea(0,1080)` 生效后 workarea = `0,0,1920,1080`；若被 AppBar 重置则每 2s 节流重设一次。
- **真最大化**：保持 `WS_MAXIMIZE`，由系统按 workarea 1080 自动布局为 `-8,-8,1936x1096`（四周隐藏边框、标题栏按钮为“还原”）；**不再** `SW_RESTORE`/转普通窗口（v0.17–v0.18 的 `FillMaximizedWindows` 会造成“点最大化后弹回普通窗口 + 左右下细缝”，v0.19 已移除）。
- 普通窗口如果底边在 1000..1079 会被延伸到 1080；大栏显示时也不缩窗口，只覆盖底部 48px。
- 顶栏工作区顶部为 0（不保留顶部 42px 空间）：窗口进入顶部区域时顶栏自动隐藏，保证标题栏可拖动/最大化/关闭。

---

## 它是怎么工作的（速览）

```text
注册表/登录
  └─ Scheduled Task「HoshinoOS Shell」(最高权限)
       └─ tools\start-shell.ps1 → tools\shell-start.ps1
            ├─ 清理旧 autohide / AHK / Zebar
            ├─ tools\apply-taskbar-style.ps1 (Windhawk: Taskbar Styler + 时钟 + 停用 Win 拦截)
            ├─ tools\taskbar-hide.ps1 -Action show (确保真任务栏存在)
            ├─ Zebar: warmup → dock → bar
            ├─ daemon\soundd.py (端口 57822)
            ├─ tools\desktop-icons.ps1 -Action show
            └─ tools\topbar-autohide.ps1 (常驻, 80ms 轮询)
                  ├─ 顶栏：topBlocked / maximized → 显示/隐藏
                  ├─ 小 Dock：仅触底显示；大栏打开时强制隐藏
                  ├─ 大栏：SearchHost/StartMenuExperienceHost 可见或前台 → ShowWinbar(true/false)
                  ├─ workarea 维持 0..1080 → 真最大化窗口原生铺满 1096
                  └─ ExtendWindowsToBottom(1032→1080)
```

关键文件：

- `tools/topbar-autohide.ps1` — 顶栏 / 小 Dock / 大栏的全部显隐规则、workarea 适配、窗口全屏化。**核心文件**。
- `tools/shell-start.ps1` / `start-shell.ps1` — 登录启动链；`apply-taskbar-style.ps1` — 写入 Windhawk 任务栏主题与时钟设置。
- `tools/taskbar-styler-settings.json` — Taskbar Styler 的 DockLike + HoshinoOS 主题完整设置（14 组 controlStyles）。
- `zebar/hoshinoos/` — Zebar 组件：`bar.html`（顶栏）、`dock.html`（小 Dock）、`warmup.html`、`winrail.html`（旧底衬，保留但不再启动）、`zpack.json`、`assets/hoshino_halo.png`、`zebar.js`。
- `daemon/soundd.py` + `sounds/` — 音效服务与素材。
- `windhawk/` — Windhawk 数据备份与运行设置（见下）。
- 详细实现/踩坑见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)；冲突审计见 [docs/THIRD_PARTY_AND_CONFLICTS.md](docs/THIRD_PARTY_AND_CONFLICTS.md)。

### 开机自启动与稳定性（v0.18）

- **计划任务**
  - `HoshinoOS Shell`：登录后延迟 10s；最高权限；`IgnoreNew`；`RestartCount=3`、`RestartInterval=1min`；动作 `start-shell.ps1` → `shell-start.ps1`。
  - `HoshinoOS Watchdog`：登录后 30s 起 + 每 2 分钟重复；最高权限；执行 `tools/ensure-shell.ps1`。**只补缺，不重启 Explorer/Zebar**：autohide 缺失→启动；Zebar 缺失→补启 warmup→dock→bar；Zebar 在但 bar/dock 窗口缺失→只补该窗口；soundd 未监听→启动；`shell-start/start-shell` 运行中则跳过。日志 `docs/watchdog.log`。
  - `HoshinoOS Wallpaper`：登录 + 每 15 分钟（可选）。
- **`shell-start` 加固**
  - 写 `docs/startup.log`（每阶段时间戳）；启动前等待 explorer + `Shell_TrayWnd` 就绪（最多 30s）；等待 Windhawk 进程/CLI 就绪（最多 20s）。
  - `apply-taskbar-style.ps1` 最多重试 3 次，并验证 `windows-11-taskbar-styler` 为 enabled 后才算成功。
  - 开头强制 `TEMP/TMP` 到本地 Temp（防开机 `O:\Temp` 未就绪导致 Add-Type 失败）；关键阶段全部记入 `startup.log`。
- **日志轮转**：`autohide.log > 4MB`、`startup.log > 512KB`、`watchdog.log > 1MB` 自动转 `.old`。
- **实测（02:11–02:12）**
  - watchdog 空跑：`actions=none`（`autohide=True pid=... pidAlive=True cmdCount=1`，无重复进程）。
  - 恢复测试：`autohide.stop` 停掉 autohide → watchdog 日志 `autohide missing -> starting` → 新 autohide 存活、任务栏仍 layered、状态恢复；随后仅 1 个 autohide。
  - 手动触发加固后的 `HoshinoOS Shell`：`startup.log` 02:11:45 begin → 02:11:47 old helpers stopped / windhawk ready → 02:11:48 apply verified=True attempts=1 → 02:11:53 Zebar launched → 02:11:55 autohide pid 13684 alive → done（约 10s）。
- **注意**：本机 01:38 那次开机（加固前）实跑成功（taskbar-style 01:39:06 → autohide 01:39:16 → `start=True`）。加固后的版本目前只做了手动任务触发测试；**下次重启**后可看 `docs/startup.log` 与 `docs/watchdog.log` 复核自动启动。watchdog 只保证“组件在跑”，任务栏若出现会话级渲染损坏仍需重启 Windows（它不会重启 Explorer）。

---

## 环境要求

本主题当前在以下环境验证（**按此写死，其他环境需要调整**）：

| 项 | 版本 / 说明 |
| --- | --- |
| 系统 | Windows 11 **25H2**，Build **26200.9711**（`ProductName` 注册表仍显示 Windows 10 Pro，属正常兼容字段） |
| 分辨率 | **1920×1080**（脚本内常量：1920/1080、Dock 742+436、任务栏 1032..1080、顶栏 42 等） |
| Windhawk | **v2.0 beta 1**（`windhawk-cli 2.0.0-beta.1`） |
| Zebar | **3.3.1**（`C:\Program Files\glzr.io\Zebar\zebar.exe`） |
| Python | 3.12（`C:\Users\tatsukini\AppData\Local\Programs\Python\Python312\python.exe`），用于 `daemon/soundd.py` 与 `tools/make_sounds.py` |
| Flow Launcher | 2.1.4（`Alt+Space`；非必需） |
| 其他已装（可选/不注入） | EarTrumpet 2.3.0、Auto Dark Mode、WinDynamicDesktop 5.7.0、GlazeWM 3.10.1（已装但未运行） |
| 项目路径 | 脚本按 `C:\Users\tatsukini\Desktop\HoshinoOS` 写死；本仓库放到该路径可直接用（或全局替换路径，见 SETUP） |
| 已排除的冲突项 | TranslucentTB（禁用自启）、ExplorerBgTool（已反注册）、ExplorerPatcher（已卸载，残留任务已禁用） |

Windhawk 模组（`windhawk/mods-list.json` 与 `windhawk/hoshinoos-windhawk-userdata.json` 为完整备份）：

- **启用**：`windows-11-taskbar-styler` 1.11.2、`taskbar-clock-customization` 1.8.1、`auto-custom-titlebar-colors` 1.2.0、`caption-buttons-customizer` 1.1、`remove-shortcut-arrows` 2.1.0、`windows-11-file-explorer-styler` 1.7.2、`windows-11-notification-center-styler` 1.8、`windows-11-start-menu-styler` 1.8
- **停用**：`disable-windows-shortcuts` 1.3.1、`taskbar-icon-size` 1.3.11、`taskbar-labels` 1.6.1、`taskbar-dock-animation` 1.9.3
- **仅 Windhawk 注入 explorer**（审计后）：Taskbar Styler、Taskbar Clock、Auto Custom Titlebar Colors、Caption Buttons、Remove Shortcut Arrows、File Explorer Styler；`StartMenuStyler` 在 Start/SearchHost，`NotificationCenterStyler` 在 ShellExperienceHost。

---

## 仓库结构

```text
Tatsukini-System-HoshinoOS-Theme/
├─ README.md                 ← 本文件
├─ LICENSE                   ← Apache License 2.0
├─ NOTICE                    ← 第三方组件声明
├─ .gitignore
├─ tools/
│  ├─ topbar-autohide.ps1          ★ 顶栏/小Dock/大栏/全屏逻辑（核心）
│  ├─ shell-start.ps1 / start-shell.ps1
│  ├─ ensure-shell.ps1             ★ Watchdog：补启 autohide / Zebar / soundd
│  ├─ apply-taskbar-style.ps1      写入 Windhawk 设置 & 时钟
│  ├─ taskbar-styler-settings.json DockLike + HoshinoOS 主题
│  ├─ taskbar-hide.ps1 / desktop-icons.ps1 / hoshino-wallpaper.ps1
│  ├─ shell-stop.ps1 / rollback-shell.ps1
│  ├─ make_sounds.py
│  ├─ topbar-workarea.ps1          [legacy] 旧工作区辅助，已不启动
│  └─ win-key-flow.ahk             [legacy] 旧 Win→Flow/切栏 AHK，已不启动
├─ zebar/hoshinoos/
│  ├─ bar.html / dock.html / warmup.html
│  ├─ winrail.html                  [legacy] 旧底衬，不再启动
│  ├─ zpack.json / zebar.js / assets/hoshino_halo.png (+hoshino_start.png)
├─ daemon/soundd.py
├─ sounds/                   events.json + ogg/ + wav/ + README
├─ config/                   glazewm.yaml 示例、zebar-starter、zpack schema
├─ windhawk/
│  ├─ hoshinoos-windhawk-userdata.json     Windhawk 用户数据备份（JSON，可 data import）
│  ├─ mods-list.json / windhawk-userprofile.json
│  ├─ HoshinoOS-Taskbar-Styler.settings.json
│  └─ taskbar-styler-settings.runtime.json / taskbar-clock-customization.runtime.json
└─ docs/
   ├─ SETUP.md                       安装/还原/路径调整
   ├─ ARCHITECTURE.md                实现细节、状态机、踩坑
   ├─ THIRD_PARTY_AND_CONFLICTS.md   自定义化软件冲突审计
   ├─ CHANGELOG.md                   v0.5 → v0.17 变更
   └─ screenshots/topbar_final.png   唯一公开截图（纯 UI 裁切）
```

> 旧 `README.md` / `架构文档.md` 开发日志没有进入本仓库（已被本 README 与 docs 取代）。

---

## 安装 / 还原

完整步骤（路径修改、Windhawk 导入、Zebar 部署、计划任务、冲突项禁用、回滚）见
**[docs/SETUP.md](docs/SETUP.md)**。最短流程：

1. 把仓库内容放到 `C:\Users\tatsukini\Desktop\HoshinoOS`（或修改所有 `$root`/路径常量与 `windhawk` 里 `hoshino_halo.png` 的绝对路径）。
2. 安装 Windhawk 2.x，安装上列模组；导入 `windhawk/hoshinoos-windhawk-userdata.json`（或手动套用 `HoshinoOS-Taskbar-Styler.settings.json` + 时钟设置）；以管理员运行 `tools\apply-taskbar-style.ps1`；启用其余 6 个主题模组。
3. 把 `zebar/hoshinoos/` 复制到 `%USERPROFILE%\.glzr\zebar\hoshinoos\`。
4. 禁用/卸载冲突项：**TranslucentTB**（关掉开机启动 / 卸载）、**ExplorerBgTool**（`regsvr32 /u ExplorerBgTool.dll` + 删 CLSID；或至少不启用）、是否保留 **ExplorerPatcher**（本机已卸载干净）。
5. 注册登录计划任务 `HoshinoOS Shell` → `tools\start-shell.ps1`（最高权限，登录时触发）；可选 `HoshinoOS Wallpaper` → `tools\hoshino-wallpaper.ps1 -Next`。
6. 手动运行一次 `tools\shell-start.ps1` 检查；**重启 Windows** 让任务栏以正常渲染状态开机（见下）。

**回滚**：`tools\shell-stop.ps1` 停 autohide/声音/Zebar/AHK、隐藏任务栏覆盖层、恢复桌面图标；`tools\rollback-shell.ps1` 做更完整的恢复；Windhawk 里把相关模组关掉即可回到原生外观。

---

## 兼容性与已知限制

1. **任务栏渲染只在“全新登录/重启后的首次渲染”可靠**。本机实测：一旦对原生任务栏执行过 `ShowWindow` 隐藏/显示，或重启 Explorer，任务栏就会变成空白（XAML 不绘制），热应用 Taskbar Styler / 重启 Explorer 都无法恢复，只能重新登录。→ 因此当前用 **layered alpha=0** 隐藏大栏，不碰 `ShowWindow`；若某次仍遇到空白，重启 Windows 即可。**不要频繁重启 Explorer 来“修”任务栏**。
2. **workarea 1080 与真最大化（v0.19 稳定态）**：`SetWorkArea(0,1080)` 现可成功并稳定保持（被重置时每 2s 重试一次）；真 `WS_MAXIMIZE` 窗口因此原生为 `-8,-8,1936x1096`，保留“还原”按钮、无边框细缝。若某次 AppBar 把 workarea 拉回 1032 且重试无效，最大化会暂时回落到 1048（留 40px）；可重启 Windows / 观察 `docs\autohide.log` 的 `workarea` 行。v0.17–v0.18 的 `SW_RESTORE` 全屏普通窗口方案已废弃（它导致点最大化后弹回 + 留缝）。
3. **Win 会同时打开开始菜单和大栏**（本机开始菜单由 `SearchHost` 承载；开始菜单关闭 → 大栏隐藏）。如果某次开始菜单能用但大栏不出现，看日志 `start=True ... big=True` 是否出现以区分检测问题与任务栏渲染问题。
4. **1920×1080 与用户路径写死**：换分辨率/用户名/安装位置需改 `topbar-autohide.ps1` 的坐标（1920/1080/1032/976/742/436/top 42）、`shell-start.ps1` 的 `$root`/Zebar/Python 路径、计划任务路径、Windhawk JSON 中的 `hoshino_halo.png` 绝对路径、`hoshino-wallpaper.ps1` 的壁纸路径；Zebar `zpack.json` 里的 436/104/42/48 尺寸与 offset 也需按屏幕改。
5. **文件/路径与依赖**：Zebar 路径 `C:\Program Files\glzr.io\Zebar\zebar.exe`；Windhawk `C:\Program Files\Windhawk\windhawk-cli.exe`；Python 路径见 `shell-start.ps1`。没有对应工具时对应步骤会被跳过（脚本做了 Test-Path），但外壳不完整。
6. **本机默认不启动 GlazeWM**（3.10.1 曾反复 0xC0000409 崩溃；`start-shell.ps1` 注释说明），窗口管理用原生 Windows；Zebar 仍可使用（其 systray helper 会创建**假 `Shell_TrayWnd`（标题同名）**，所有脚本用 `FindWindow("Shell_TrayWnd","")` 空标题定位真正 Explorer 任务栏）。
7. **桌面图标会显示**（v0.12 起）；无窗口在顶部时顶栏会覆盖顶部图标；移动窗口到顶部或最大化时顶栏自动隐藏。
8. **开机瞬间 TEMP 风险**：本机 `TEMP=O:\Temp`（O 盘/内存盘开机瞬间未就绪），会导致 `Add-Type` 失败、autohide 不启动。`shell-start.ps1` 与 `topbar-autohide.ps1` 已强制 `TEMP/TMP = C:\Users\tatsukini\AppData\Local\Temp`；换机器可改成自己的本地 Temp。
9. **第三方自定义化软件冲突**：`TranslucentTB` 与 Taskbar Styler 抢 XAML diagnostics → 必须禁自启；`ExplorerBgTool` 注入 explorer → 已反注册（背景定制停用）；`ExplorerPatcher` 已不在，只余旧任务已禁用。详见 [docs/THIRD_PARTY_AND_CONFLICTS.md](docs/THIRD_PARTY_AND_CONFLICTS.md)。
10. **Windhawk 2.0 beta 1** 与模组更新可能改变行为；任务栏/资源管理器/开始菜单相关模组跟随 Win11 更新，更新后若异常先回滚相应模组。
11. **未在仓库中包含**：日志、个人桌面/聊天截图、Quark 清理记录、ExplorerBgTool 本体/备份注册表、壁纸图片、个人壁纸任务配置等。

---

## 版本记录

详细见 [docs/CHANGELOG.md](docs/CHANGELOG.md)。简化时间线：

- **v0.1–v0.5**：HoshinoOS Zebar 顶栏 / 悬浮 Dock / 声音总线 / Flow Launcher / 顶栏自动隐藏与工作区基础。
- **v0.6**：首次尝试“常规 Dock + Win 唤出原生重绘 Windows 栏”（winrail 底轨方案）。
- **v0.7–v0.10**：反复探索双底栏共存/互斥、顶栏规则、Win 键→开始菜单、光环自绘、桌面图标、winrail 移除。
- **v0.11–v0.12**：顶栏窗口避让 + 大栏按 Win/开始菜单显现；Dock 回到底部、始终自动隐藏；DWM cloaked 过滤。
- **v0.13–v0.14**：修复开机 TEMP 导致 autohide 不启动；禁用 TranslucentTB；发现 Win 开始菜单=SearchHost，修复大栏检测；大栏显示改用 layered。
- **v0.15–v0.16**：始终 1080 方向（后修正为不缩窗口）、任务栏不再 ShowWindow、冲突审计（移除 ExplorerBgTool、禁用 EP 残留任务、TranslucentTB 自启）。
- **v0.17**：停止 SetWorkArea 重试（消除 workarea 1032↔1080 横跳）；最大化窗口自动 `SW_RESTORE` + 铺满 `0,0,1920,1080`（无底部空白）；**大栏/小 Dock 功能确认成功**。
- **v0.18**：开机自启动加固——`HoshinoOS Watchdog`（补缺巡检）、`HoshinoOS Shell` 失败重启策略、`shell-start` 就绪等待/Windhawk apply 重试/`startup.log`、watchdog 日志、日志轮转；实测 watchdog 空跑/恢复与 shell-start 全链路。
- **v0.19**：修复“点最大化后弹回普通窗口 + 左右下细缝”（去掉 `FillMaximizedWindows` 的 SW_RESTORE 转换，恢复真最大化 + workarea 1080 → `-8,-8,1936x1096`）；修复小 Dock 移出后不隐藏（底部保持区 y≥920 → y≥966）；watchdog/shell-start 的 autohide 进程匹配改为 `-File.*topbar-autohide\.ps1`，避免其他命令行提到脚本名时误判；实测还原→最大化稳定、Dock 离开 966 后隐藏。

---

## 许可证与致谢

- 本项目原创脚本、主题配置、文档与光环图标：**Apache License 2.0**（见 [LICENSE](LICENSE)）。
- 第三方组件（Windhawk 及模组作者、Zebar/GlazeWM、Flow Launcher、EarTrumpet、Auto Dark Mode、WinDynamicDesktop、TranslucentTB、ExplorerBgTool 等）归各自作者所有，遵循各自许可；详见 [NOTICE](NOTICE)。
- 感谢 Windhawk 社区模组作者、glzr.io（Zebar/GlazeWM）以及 DeepSeek Harness 在本主题开发过程中的协助。
- 本项目按“现状”提供，不附带任何担保；修改系统任务栏/外壳有风险，请先备份并确保能从 `shell-stop` / 原生设置恢复。
