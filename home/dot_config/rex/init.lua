-- Shared Rex server configuration for Windows and WSL/Linux.
-- Windows loads this through %AppData%/rex/init.lua.

local is_windows = package.config:sub(1, 1) == "\\"

-- Direct bindings: no prefix/leader. Ctrl+Alt+H/J/K/L navigates panes;
-- Ctrl+Shift+H/J/K/L resizes them.
rex.bind("ctrl+shift+;", "pane.split", { direction = "right" })
rex.bind("ctrl+shift+'", "pane.split", { direction = "down" })
rex.bind("ctrl+shift+p", "client.palette.toggle")
rex.unbind("ctrl+shift+t", "client.tab.new")
rex.unbind("ctrl+n", "client.window.new")
rex.bind("ctrl+n", "client.tab.new")
rex.unbind("ctrl+shift+n", "session.new")
rex.bind("ctrl+shift+n", "client.window.new")
rex.unbind("ctrl+shift+s", "client.tab_style.toggle")
rex.bind("ctrl+shift+s", "session.new")
rex.bind("ctrl+shift+b", "client.sidebar.toggle")
rex.bind("ctrl+alt+v", "pane.copy_mode.enter")
rex.bind("ctrl+alt+r", "client.tab.rename")
rex.bind("ctrl+alt+q", "pane.close")

rex.bind("ctrl+alt+h", "pane.focus.left")
rex.bind("ctrl+alt+j", "pane.focus.down")
rex.bind("ctrl+alt+k", "pane.focus.up")
rex.bind("ctrl+alt+l", "pane.focus.right")

rex.bind("ctrl+shift+h", "pane.resize", { direction = "left", amount = 5 })
rex.bind("ctrl+shift+j", "pane.resize", { direction = "down", amount = 5 })
rex.bind("ctrl+shift+k", "pane.resize", { direction = "up", amount = 5 })
rex.bind("ctrl+shift+l", "pane.resize", { direction = "right", amount = 5 })

for i = 1, 6 do
	rex.bind("ctrl+" .. i, "client.tab.goto", { index = i })
end

rex.bind("ctrl+shift+[", "client.tab.move.backward")
rex.bind("ctrl+shift+]", "client.tab.move.forward")
rex.bind("f11", "client.window.fullscreen.toggle")

-- In Rex, this opens a new session on a selected remote host (e.g. WSL),
-- rather than creating a WSL domain tab inside the local Windows session.
if is_windows then
	rex.bind("ctrl+alt+w", "session.new.on_host")
end
