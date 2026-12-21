# HoshinoOS FPS collector launcher (v0.23) - runs once elevated (UAC) and then hidden.
# PresentMon needs a genuine UAC-elevated interactive process (Windows denies ETW to scheduled-task
# / CreateProcessAsUser tokens). Double-click "HoshinoOS FPS 采集（管理员）" -> approve UAC.
$ErrorActionPreference = 'Continue'
$root = 'C:\Users\tatsukini\Desktop\HoshinoOS'
$log = Join-Path $root 'docs\hud_elev_launch.log'
$py = 'C:\Users\tatsukini\AppData\Local\Programs\Python\Python312\python.exe'
$script = Join-Path $root 'daemon\hud_collector.py'
try {
    Start-Process -FilePath $py -ArgumentList @($script, '--direct') -WorkingDirectory (Join-Path $root 'daemon') -WindowStyle Hidden
    Add-Content -LiteralPath $log -Value ("[{0}] elevated HUD collector launched" -f (Get-Date -Format 'HH:mm:ss')) -Encoding UTF8
} catch {
    Add-Content -LiteralPath $log -Value ("[{0}] launch error: {1}" -f (Get-Date -Format 'HH:mm:ss'), $_.Exception.Message) -Encoding UTF8
}
