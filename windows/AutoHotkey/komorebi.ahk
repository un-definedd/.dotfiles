#Requires AutoHotkey v2.0.2
#SingleInstance Force

Komorebic(cmd) {
    RunWait(Format("komorebic.exe {}", cmd), , "Hide")
}

RunHidden(cmd) {
    Run(cmd, , "Hide")
}

;RestartAll() {
;    script := A_UserProfile "\.config\scripts\restart_all.ps1"
;    RunHidden('pwsh.exe -NoProfile -WindowStyle Hidden -File "' script '"')
;}

#SuspendExempt
!+p::Suspend(-1)
#SuspendExempt False

; General
!q::Komorebic("close")
!f::Komorebic("toggle-maximize")
!+c::Reload()
;!+r::RestartAll()
^!h::RunHidden("shutdown.exe /h")
!+y::RunHidden("yasbc.exe reload")
!+t::Komorebic("manage")
!+q::Komorebic("stop")
!+Space::Komorebic("toggle-float")

; Apps
!w::Run("msedge.exe")
!e::Run("explorer.exe")
!Enter::Run("wezterm-gui")

; Focus windows
!h::Komorebic("focus left")
!j::Komorebic("focus down")
!k::Komorebic("focus up")
!l::Komorebic("focus right")
!+[::Komorebic("cycle-focus previous")
!+]::Komorebic("cycle-focus next")

; Move windows
!+h::Komorebic("move left")
!+j::Komorebic("move down")
!+k::Komorebic("move up")
!+l::Komorebic("move right")
!+Enter::Komorebic("promote")

; Stack windows
!Left::Komorebic("stack left")
!Down::Komorebic("stack down")
!Up::Komorebic("stack up")
!Right::Komorebic("stack right")
!;::Komorebic("unstack")
![::Komorebic("cycle-stack previous")
!]::Komorebic("cycle-stack next")

; Resize
!=::Komorebic("resize-axis horizontal increase")
!-::Komorebic("resize-axis horizontal decrease")
!+=::Komorebic("resize-axis vertical increase")
!+_::Komorebic("resize-axis vertical decrease")

; Manipulate windows
!t::Komorebic("toggle-float")
!+f::Komorebic("toggle-monocle")

; Window manager options
!p::Komorebic("toggle-pause")

; Layouts
!x::Komorebic("flip-layout horizontal")
!y::Komorebic("flip-layout vertical")

; Workspaces
!1::Komorebic("focus-workspace 0")
!2::Komorebic("focus-workspace 1")
!3::Komorebic("focus-workspace 2")
!4::Komorebic("focus-workspace 3")
!5::Komorebic("focus-workspace 4")
!6::Komorebic("focus-workspace 5")
!7::Komorebic("focus-workspace 6")
!8::Komorebic("focus-workspace 7")
!9::Komorebic("focus-workspace 8")
!0::Komorebic("focus-workspace 9")

; Move windows across workspaces
!+1::Komorebic("move-to-workspace 0")
!+2::Komorebic("move-to-workspace 1")
!+3::Komorebic("move-to-workspace 2")
!+4::Komorebic("move-to-workspace 3")
!+5::Komorebic("move-to-workspace 4")
!+6::Komorebic("move-to-workspace 5")
!+7::Komorebic("move-to-workspace 6")
!+8::Komorebic("move-to-workspace 7")
!+9::Komorebic("move-to-workspace 8")
!+0::Komorebic("move-to-workspace 9")

; Monitors
!+d::Komorebic("cycle-move-to-monitor next")
!+m::Komorebic("cycle-monitor next")
