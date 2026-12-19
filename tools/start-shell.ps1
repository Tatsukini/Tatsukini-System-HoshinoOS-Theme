# HoshinoOS Shell — logon task entry (elevated wrapper).
# GlazeWM is intentionally NOT started: 3.10.1 repeatedly fail-fast crashed (0xC0000409)
# in this setup; native Windows window management is used instead (also matches the
# "no auto-tiling" requirement). The rest of the shell is independent of GlazeWM:
# Zebar bar/dock, tray provider, audio, soundd, Win->Flow, workarea 42px, auto-hide.
$ErrorActionPreference = 'Continue'
$root = 'C:\Users\tatsukini\Desktop\HoshinoOS'
& (Join-Path $root 'tools\shell-start.ps1')
