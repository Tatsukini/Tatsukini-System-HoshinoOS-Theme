param([switch]$Next,[string]$Image,[switch]$StopEngine)
$ErrorActionPreference='Stop'
$gallery='C:\Users\tatsukini\Pictures\Hoshino\Gallery'
$state=Join-Path $gallery '.rotation'
$log=Join-Path 'C:\Users\tatsukini\Desktop\HoshinoOS\docs' 'wallpaper.log'
# v0.21: never rotate/switch the wallpaper while game mode is on (no desktop switches in games).
$gameFlag=Join-Path 'C:\Users\tatsukini\Desktop\HoshinoOS\docs' 'game-mode.on'
if(Test-Path -LiteralPath $gameFlag){ exit 0 }
$exts='*.jpg','*.jpeg','*.png','*.webp'
$files=@(); foreach($e in $exts){ $files += Get-ChildItem -LiteralPath $gallery -Filter $e -File -ErrorAction SilentlyContinue }
$files=@($files | Where-Object { $_.Name -match '^(Hoshino_Wallhaven_|MidAutumn_frame)' } | Sort-Object Name)
if(-not $files.Count){ throw 'gallery empty' }
$idx=0
if($Next -or -not $Image){ if(Test-Path -LiteralPath $state){ try{ $idx=[int](Get-Content -LiteralPath $state -Raw) }catch{} }; if($Next){ $idx=($idx+1)%$files.Count } }
if($Image){ $pick=(Resolve-Path -LiteralPath $Image).Path } else { $pick=$files[$idx].FullName; Set-Content -LiteralPath $state -Value $idx -Encoding ASCII }
if($StopEngine){ Get-Process wallpaper32 -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue }
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class HoshinoWallpaper { [DllImport("user32.dll", CharSet=CharSet.Unicode, SetLastError=true)] public static extern bool SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni); }
"@
Set-ItemProperty 'HKCU:\Control Panel\Desktop' -Name WallpaperStyle -Value '10' -Force
Set-ItemProperty 'HKCU:\Control Panel\Desktop' -Name TileWallpaper -Value '0' -Force
$ok=[HoshinoWallpaper]::SystemParametersInfo(20,0,$pick,3)
"$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') set=$ok idx=$idx file=$(Split-Path $pick -Leaf)" | Add-Content -LiteralPath $log -Encoding UTF8
"set wallpaper: $(Split-Path $pick -Leaf) (ok=$ok)"
