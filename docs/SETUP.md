# 安装 / 还原 / 路径调整

> **v0.21 重要变更见文末 §12**：Windhawk 只启用 3 个模组（其余 5 个禁用）；计划任务改为 wscript 静默；
> 游戏模式（顶栏最左按钮 / Ctrl+Alt+G / 桌面快捷方式）；不再做窗口/工作区强改；Watchdog 需独立 2 分钟 TimeTrigger。

> 这是**本机（Tatsukini）已调好的 HoshinoOS 主题的备份与复现步骤**。脚本按 1920×1080 与
> `C:\Users\tatsukini\Desktop\HoshinoOS` 写死；换机器/分辨率/用户名请按“路径与分辨率”修改。
> 需要管理员权限（Windhawk、计划任务、注册表、任务栏操作）。

## 0. 先决条件

| 工具 | 本机版本/路径 | 必需性 |
| --- | --- | --- |
| Windows 11 25H2（Build 26200.9711） | 1920×1080 显示 | 必需 |
| Windhawk v2.0 beta 1 | `C:\Program Files\Windhawk\windhawk-cli.exe` | 大栏/开始菜单/资源管理器主题必需 |
| Zebar 3.3.1 | `C:\Program Files\glzr.io\Zebar\zebar.exe` | 顶栏 + 小 Dock 必需 |
| Python 3.12 | `C:\Users\tatsukini\AppData\Local\Programs\Python\Python312\python.exe` | 声音服务（可选） |
| Flow Launcher 2.1.4（可选） | `Alt+Space` | 替代 Win 启动器；非必需 |
| 可选工具 | EarTrumpet、Auto Dark Mode、WinDynamicDesktop | 不影响主题；见冲突审计 |

**不要**与以下工具同时用：TranslucentTB（XAML diagnostics 冲突）、ExplorerBgTool / ExplorerPatcher / StartAllBack 等注入 Explorer 的工具（见 [THIRD_PARTY_AND_CONFLICTS.md](THIRD_PARTY_AND_CONFLICTS.md)）。

## 1. 放置项目

默认路径（脚本写死）：

```text
C:\Users\tatsukini\Desktop\HoshinoOS
```

可直接把本仓库内容复制/解压到该目录（或保留仓库名并在下文所有位置替换路径）。

要改到别的路径/用户名，至少改：

- `tools\shell-start.ps1`、`apply-taskbar-style.ps1`、`topbar-autohide.ps1`、`shell-stop.ps1`、`rollback-shell.ps1`、`hoshino-wallpaper.ps1`、`desktop-icons.ps1`、`taskbar-hide.ps1`、`start-shell.ps1` 里的 `$root` / `C:\Users\tatsukini\Desktop\HoshinoOS`。
- `tools\shell-start.ps1` 里 `$zebar` 与 `$python` 路径。
- `tools\taskbar-styler-settings.json` 中 `hoshino_halo.png` 的绝对路径（若换目录）。
- 计划任务 `HoshinoOS Shell` / `HoshinoOS Wallpaper` 的脚本路径。
- 壁纸/图片路径（`hoshino-wallpaper.ps1` 内部；未随仓库提供的个人壁纸）。

分辨率/坐标常量：

- `topbar-autohide.ps1`：`CursorAtTop/Bottom` 的 `GetSystemMetrics` 自适应屏幕；但 `inBottomArea` 的 `920`、Dock 回退矩形、`FillMaximizedWindows` 的全屏尺寸、`ExtendWindowsToBottom` 的 `1000..1079` 等基于 1080 高；`zebar\hoshinoos\zpack.json` 的 `bar` 42px/100%、`dock` 436×104、`offsetY -48px` 基于 1920×1080。请按实际屏幕调整。
- `DockRect()` 回退值是 `742,928,1178,1032`（旧位置）；实际 dock 现在 `742,976,436×104`，正常会用 GetWindowRect 读实际值。

## 2. 部署 Zebar 组件

```powershell
$src = 'C:\Users\tatsukini\Desktop\HoshinoOS\zebar\hoshinoos'
$dst = Join-Path $env:USERPROFILE '.glzr\zebar\hoshinoos'
New-Item -ItemType Directory -Force -Path $dst | Out-Null
Copy-Item (Join-Path $src '*') $dst -Recurse -Force
```

