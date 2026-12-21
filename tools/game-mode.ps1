# HoshinoOS - game mode toggle (v0.21)
# Usage: game-mode.ps1 [-Action toggle|on|off]
# Writes/removes docs\game-mode.on. The running autohide helper reacts within ~80ms:
# hides top bar/dock, restores the native Windows taskbar, pauses all window/workarea/big-bar
# automation, and stops watchdog from restarting Zebar. Exit with Ctrl+Alt+G (or run this with -Action off).
param([ValidateSet('toggle','on','off')][string]$Action = 'toggle')
$root = 'C:\Users\tatsukini\Desktop\HoshinoOS'
$docs = Join-Path $root 'docs'
$flag = Join-Path $docs 'game-mode.on'
$log = Join-Path $docs 'game-mode.log'
$cur = Test-Path -LiteralPath $flag
$new = $cur
switch ($Action) {
    'on' { $new = $true }
    'off' { $new = $false }
    default { $new = -not $cur }
}
try {
    if ($new) { Set-Content -LiteralPath $flag -Value 'on' -Encoding ASCII }
    else { Remove-Item -LiteralPath $flag -Force -ErrorAction SilentlyContinue }
} catch {}
try { Add-Content -LiteralPath $log -Value ("[{0}] game-mode {1} by script" -f (Get-Date -Format 'HH:mm:ss'), $(if ($new) { 'ON' } else { 'OFF' })) -Encoding UTF8 } catch {}
if ($new) { 'GAME MODE ON (Ctrl+Alt+G to exit)' } else { 'GAME MODE OFF' }
