#Requires AutoHotkey v2.0.2
#SingleInstance Force
SetCapsLockState "AlwaysOff"

capsDown := 0

*CapsLock:: {
    global capsDown
    if !capsDown
        capsDown := A_TickCount
}

*CapsLock up:: {
    global capsDown
    if A_PriorKey = "CapsLock" && A_TickCount - capsDown < 200
        Send "{Blind}{Esc}"
    capsDown := 0
}

#HotIf GetKeyState("CapsLock", "P")
*h:: Send "{Blind}{Left}"
*j:: Send "{Blind}{Down}"
*k:: Send "{Blind}{Up}"
*l:: Send "{Blind}{Right}"
*[:: Send "{Blind}{Home}"
*]:: Send "{Blind}{End}"
*;:: Send "{Blind}{Delete}"
*':: Send "{Blind}{Backspace}"
#HotIf
