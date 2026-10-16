.monitors.elements | to_entries[] | .key as $m | .value.workspaces as $ws
| $ws.elements | to_entries[] | .key as $w | .value as $s
| ($s.name // "\($w + 1)") as $name
| ($w == $ws.focused) as $shown
| (
    ($s.containers.elements[]?, ($s.monocle_container // empty))
    | .windows as $r | $r.elements | to_entries[]
    | [$m, $w, $name, $shown, $r.elements[$r.focused].hwnd, (if .key == $r.focused then -1 else .key end), .value.hwnd, .value.exe, .value.title]
  ),
  (
    (($s.floating_windows | if type == "object" then .elements else . end)[]?, ($s.maximized_window // empty))
    | [$m, $w, $name, $shown, .hwnd, -1, .hwnd, .exe, .title]
  )
| map(tostring | gsub("[\t\r\n]"; " ")) | join("\t")