`zpack.json` 需要包含 `assets/*.png`（已包含）；`hoshino_halo.png` 需在 `assets/` 下。

## 3. Windhawk 模组与设置

### 3.1 安装模组（Windhawk → 商店 / CLI）

启用列表（版本见 `windhawk/mods-list.json`）：

```text
windows-11-taskbar-styler        1.11.2   ← 大栏 DockLike + HoshinoOS 配色 + 光环 Start
taskbar-clock-customization      1.8.1    ← HH:mm / MM.dd
auto-custom-titlebar-colors      1.2.0
caption-buttons-customizer       1.1
remove-shortcut-arrows           2.1.0
windows-11-file-explorer-styler  1.7.2
windows-11-notification-center-styler 1.8
windows-11-start-menu-styler     1.8
```

保持停用：`disable-windows-shortcuts`、`taskbar-icon-size`、`taskbar-labels`、`taskbar-dock-animation`。

### 3.2 导入备份 / 应用设置

方式 A（推荐，最少手工）：

```powershell
# 先看导出归档清单（可选）
& 'C:\Program Files\Windhawk\windhawk-cli.exe' data inspect 'C:\Users\tatsukini\Desktop\HoshinoOS\windhawk\hoshinoos-windhawk-userdata.json' --json

# 导入（会写入 Windhawk 应用设置与各模组设置；会覆盖现有这些 mod 的配置）
& 'C:\Program Files\Windhawk\windhawk-cli.exe' data import 'C:\Users\tatsukini\Desktop\HoshinoOS\windhawk\hoshinoos-windhawk-userdata.json' --yes
```

> ⚠️ `hoshinoos-windhawk-userdata.json` 是 `windhawk-cli data export` 生成的 **JSON 文本**（不是 zip）。
> 导入可能受 Windhawk 版本影响；若失败，用方式 B。

方式 B（手动）：

```powershell
$cli = 'C:\Program Files\Windhawk\windhawk-cli.exe'
# 1) 写入 Taskbar Styler 设置并启用
& $cli --json mod settings write windows-11-taskbar-styler 'C:\Users\tatsukini\Desktop\HoshinoOS\tools\taskbar-styler-settings.json'
& $cli --json mod enable windows-11-taskbar-styler
# 2) 时钟
& $cli --json mod enable taskbar-clock-customization
& $cli --json mod settings set taskbar-clock-customization ShowSeconds=0 "TimeFormat=HH':'mm" "DateFormat=MM'.'dd" TopLine=%time% BottomLine=%date%
# 3) 恢复 Win 键
& $cli --json mod disable disable-windows-shortcuts
# 4) 其余主题模组
foreach($m in 'auto-custom-titlebar-colors','caption-buttons-customizer','remove-shortcut-arrows','windows-11-file-explorer-styler','windows-11-notification-center-styler','windows-11-start-menu-styler'){ & $cli --json mod enable $m }
```

