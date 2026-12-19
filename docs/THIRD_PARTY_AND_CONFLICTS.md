# 已安装自定义化软件与冲突审计

> 审计时间：2026-12-20 01:38（Windows 11 25H2 / Build 26200.9711）。本文件记录开发这台机器上
> 与 HoshinoOS 主题相关的第三方自定义软件、冲突结论与已做的处理，方便复现/排障。

## 一、冲突 / 已处理项

| 软件 | 位置 / 注入方式 | 问题 | 处理 |
| --- | --- | --- | --- |
| **TranslucentTB**（UWP `28017CharlesMilette.TranslucentTB` 2026.4.0.0） | 启动时在 Explorer 注入 `ExplorerTAP.dll`；UWP StartupTask | 与 Windhawk **Taskbar Styler 争 XAML diagnostics**。开机 Windhawk 弹窗：“The following module is trying to use XAML diagnostics: ...ExplorerTAP.dll ... Do you want to block it?”；任务栏渲染不稳/空白。 | 结束进程；StartupTask 注册表 `HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData\28017CharlesMilette.TranslucentTB_v826wp6bftszj\TranslucentTB\State` 由 2 改为 **1（用户禁用）**；Explorer 模块中已无 `ExplorerTAP.dll`。已安装的包仍保留，可手动再启用（不建议与 Taskbar Styler 同用）。 |
| **ExplorerBgTool**（第三方 Python + DLL 注入） | `C:\Users\tatsukini\AppData\Local\Programs\ExplorerBgTool\ExplorerBgTool.dll`；通过 `HKLM\SOFTWARE\Classes\CLSID\{ED15A97D-FE3E-4CDE-98FF-BC46B02896B0}\InProcServer32` 注册为 Explorer 注入；Python 服务 `explorer_bg_tool.py`（审计时已不在运行，无自启任务） | 除 Windhawk 外**唯一注入 explorer.exe 的第三方 DLL**；是任务栏空白/Explorer 重启动异常的嫌疑（用 DLL hook 往资源管理器注入背景）。 | 备份注册表后 `regsvr32 /u /s ExplorerBgTool.dll` 反注册，并确认 CLSID 已删除；当前会话的 explorer 仍有已加载副本，下次重启不再加载。**Explorer 背景定制因此停用**（如要恢复：导入本机旧备份 `docs\backup_explorerbgtool_clsid.reg`（不在本仓库）+ 重新 `regsvr32` + 运行 `start.bat` 点 Apply）。 |
| **ExplorerPatcher** | 曾安装；检查 `C:\Windows\dxgi.dll`、`ExplorerPatcher*.dll`、`C:\Program Files\ExplorerPatcher`、注册表 `ExplorerPatcher` 均不存在 | 已卸载干净；但残留下计划任务 `CreateExplorerShellUnelevatedTask`（动作 `C:\Windows\explorer.exe /NoUACCheck`，2026-11-04 后未运行）。 | 计划任务 **已 Disabled**（可删除）。 |
| **BG Tool 的 Shell Extension / CLSID 残留** | `Shell Extensions\Approved`、其他 CLSID、`AppInit_DLLs` | 检查：无 BgTool 残留；`AppInit_DLLs` 为空。 | 无需处理。 |

