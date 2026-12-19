#Requires AutoHotkey v2.0
#SingleInstance Force
Persistent

; HoshinoOS: Win tap -> toggle the big HoshinoOS-styled Windows bar (native taskbar).
;   OFF (default): regular dock follows the original auto-hide rules; big Windows bar hidden.
;   ON : styled native taskbar shown; regular dock forced hidden (bottom-edge hover cannot
;        summon it); top bar keeps its own auto-hide rules. Win again -> back to normal.
; Implemented with a mode flag file watched by topbar-autohide.ps1; the real taskbar is always
; rendered (hiding/showing it with ShowWindow made its XAML/auto-hide state unreliable).
; Flow Launcher stays on Alt+Space. Win+E / Win+L / Win+Arrow do not toggle.
modef := "C:\Users\tatsukini\Desktop\HoshinoOS\docs\winbar-mode.on"
logf  := "C:\Users\tatsukini\Desktop\HoshinoOS\docs\win-key-ahk.log"
FileAppend(A_Now " win-key-flow.ahk started`n", logf)

ToggleWindowsBar() {
    global modef, logf
    if FileExist(modef) {
        FileDelete(modef)
        FileAppend(A_Now " winbar OFF (normal dock mode)`n", logf)
    } else {
        FileAppend("1", modef)
        FileAppend(A_Now " winbar ON (Windows bar mode)`n", logf)
    }
}

~LWin up:: {
    if (A_PriorKey = "LWin")
        ToggleWindowsBar()
}
~RWin up:: {
    if (A_PriorKey = "RWin")
        ToggleWindowsBar()
}