或直接以管理员运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File 'C:\Users\tatsukini\Desktop\HoshinoOS\tools\apply-taskbar-style.ps1'
```

它会写入 `taskbar-styler-settings.json`、启用 Taskbar Styler + 时钟、停用 `disable-windows-shortcuts`、设置时钟格式；其余 6 个模组需自行启用（或由备份导入/手动打开）。
`windhawk/HoshinoOS-Taskbar-Styler.settings.json` 是设置文件副本；`windhawk/*.runtime.json` 是运行态快照，可供对照。

## 4. 处理冲突工具

- **TranslucentTB**：设置 → 启动应用 → 关闭；或结束进程 + 将 StartupTask State 设为 1（见冲突审计文档）。**不要**与 Taskbar Styler 同开。
- **ExplorerBgTool**：如已安装，建议反注册 DLL（`regsvr32 /u /s "…\ExplorerBgTool.dll"`，并删除对应 CLSID 键）或至少不在开机启动；它与 Windhawk 的 Explorer 注入可能冲突。
- **ExplorerPatcher**：确认 `C:\Windows\dxgi.dll`、`ExplorerPatcher*.dll` 不存在；若存在旧计划任务 `CreateExplorerShellUnelevatedTask`，禁用/删除。

## 5. 声音服务（可选）

```powershell
$py = 'C:\Users\tatsukini\AppData\Local\Programs\Python\Python312\python.exe'
Start-Process $py -ArgumentList @('C:\Users\tatsukini\Desktop\HoshinoOS\daemon\soundd.py','--startup') -WorkingDirectory 'C:\Users\tatsukini\Desktop\HoshinoOS\daemon' -WindowStyle Hidden
```

`shell-start.ps1` 会自动尝试启动（若 57822 未监听）。`sounds/events.json` 定义事件→音效。

## 6. 计划任务

以**最高权限**注册（登录触发）；`HoshinoOS Shell` 必需：

```powershell
$root = 'C:\Users\tatsukini\Desktop\HoshinoOS'
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$root\tools\start-shell.ps1`""
$trigger = New-ScheduledTaskTrigger -AtLogOn
$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Highest
Register-ScheduledTask -TaskName 'HoshinoOS Shell' -Action $action -Trigger $trigger -Principal $principal -Force

# 可选：壁纸轮换任务（hoshino-wallpaper.ps1 -Next）
$wa = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$root\tools\hoshino-wallpaper.ps1`" -Next"
Register-ScheduledTask -TaskName 'HoshinoOS Wallpaper' -Action $wa -Principal $principal -Force
```

也可手动运行 `tools\shell-start.ps1` 立即应用（会重启 Zebar/dock/bar、autohide，可能影响当前会话）。

## 7. 首次验证（重要）

1. **重启 Windows 一次**（让任务栏以正常渲染状态启动；本机的原生任务栏只有在全新登录后的首次渲染可靠）。
2. 登录后等 10~30s 让 `HoshinoOS Shell` 跑完（`docs\autohide.log` 出现 `autohide v0.11 start`）。
3. 预期：
   - 顶栏：无最大化且顶部无窗口时显示；有窗口占据顶部/最大化时隐藏；鼠标到最顶可唤出。
   - 小 Dock：默认隐藏；鼠标到最底出现，移开 450ms 隐藏。
   - 按 **Win** → 开始菜单 + 大栏（小 Dock 隐藏、触底不出）；再按 Win 或点外面 → 大栏消失、小 Dock 自动隐藏。
   - 最大化窗口铺满 0..1080、无底部空白；workarea 不再横跳（日志无新的 `workarea top=` 行）。
4. 若大栏不出现：看 `docs\autohide.log`：
   - `start=True ... big=True tb=True` → 触发成功但任务栏没有绘制（会话渲染损坏 → 重启 Windows；不要重启 Explorer 硬修）。
   - `start=False` → 开始菜单识别问题（查看当前 Win 版本开始菜单承载进程是否还是 SearchHost；`StartMenuVisible`/`StartHostForeground` 需要相应调整）。
   - 若看到 `_typeerr.log` 的 `Add-Type : 系统找不到指定的路径` → 开机 TEMP 未就绪，确认脚本里的 TEMP 修复生效/改成自己的本地 Temp。

## 8. 回滚 / 卸载

```powershell
# 停掉外壳（autohide / Zebar / 声音 / AHK），隐藏底栏、恢复图标等
powershell -NoProfile -ExecutionPolicy Bypass -File 'C:\Users\tatsukini\Desktop\HoshinoOS\tools\shell-stop.ps1'
# 或更完整的回滚
powershell -NoProfile -ExecutionPolicy Bypass -File 'C:\Users\tatsukini\Desktop\HoshinoOS\tools\rollback-shell.ps1'
```

- 取消计划任务：`Unregister-ScheduledTask -TaskName 'HoshinoOS Shell' -Confirm:$false`（与 `HoshinoOS Wallpaper`）。
- Windhawk：把启用的模组全部关掉/卸载（`disable-windows-shortcuts` 等可恢复默认）；删除 `windhawk-cli data import` 的备份文件即可恢复导入前状态（如有）。
- Zebar：删除 `%USERPROFILE%\.glzr\zebar\hoshinoos`；关闭 Zebar 自启（本机由计划任务启动，不会单独自启）。
- 任务栏还原：`tools\taskbar-hide.ps1 -Action show`；若任务栏被 layered 隐藏，重启/运行 `shell-stop.ps1` 会处理。
- 已卸载的冲突工具（TranslucentTB / ExplorerBgTool）：本仓库不包含它们的安装包/备份；需要时请从原安装来源重新安装（并记得再次排除冲突）。

## 9. 常见问题

| 现象 | 处理 |
| --- | --- |
| 任务栏/大栏全空白，但 `big=True, tb=True` | 本会话任务栏 XAML 渲染损坏（通常是多次重启 Explorer 或曾 ShowWindow 隐藏导致）。重启 Windows；不要用重启 Explorer 试图修复。 |
| autohide 没起来、日志停在旧时间 | `docs\_typeerr.log`；多为开机 TEMP（`O:\Temp`）未就绪。已内置 TEMP 修复；排查是否用了旧脚本。 |
| 大栏检测始终 False | 确认 Win11 的 Start 面板承载进程（本机 SearchHost）；看 `StartMenuVisible`/`StartHostForeground` 的进程名；必要时把新进程名加进去。 |
| workarea 在 1032↔1080 跳 | 旧版 autohide 的 SetWorkArea 重试；v0.17 已删除。确认运行的是最新 `topbar-autohide.ps1`。 |
| 最大化窗口底部有空白 | 确认 v0.17 的 `FillMaximizedWindows(1080)` 每轮在跑（日志 `fill-screen normal windows: N`）；若是旧窗口（不是 zoomed），用 `ExtendWindowsToBottom` 覆盖普通窗口。 |
| 顶栏压住标题栏/拖不动 | 顶栏规则基于 `TopRegionBlocked(42)`：窗口进入顶部 42px 时自动隐藏；若某类窗口未被识别为普通窗口（toolwindow/特殊类），需加到/移除排除列表。 |
| Win 键没反应 | 看 Windhawk 是否启用了 `disable-windows-shortcuts`（必须 disabled）；本主题不启动 AHK。 |

## 10. v0.18 开机自启动 / Watchdog（新增）

除了 `HoshinoOS Shell`，还需要一个巡检任务 `HoshinoOS Watchdog`；它只补缺、不重启 Explorer/正在运行的组件：

```powershell
$root = 'C:\Users\tatsukini\Desktop\HoshinoOS'
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$root\tools\ensure-shell.ps1`""
$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
$settings.RestartCount = 2; $settings.RestartInterval = 'PT1M'
$trigger = New-ScheduledTaskTrigger -AtLogOn
$trigger.Delay = 'PT30S'
$trigger.Repetition = (New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 2)).Repetition
Register-ScheduledTask -TaskName 'HoshinoOS Watchdog' -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force
```

`HoshinoOS Shell` 失败重启（管理员运行）：

```powershell
$t = Get-ScheduledTask -TaskName 'HoshinoOS Shell'; $t.Settings.RestartCount = 3; $t.Settings.RestartInterval = 'PT1M'; Set-ScheduledTask -TaskName 'HoshinoOS Shell' -Settings $t.Settings
```

验证：

- `Start-ScheduledTask -TaskName 'HoshinoOS Watchdog'`；几秒后看 `docs\watchdog.log`：正常应为 `actions=none`、`autohide=True ... pidAlive=True`，只有一个 autohide。
- 恢复测试（可选）：`New-Item docs\autohide.stop` → 等 ~2s → 删除 → 运行 watchdog → `watchdog.log` 应出现 `autohide missing -> starting`、`autohide after start ... alive=True`；`autohide.pid` 更新、任务栏仍 layered（`GetWindowLong(-20)` 含 0x800A8 的 layered/transparent 位）。
- 重启后看 `docs\startup.log`：`explorer/taskbar ready`、`windhawk ready`、`apply verified=True attempts=1`、`autohide requested ... alive=True`、`shell-start done`；`docs\watchdog.log` 登录 30s 后首次 `actions=none`。
- 日志：`autohide.log` >4MB、`startup.log` >512KB、`watchdog.log` >1MB 自动转 `.old`（轮转发生时会保留最近日志；排查重启时先看 `.old` 的前一段）。
- 注意：Watchdog 不能修复“任务栏渲染会话级损坏”；若大栏/任务栏空白但 `start=True big=True`，请重启 Windows，不要重启 Explorer。

## 11. v0.19 说明（重要：覆盖前面关于 FillMaximizedWindows 的旧描述）

- 不再把最大化窗口转普通全屏窗口；`FillMaximizedWindows` 已不被调用。真 `WS_MAXIMIZE` 窗口靠 workarea 1080 原生铺满 `-8,-8,1936x1096`、保留“还原”按钮与隐藏边框。若你看到“点最大化→弹回普通窗口+细缝”，确认运行的是 v0.19 的 `topbar-autohide.ps1`（无 `fill-screen` 日志，有 `workarea` 1080）。
- workarea：`SetWorkArea(0,1080)` 在 v0.19 下成功并稳定；autohide 只在 WorkArea ≠ 1080 时每 2s 节流重试，并写 `workarea top=0 bottom=1080 ok=... now=...` 日志。若被 AppBar 强制拉回 1032 且重试无效，窗口可能回落到 1048；先看日志，必要时重启 Windows。
- 小 Dock：底部区阈值 **y≥966**（之前 920 会把 Dock 上方 56px 也当底部区，导致移出 Dock 仍不消失）；现在光标离开到 <966 后 450ms 隐藏。
- watchdog/shell-start 的 autohide 进程匹配改为 `-match '-File.*topbar-autohide\.ps1'`；避免其它命令行提到脚本名时误判。
- 已知问题（v0.17–v0.18）：`FillMaximizedWindows` 会导致最大化弹回+细缝；v0.19 已移除。旧体验在日志里表现为 `fill-screen normal windows: N`；v0.19 应不再出现。


## 12. v0.21 安装/使用变更（优先按本节执行；与前面旧描述冲突时以本节为准）

### 12.1 Windhawk：只启用 3 个模组
启用（其余全部禁用）：
```text
windows-11-taskbar-styler        1.11.2   ← 大栏 DockLike + HoshinoOS 配色 + 光环开始按钮
taskbar-clock-customization      1.8.1    ← HH:mm / MM.dd
remove-shortcut-arrows           2.1.0
```
**禁用**（v0.21 起，避免 Web 应用/Explorer 兼容问题；保留在列表中可手动再开）：
`auto-custom-titlebar-colors`、`caption-buttons-customizer`、`windows-11-file-explorer-styler`、`windows-11-notification-center-styler`、`windows-11-start-menu-styler`。
- 原因：`auto-custom-titlebar-colors` include=`*` 注入所有进程；`caption-buttons-customizer` 注入 dwm/explorer；Explorer Styler 有 XAML diagnostics/崩溃风险。
- 命令（管理员）：`windhawk-cli --json mod disable <id>` / `mod enable <id>`；`apply-taskbar-style.ps1` 只启用 Taskbar Styler + Clock、禁用 disable-windows-shortcuts，不会重新打开其他模组。
- `windhawk/` 备份已在 v0.21 重新导出（3 enabled / 5 disabled）。

### 12.2 计划任务：静默 wscript + 新触发器（管理员）
三个任务用 `wscript.exe //B //Nologo "C:\Users\tatsukini\Desktop\HoshinoOS\tools\run-hidden.vbs" "<脚本>" [参数]`，且 `Hidden=True`；`run-hidden.vbs` 以隐藏方式启动 PowerShell（不闪控制台）。

```powershell
$root = 'C:\Users\tatsukini\Desktop\HoshinoOS'
$runner = Join-Path $root 'tools\run-hidden.vbs'
$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Highest

# Shell
$a = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument ('//B //Nologo "' + $runner + '" "' + (Join-Path $root 'tools\start-shell.ps1') + '"')
$tr = New-ScheduledTaskTrigger -AtLogOn; $tr.Delay = 'PT10S'
$s = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero) -Hidden
$s.RestartCount = 3; $s.RestartInterval = 'PT1M'
Register-ScheduledTask -TaskName 'HoshinoOS Shell' -Action $a -Trigger $tr -Principal $principal -Settings $s -Force

# Watchdog：AtLogOn +30s 和独立 Once TimeTrigger（每 2 分钟，持续 3650 天）
$a = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument ('//B //Nologo "' + $runner + '" "' + (Join-Path $root 'tools\ensure-shell.ps1') + '"')
$tr1 = New-ScheduledTaskTrigger -AtLogOn; $tr1.Delay = 'PT30S'
$tr2 = New-ScheduledTaskTrigger -Once -At ((Get-Date).AddMinutes(1)) -RepetitionInterval (New-TimeSpan -Minutes 2) -RepetitionDuration (New-TimeSpan -Days 3650)
$s = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 5) -Hidden
$s.RestartCount = 2; $s.RestartInterval = 'PT1M'
Register-ScheduledTask -TaskName 'HoshinoOS Watchdog' -Action $a -Trigger @($tr1,$tr2) -Principal $principal -Settings $s -Force

# Wallpaper：登录 +20s、每 15 分钟（Limited；可省）
$wa = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument ('//B //Nologo "' + $runner + '" "' + (Join-Path $root 'tools\hoshino-wallpaper.ps1') + '" -Next')
$tr = New-ScheduledTaskTrigger -AtLogOn; $tr.Delay = 'PT20S'
$tr2 = New-ScheduledTaskTrigger -Once -At ((Get-Date).AddMinutes(1)) -RepetitionInterval (New-TimeSpan -Minutes 15) -RepetitionDuration (New-TimeSpan -Days 3650)
Register-ScheduledTask -TaskName 'HoshinoOS Wallpaper' -Action $wa -Trigger @($tr,$tr2) -Force
```
> 改完任务后 `Get-ScheduledTaskInfo -TaskName 'HoshinoOS Watchdog'` 的 `NextRunTime` 应非空（每 2 分钟）；若为空，说明 repetition 停了，请确认用了独立 Once TimeTrigger，而不是只靠 AtLogOn trigger 的 repetition。

### 12.3 部署顶栏新按钮
把仓库 `zebar\hoshinoos\*`（含更新后的 `bar.html`）复制到 `%USERPROFILE%\.glzr\zebar\hoshinoos\`；重启 Zebar/Shell 后顶栏最左出现 **游戏模式** 按钮。`soundd.py` 也需为最新（含 `/game/status|toggle|on`）。

### 12.4 游戏模式
- 进入：顶栏最左“游戏模式”按钮 / `Ctrl+Alt+G` / `Ctrl+Alt+Shift+G` / 桌面 `HoshinoOS 游戏模式开关.lnk`。
- 效果：隐藏顶栏 & 小 Dock；原生任务栏可见（不重绘、可点击）；停止大栏/窗口/工作区自动化；不切虚拟桌面；壁纸轮换跳过；UI 音效静默；Watchdog 不补启 Zebar，仅保 autohide/hotkey/原生任务栏。
- 退出：`Ctrl+Alt+G` / 桌面快捷方式 / `tools\game-mode.ps1 -Action off`。
- 会话性：重启或重跑 `HoshinoOS Shell` 任务会清除 `docs\game-mode.on`（回到正常主题）。
- 手动排查：`docs\game-mode.on` 存在=ON；`docs\autohide.log` 有 `GAME MODE ON/OFF`；`docs\game-mode.log` 记录脚本切换。

### 12.5 窗口/工作区行为（v0.21）
- workarea 固定 Windows 原生 `0,0,1920,1032`；不再改 1080、不再 `ExtendWindowsToBottom`/`Fill/Fit`、不 SetWindowPos 普通窗口。
- 最大化：`-8,-8,1936x1048`；大栏显示并占 1032..1080（不缩窗口、无空白）。
- 普通窗口可自由拖到屏幕底部；不会再被拉回或向上长高。
- 日志应只有 `autohide v0.21`、归一化 `workarea normalize`、`GAME MODE`、状态变化与 heartbeat；**不再有 `extended normal windows` / `fill-screen` / `workarea top=`**。若仍看到 → 不是 v0.21 脚本。

### 12.6 静默自检
- `Get-ScheduledTask HoshinoOS Watchdog | fl *`：`Hidden=True`、触发器含 `MSFT_TaskLogonTrigger` + `MSFT_TaskTimeTrigger`。
- `docs\watchdog.log`：每 2 分钟出现 `check: gameMode=False autohide=True ... actions=none`（游戏模式为 True）。
- 游戏时不应再有 PowerShell 控制台闪现；如仍有，检查是否旧任务/旧进程或 `run-hidden.vbs` 未被使用。

### 12.7 重启后必须复核
1. 按 Win → 开始菜单 + 大栏出现（alpha 255 方案）；关闭后大栏消失。
2. 最大化任意窗口 → 大栏在底部（填 48px）、窗口铺满到 1032、无空白；还原后大栏隐藏。
3. 顶栏按钮 / `Ctrl+Alt+G`：游戏模式原生任务栏可见；退出后恢复主题。
4. NEON SCOPE / MIXLINE 重试；若仍异常，记录其日志/错误并检查 Windhawk 是否真的只剩 3 个 enabled 模组。
5. 若任务栏空白：重启 Windows（不要反复重启 Explorer）；若仍空白 → 回滚到原生任务栏（禁用 Taskbar Styler）并反馈。

## 13. v0.22 补充（优先于 §12 的 workarea/大栏描述）

- 正常模式 **workarea = 0,0,1920,1080**（启动设置；被重置每 2s 重试；游戏模式 1032；退出回 1080）。
- 真最大化窗口原生为 `-8,-8,1936x1096`（铺满 0..1080、无底部空白、无细缝）；不再有窗口强改（无 Extend/Fill/Fit/SetWindowPos 普通窗口）。
- **大栏只在开始菜单打开时显示**；只有 `workarea != 1080` 且最大化的极端情况下，自动回退显示大栏填 `1032..1080`。
- 游戏模式：进入时 workarea 1032 + 原生任务栏 + 零自动化；退出后恢复 1080。
- 日志：`workarea startup -> 1080 ok=...`、`workarea -> 1080 ok=... now=...` 属正常；`extended/fill-screen` 不应出现。
- 实测（03:47）：DSH 全屏/最大化 `1936x1096`、底部无空白；开始菜单 big 切换；游戏模式 1032↔1080 均正常。
- 仍待重启：任务栏 XAML 恢复与大栏视觉、NEON SCOPE / MIXLINE。

## 14. v0.23 游戏 HUD / Win+G / 游戏模式（补充 §13）

- **游戏模式不改 workarea**：进出都 1080；仅隐藏顶栏/小 Dock、显示原生任务栏、停自动化、显示 HUD。
- **HUD**：Zebar `hud` widget（右上 300×104）显示刷新率/计算帧率/实际输出帧率；`Win+G` 切换 `docs\hud.off` 遮罩（默认开、仅游戏模式显示）；`Ctrl+Alt+G` 切换游戏模式（两者由 autohide WH_KEYBOARD_LL 钩子处理；Win 单独按原生开开始菜单）。
- **FPS 采集（需一次 UAC）**：
  1. 重启后双击桌面 **`HoshinoOS FPS 采集（管理员）.lnk`**，同意 UAC（只弹一次；隐藏运行）。
  2. 该快捷方式 → `tools\start-hud-elevated.vbs` → 隐藏 `start-hud-elevated.ps1` → `python daemon\hud_collector.py --direct`；仅在游戏模式内启 PresentMon（`tools\presentmon\PresentMon.exe`，MIT），写 `docs\hud_metrics.json`；退出游戏模式会停 PresentMon。
  3. 不启动：HUD 仍显示刷新率（75Hz），FPS 显示 `--` 并提示“FPS 采集未启动（管理员快捷方式）”。
  - 为什么需要 UAC：Windows 对计划任务/SYSTEM/CreateProcessAsUser token 都拒绝 PresentMon ETW（access denied）；实测只有 RunAs 提权交互进程可采集。失败的 `HoshinoOS HUD Collector` SYSTEM 任务已移除；当前任务只有 `HoshinoOS Shell`、`HoshinoOS Watchdog`、`HoshinoOS Wallpaper`。
  - 诊断日志：`docs\hud_collector.log`、`docs\hud_presentmon.err`、`docs\hud_elev_launch.log`、`daemon\soundd.log`；`GET http://127.0.0.1:57822/hud` 看 JSON。
- **Win+G 解绑**：Windhawk `disable-windows-shortcuts` 启用，`DisableWinKey=0`、`DisableCtrlEsc=0`、`DisableWinG=1`；`apply-taskbar-style.ps1` 每次启动写入。Windhawk enabled（4）：windows-11-taskbar-styler、taskbar-clock-customization、remove-shortcut-arrows、disable-windows-shortcuts。其余 5 个仍禁用。
- 实测：快捷方式启动 collector → `/hud` 真实数据；Win+G 遮罩；Ctrl+Alt+G 进出游戏模式；退出停 PresentMon/HUD 隐藏/workarea 1080。

## 15. v0.24 workarea 横跳修复（覆盖前面所有 workarea 1080 描述）

- 重启后 AppBar 立即把 `SetWorkArea(0,1080)` 拉回 1032；v0.23 每 2s 重试造成 1080↔1032 横跳。**v0.24 不再调用 SetWorkArea**：workarea 稳定原生 `0,0,1920,1032`（启动、最大化/还原、开始菜单、游戏模式均不变）。
- 大栏：`$wantBig = ($startOpen -or $max) -and (-not $game)`；最大化 `1936×1048` 时大栏显示并占 `1032..1080` 填底；还原/关闭开始菜单隐藏。仍无窗口强改（无 Extend/Fill/Fit/SetWindowPos 普通窗口）。
- 日志：v0.24 不应再出现 `workarea startup -> 1080` / `workarea -> 1080` / `extended normal windows` / `fill-screen`。`autohide v0.24 start` 正常。
- 不需要针对 workarea 做任何手动设置；如仍见 1080↔1032 → 运行的是旧脚本。
- 已知取舍：无法让 taskbar AppBar 的长久 workarea 保持 1080；当前方案最大化大栏填底、无空白、无横跳。

## 16. v0.25 workarea 1080（auto-hide；覆盖 v0.24 的 1032 描述）

- **v0.25 用 Windows 原生任务栏自动隐藏**得到稳定 1080：`HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\StuckRects3` 的 `Settings[8]=3`（02=始终显示、03=自动隐藏）；重启后生效。此时 taskbar 滑到 y=1078（隐藏），workarea 原生 `0,0,1920,1080`；max 窗口 `1936×1096` 满 1080。
- **不要**再让启动链调用 `taskbar-hide.ps1 -Action show`（ABM_SETSTATE(2)）或 autohide 的 EnsureTaskbarVisible/ABM_SETSTATE(2)；否则 auto-hide 失效，workarea 回 1032。
- 大栏：只在开始菜单显示；`ShowWinbar(true)` 用 `SetWindowPos(TOPMOST,0,1032,1920,48, SWP_NOSENDCHANGING)` 顶起 auto-hide 任务栏，Esc 后自动隐藏；`ShowWinbar(false)` alpha0。截图 `_v025_final_start.png`。
- Win11 上 `ABM_SETSTATE`/`ABM_REMOVE`/`WM_SETTINGCHANGE` 对该设置无效；改注册表需重启（或重启 Explorer，但会令任务栏 XAML 空白，需再重启）。重启后 `autohide v0.25`、workarea 1080；实测 Start/Esc、最大化/还原、游戏模式均 1080；Win+G/Ctrl+Alt+G 正常。
- 清理记录：删 VRChat 下载缓存（Cache-WindowsPlayer/TextureDiskCache，约 25GB）、NVIDIA DXCache/GLCache、O:\Temp 的 WinGet/.net/PCL/GameRuntimeDoctor/wezterm、旧主题 zip（保留 v0.23）、`docs/hud_presentmon.csv`（584MB）；FL Studio Mobile/llm.vhdx/550W_TEMP.vhd 未动。C: 清理后 26.74GB free；重启后 8.46GB free 系用户 Horizon Minecraft 部署。
