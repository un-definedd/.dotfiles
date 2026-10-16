#Requires AutoHotkey v2.0.2
#SingleInstance Force

stateFile := A_Temp "\komorebi-palette.tsv"
filterFile := EnvGet("KOMOREBI_CONFIG_HOME") "\palette.jq"
windows := []
shown := []
members := Map()

palette := Gui("+AlwaysOnTop -Caption +ToolWindow +Border")
palette.BackColor := "282828"
palette.MarginX := 8
palette.MarginY := 8
palette.SetFont("s11 cEBDBB2", "JetBrainsMono Nerd Font")
query := palette.AddEdit("w720 Background3C3836 -E0x200")
list := palette.AddListView("w720 r12 -Hdr -Multi -E0x200 Background282828", ["Workspace", "App", "Title"])
list.ModifyCol(1, 50)
list.ModifyCol(2, 160)
list.ModifyCol(3, 490)
palette.AddButton("Default Hidden", "Go").OnEvent("Click", (*) => Choose())
query.OnEvent("Change", (*) => Render())
list.OnEvent("DoubleClick", (*) => Choose())
palette.OnEvent("Escape", (*) => palette.Hide())
OnMessage(0x6, HideOnDeactivate)

!+p:: Open()

#HotIf WinActive("ahk_id " palette.Hwnd)
Down::
^j::
^n:: Move(1)
Up::
^k::
^p:: Move(-1)
#HotIf

Open() {
    query.Value := ""
    list.Delete()
    palette.Show("AutoSize Center")
    query.Focus()
    Load()
    Render()
}

Load() {
    global windows, members
    RunWait(Format('{} /c komorebic.exe state | jq -r -f "{}" > "{}"', A_ComSpec, filterFile, stateFile), , "Hide")
    windows := []
    members := Map()
    Loop Parse FileRead(stateFile, "UTF-8"), "`n", "`r" {
        if A_LoopField = ""
            continue
        f := StrSplit(A_LoopField, "`t", , 9)
        key := f[1] ":" f[2]
        if !members.Has(key)
            members[key] := Map()
        members[key][Integer(f[7])] := true
        windows.Push({
            monitor: f[1], workspace: f[2], name: f[3], onScreen: f[4] = "true",
            visible: Integer(f[5]), stack: Integer(f[6]), hwnd: Integer(f[7]),
            exe: RegExReplace(f[8], "i)\.exe$"), title: f[9], key: key,
            text: f[3] " " f[8] " " f[9]
        })
    }
}

Score(text, input) {
    total := 1
    for term in StrSplit(input, " ") {
        pos := 0, prev := -1
        Loop Parse term {
            pos := InStr(text, A_LoopField, false, pos + 1)
            if !pos
                return 0
            total += pos = prev + 1 ? 4 : 1
            if pos = 1 || InStr(" .-_\/", SubStr(text, pos - 1, 1))
                total += 2
            prev := pos
        }
    }
    return total
}

Render() {
    global shown
    lines := ""
    for i, w in windows
        if s := Score(w.text, query.Value)
            lines .= (s * 1000 - i) "`t" i "`n"
    shown := []
    list.Opt("-Redraw")
    list.Delete()
    Loop Parse Sort(RTrim(lines, "`n"), "N R"), "`n" {
        if A_LoopField = ""
            continue
        w := windows[Integer(StrSplit(A_LoopField, "`t")[2])]
        shown.Push(w)
        list.Add(, w.name, w.exe, w.title)
    }
    list.Modify(1, "Select Focus Vis")
    list.Opt("+Redraw")
}

Move(delta) {
    row := list.GetNext() + delta
    if row >= 1 && row <= list.GetCount()
        list.Modify(row, "Select Focus Vis")
}

Choose() {
    row := list.GetNext()
    if !row
        return
    w := shown[row]
    palette.Hide()
    if !w.onScreen {
        RunWait(Format("komorebic.exe focus-monitor-workspace {} {}", w.monitor, w.workspace), , "Hide")
        deadline := A_TickCount + 500
        while A_TickCount < deadline && !members[w.key].Has(WinExist("A"))
            Sleep(10)
    }
    try WinActivate("ahk_id " w.visible)
    catch
        return
    if w.stack >= 0
        RunWait("komorebic.exe focus-stack-window " w.stack, , "Hide")
}

HideOnDeactivate(wParam, lParam, msg, hwnd) {
    if hwnd = palette.Hwnd && !(wParam & 0xFFFF)
        palette.Hide()
}
