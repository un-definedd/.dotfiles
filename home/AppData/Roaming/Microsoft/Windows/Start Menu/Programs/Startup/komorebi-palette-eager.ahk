#Requires AutoHotkey v2.0.2
#SingleInstance Force

stateFile := A_Temp "\komorebi-palette-eager.tsv"
filterFile := EnvGet("KOMOREBI_CONFIG_HOME") "\palette.jq"
apps := []
shown := []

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

!+o:: Open()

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
    global apps
    RunWait(Format('{} /c komorebic.exe state | jq -r -f "{}" > "{}"', A_ComSpec, filterFile, stateFile), , "Hide")
    apps := []
    byExe := Map()
    Loop Parse FileRead(stateFile, "UTF-8"), "`n", "`r" {
        if A_LoopField = ""
            continue
        f := StrSplit(A_LoopField, "`t", , 9)
        if byExe.Has(f[8]) {
            byExe[f[8]].count += 1
            continue
        }
        app := {
            exe: f[8], name: f[3], label: RegExReplace(f[8], "i)\.exe$"),
            title: f[9], count: 1, text: f[3] " " f[8] " " f[9]
        }
        byExe[f[8]] := app
        apps.Push(app)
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
    for i, a in apps
        if s := Score(a.text, query.Value)
            lines .= (s * 1000 - i) "`t" i "`n"
    shown := []
    list.Opt("-Redraw")
    list.Delete()
    Loop Parse Sort(RTrim(lines, "`n"), "N R"), "`n" {
        if A_LoopField = ""
            continue
        a := apps[Integer(StrSplit(A_LoopField, "`t")[2])]
        shown.Push(a)
        list.Add(, a.name, a.label, a.count > 1 ? Format("{} (+{})", a.title, a.count - 1) : a.title)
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
    palette.Hide()
    RunWait(Format('komorebic.exe eager-focus "{}"', shown[row].exe), , "Hide")
}

HideOnDeactivate(wParam, lParam, msg, hwnd) {
    if hwnd = palette.Hwnd && !(wParam & 0xFFFF)
        palette.Hide()
}
