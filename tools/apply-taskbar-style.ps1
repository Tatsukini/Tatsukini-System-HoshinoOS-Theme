# HoshinoOS — apply HoshinoOS styling to the native Windows taskbar (the Win-key bar).
# Run elevated (called from shell-start.ps1, which the elevated HoshinoOS Shell task runs).
# Uses Windhawk Windows 11 Taskbar Styler "DockLike" theme + HoshinoOS colors.
$ErrorActionPreference = 'Continue'
$root = 'C:\Users\tatsukini\Desktop\HoshinoOS'
$cli = 'C:\Program Files\Windhawk\windhawk-cli.exe'
$json = Join-Path $root 'tools\taskbar-styler-settings.json'
$log = Join-Path $root 'docs\taskbar-style.log'

Add-Content -LiteralPath $log -Value ("[{0}] apply-taskbar-style start" -f (Get-Date -Format 'HH:mm:ss')) -Encoding UTF8

if ((Test-Path -LiteralPath $cli) -and (Test-Path -LiteralPath $json)) {
    $out = & $cli --json mod settings write windows-11-taskbar-styler $json 2>&1 | Out-String
    Add-Content -LiteralPath $log -Value ("[{0}] write: {1}" -f (Get-Date -Format 'HH:mm:ss'), $out.Trim()) -Encoding UTF8

    $out = & $cli --json mod enable windows-11-taskbar-styler 2>&1 | Out-String
    Add-Content -LiteralPath $log -Value ("[{0}] enable: {1}" -f (Get-Date -Format 'HH:mm:ss'), $out.Trim()) -Encoding UTF8

    $out = & $cli --json mod enable taskbar-clock-customization 2>&1 | Out-String
    Add-Content -LiteralPath $log -Value ("[{0}] clock-enable: {1}" -f (Get-Date -Format 'HH:mm:ss'), $out.Trim()) -Encoding UTF8

    # v0.23: keep Win key & Ctrl+Esc NATIVE (Start menu). Only unbind Win+G (Xbox Game Bar) so the
    # autohide helper's global Win+G hotkey can toggle the game HUD mask.
    $out = & $cli --json mod settings set disable-windows-shortcuts 'StandardShortcuts.DisableWinKey=0' 'StandardShortcuts.DisableCtrlEsc=0' 'StandardShortcuts.DisableWinG=1' 2>&1 | Out-String
    Add-Content -LiteralPath $log -Value ("[{0}] gamebar-key: {1}" -f (Get-Date -Format 'HH:mm:ss'), $out.Trim()) -Encoding UTF8
    $out = & $cli --json mod enable disable-windows-shortcuts 2>&1 | Out-String
    Add-Content -LiteralPath $log -Value ("[{0}] win+g-unbind: {1}" -f (Get-Date -Format 'HH:mm:ss'), $out.Trim()) -Encoding UTF8

    $clockArgs = @('--json','mod','settings','set','taskbar-clock-customization',
        'ShowSeconds=0', "TimeFormat=HH':'mm", "DateFormat=MM'.'dd", 'TopLine=%time%', 'BottomLine=%date%')
    $out = & $cli @clockArgs 2>&1 | Out-String
    Add-Content -LiteralPath $log -Value ("[{0}] clock: {1}" -f (Get-Date -Format 'HH:mm:ss'), $out.Trim()) -Encoding UTF8
} else {
    Add-Content -LiteralPath $log -Value ("[{0}] missing cli or json" -f (Get-Date -Format 'HH:mm:ss')) -Encoding UTF8
}