> 说明：`ExplorerBgTool` 的反注册备份 `backup_explorerbgtool_clsid.reg` 留在本机 `docs\`，**没有放进公开仓库**（含本机路径 + 第三方工具信息）。

## 二、保留的自定义化软件（判断无直接冲突）

| 软件 | 版本 / 位置 | 说明 / 结论 |
| --- | --- | --- |
| **Windhawk** | v2.0 beta 1，`C:\Program Files\Windhawk\` | 主题核心；8 个模组启用（见 README）。审计后 explorer 里只剩 Windhawk 相关 DLL。 |
| ├ `windows-11-taskbar-styler` | 1.11.2 | 大栏重绘（DockLike + HoshinoOS 配色 + 光环开始图标）；我们的主模组。 |
| ├ `taskbar-clock-customization` | 1.8.1 | 时钟 `HH:mm` / `MM.dd`。 |
| ├ `auto-custom-titlebar-colors` | 1.2.0 | 标题栏颜色；注入 explorer（以及 AutoDarkModeSvc 等有标题栏的进程）。 |
| ├ `caption-buttons-customizer` | 1.1 | 标题栏按钮样式；注入 explorer。 |
| ├ `remove-shortcut-arrows` | 2.1.0 | 去快捷方式箭头；注入 explorer。 |
| ├ `windows-11-file-explorer-styler` | 1.7.2 | 资源管理器样式；注入 explorer。 |
| ├ `windows-11-start-menu-styler` | 1.8 | 开始菜单/搜索面板；注入 StartMenuExperienceHost / SearchHost。 |
| └ `windows-11-notification-center-styler` | 1.8 | 通知中心；注入 ShellExperienceHost。 |
| **Auto Dark Mode** | `AutoDarkModeSvc.exe` 运行中（Run 自启） | 切系统浅/深色主题；**不注入 explorer**。理论上可能触发任务栏重绘；如遇主题切换时任务栏异常可临时停它。 |
| **EarTrumpet** | 2.3.0（UWP，运行中） | 替代系统音量弹窗/托盘图标；不注入 explorer；与 Taskbar Styler 托盘样式无直接冲突。 |
| **Flow Launcher** | 2.1.4，运行中（Run 自启） | `Alt+Space` 启动器；独立进程；无冲突。 |
| **Zebar** | 3.3.1，运行中（由 `HoshinoOS Shell` 启动） | HoshinoOS 顶栏 / 小 Dock 的宿主；不注入 explorer。注意其 systray helper 会创建一个假 `Shell_TrayWnd` 窗口（标题为 `Shell_TrayWnd`）→ 脚本必须用空标题 `FindWindow("Shell_TrayWnd","")` 找真任务栏。 |
| **GlazeWM** | 3.10.1（已安装，当前**未运行**；`start-shell.ps1` 不启动它） | 之前版本反复 fail-fast 崩溃（0xC0000409），本机改用原生窗口管理；Zebar 仍独立可用。 |
| **WinDynamicDesktop** | 5.7.0（Run 自启，壁纸轮换） | 只改壁纸；不注入 explorer；无直接冲突。 |
| **QuickLook / Wallpaper Engine 等** | 未在运行/未安装（审计进程表无） | 无冲突。 |

> 其他启动项：OneDrive、QQ、网易云音乐、BaiduNetdisk、MIXLINE、kanameishi、OpenClaw Gateway、Edge、XboxService、RTC 音频服务等 —— 与任务栏定制无关。

## 三、其他系统检查

- **被注入 explorer 的模块（清理前）**：Windhawk 引擎 + 6 个模组 DLL、`ExplorerBgTool.dll`。清理后（下次重启生效）：仅 Windhawk 引擎 + 模组 DLL。
- **计划任务**：`HoshinoOS Shell`（我们的外壳启动）、`HoshinoOS Wallpaper`（壁纸轮换）、`WindhawkRunBrokerTask`、`CreateExplorerShellUnelevatedTask`（已禁用）、`PrivaZer_SkipUAC`、Quark/OneDrive/SoftLanding 等；除 EP 残留外无其他 shell 定制任务。
- **UWP 启动任务**：TranslucentTB State=1；其余无 shell 定制项（OfficeHub WebViewHostStartupId=1 无关）。
- **AppInit_DLLs / KnownDLL**：为空/无异常。
- **StartAllBack / Start11 / TaskbarX / RoundedTB / SmartTaskbar / Nilesoft / Rainmeter / WindowBlinds**：未在 uninstall 列表、启动项、运行进程或 explorer 模块中发现。

## 四、给后来者的建议

1. **TranslucentTB 与 Taskbar Styler 不要同时用**（XAML diagnostics 冲突）。
2. 任何 **DLL-inject Explorer** 的工具（ExplorerBgTool、ExplorerPatcher、StartAllBack 等）都优先排除；它们会在 Explorer 重启/任务栏渲染上与 Windhawk 互相影响。
3. 若任务栏/大栏异常：
   - 看 `docs\autohide.log`：`start=True ... big=True tb=True` 表示触发成功；若屏幕仍空白 → 任务栏渲染被当前会话损坏（重启 Windows；不要频繁重启 Explorer）。
   - `docs\_typeerr.log`：若 `Add-Type : 系统找不到指定的路径` → 开机 TEMP 未就绪，确认使用了带 TEMP 修复的脚本。
   - Windhawk 弹 XAML diagnostics 框 → 有别的模块在抢，优先禁用 TranslucentTB 等。
4. 重启后要验证的项：Win→大栏/小 Dock 互斥、顶栏 topBlocked 规则、workarea 无横跳、最大化窗口 1080 无空白。
