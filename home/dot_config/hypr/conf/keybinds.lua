local mainMod = "ALT"

-- General
hl.bind(mainMod .. " + Q", hl.dsp.window.close())
hl.bind(
	mainMod .. " + SHIFT + Q",
	hl.dsp.exec_cmd("kill -9 $(hyprctl activewindow | grep pid | tail -1 | awk '{print$2}')")
)
hl.bind(mainMod .. " + X", hl.dsp.exec_cmd("hyprctl kill"))
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen())
hl.bind(mainMod .. " + SHIFT + F", hl.dsp.window.fullscreen({ mode = "maximized" }))
hl.bind(mainMod .. " + SHIFT + Space", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + V", hl.dsp.layout("togglesplit"))

-- Quick access to wallpapers and screenshots
hl.bind(mainMod .. " + SHIFT + P", hl.dsp.exec_cmd("nautilus ~/Sync/wallpapers"))
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("nautilus ~/Sync/screenshots"))

-- Restart/reload stuff
hl.bind("SUPER + Escape", hl.dsp.exec_cmd("pkill -x waybar; waybar"))
hl.bind("SUPER + SHIFT + W", hl.dsp.exec_cmd("pkill waybar"))
hl.bind("CTRL + ALT + Delete", hl.dsp.exit())
hl.bind(mainMod .. " + SHIFT + C", hl.dsp.exec_cmd("hyprctl reload"))

-- Apps and utils
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd("nautilus --new-window"))
hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd("wezterm start"))
hl.bind(mainMod .. " + W", hl.dsp.exec_cmd("brave"))
hl.bind(mainMod .. " + SHIFT + W", hl.dsp.exec_cmd("brave --incognito"))
hl.bind("SUPER + SHIFT + C", hl.dsp.exec_cmd("hyprpicker -an"))
hl.bind("SUPER + L", hl.dsp.exec_cmd("hyprlock -q"))
hl.bind("SUPER + W", hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/set_wall --pick"))
hl.bind("SUPER + C", hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/set_theme"))

-- Launchers
local rofiScriptDir = "~/.config/rofi/scripts/"
hl.bind(mainMod .. " + Space", hl.dsp.exec_cmd("rofi -show drun -theme ~/.config/rofi/config/menu.rasi"))
hl.bind("SUPER + E", hl.dsp.exec_cmd(rofiScriptDir .. "powermenu"))
hl.bind("SUPER + V", hl.dsp.exec_cmd(rofiScriptDir .. "clipboard"))
hl.bind(mainMod .. " + U", hl.dsp.exec_cmd(rofiScriptDir .. "clipboard"))
hl.bind("SUPER + SHIFT + V", hl.dsp.exec_cmd(rofiScriptDir .. "clipboard-images"))
hl.bind(mainMod .. " + SHIFT + U", hl.dsp.exec_cmd(rofiScriptDir .. "clipboard-images"))
hl.bind("SUPER + K", hl.dsp.exec_cmd("rofi -show calc -modi calc:" .. os.getenv("HOME") .. "/.config/rofi/scripts/calc -no-show-icons -theme ~/.config/rofi/config/menu.rasi"))
hl.bind("SUPER + R", hl.dsp.exec_cmd(rofiScriptDir .. "hyprland_profiles"))

-- Dictation
hl.bind(mainMod .. " + I", hl.dsp.exec_cmd("voxtype record toggle"))
hl.bind(mainMod .. " + SHIFT + I", hl.dsp.exec_cmd("voxtype record toggle --profile clipboard"))
hl.define_submap("voxtype_suppress", function()
	hl.bind("F12", hl.dsp.submap("reset"))
end)

-- Audio control
hl.bind("xf86audioraisevolume", hl.dsp.exec_cmd("pamixer -i 5 --allow-boost"), { repeating = true })
hl.bind("xf86audiolowervolume", hl.dsp.exec_cmd("pamixer -d 5"), { repeating = true })
hl.bind("xf86audiomute", hl.dsp.exec_cmd("pamixer -t"))
hl.bind("SUPER + Equal", hl.dsp.exec_cmd("pamixer -i 5 --allow-boost"), { repeating = true })
hl.bind("SUPER + Minus", hl.dsp.exec_cmd("pamixer -d 5"), { repeating = true })
hl.bind("SUPER + Backspace", hl.dsp.exec_cmd("pamixer -t"))

-- Media control
hl.bind("xf86audioplay", hl.dsp.exec_cmd("playerctl play-pause"))
hl.bind("xf86audiopause", hl.dsp.exec_cmd("playerctl play-pause"))
hl.bind("xf86audionext", hl.dsp.exec_cmd("playerctl next"))
hl.bind("xf86audioprev", hl.dsp.exec_cmd("playerctl previous"))
hl.bind("xf86audiostop", hl.dsp.exec_cmd("playerctl stop"))

hl.bind("SUPER + P", hl.dsp.exec_cmd("playerctl play-pause"))
hl.bind("SUPER + bracketRight", hl.dsp.exec_cmd("playerctl next"))
hl.bind("SUPER + bracketLeft", hl.dsp.exec_cmd("playerctl previous"))

-- Laptop brightness
hl.bind("xf86monbrightnessup", hl.dsp.exec_cmd("brillo -A 5 -q -u 150000"), { repeating = true })
hl.bind("xf86monbrightnessdown", hl.dsp.exec_cmd("brillo -U 5 -q -u 150000"), { repeating = true })
hl.bind("SUPER + d", hl.dsp.exec_cmd("brillo -U 5 -q -u 150000"), { repeating = true })
hl.bind("SUPER + i", hl.dsp.exec_cmd("brillo -A 5 -q -u 150000"), { repeating = true })
hl.bind("SUPER + SHIFT + D", hl.dsp.exec_cmd("~/.config/scripts/toggle_laptop_display"))

-- Toggle mic
hl.bind("xf86audiomicmute", hl.dsp.exec_cmd("pamixer --default-source -t"))
hl.bind("SUPER + M", hl.dsp.exec_cmd("pamixer --default-source -t"))
hl.bind("SUPER + A", hl.dsp.exec_cmd("wezterm start --class wiremix -- wiremix -v input"))
hl.bind("SUPER + B", hl.dsp.exec_cmd("wezterm --config-file ~/.config/wezterm/tui.lua start --always-new-process --class bluetui -- bluetui"))
hl.bind("SUPER + N", hl.dsp.exec_cmd("wezterm start --class impala -- impala"))

-- Toggle touchpad
local touchpad = "elan1205:00-04f3:30e9-touchpad"
local touchpadEnabled = true
hl.device({ name = touchpad, enabled = touchpadEnabled })
hl.bind("SUPER + T", function()
	touchpadEnabled = not touchpadEnabled
	hl.device({ name = touchpad, enabled = touchpadEnabled })
	hl.exec_cmd("notify-send Touchpad " .. (touchpadEnabled and "Enabled" or "Disabled"))
end)

-- Screenshot
local function screenshotFocused(cmd)
	return function()
		hl.exec_cmd(string.format(cmd, hl.get_active_monitor().name))
	end
end
local function frozenRegion(grimArgs, cmd)
	return hl.dsp.exec_cmd(
		string.format(
			'f=$XDG_RUNTIME_DIR/region-capture; hyprpicker -r -z >/dev/null 2>&1 & p=$!; sleep .1; g=$(slurp) && grim %s -g "$g" "$f"; ok=$?; kill $p; [ $ok = 0 ] && %s',
			grimArgs,
			cmd
		)
	)
end
local copyWithEdit = 'wl-copy --type image/png < "$f" && [ "$(notify-send -a Screenshot -i "$f" -A default=Edit "Screenshot copied" "Click to edit")" = default ] && satty -f "$f"'
hl.bind("Print", screenshotFocused("grim -t ppm -o %s - | satty -f -"))
hl.bind("SUPER + Print", frozenRegion("-t ppm", 'satty -f "$f"'))
-- On laptop, cuz I don't have a ptrscr key :)
hl.bind("SUPER + S", screenshotFocused("grim -t ppm -o %s - | satty -f -"))
hl.bind("SUPER + SHIFT + S", frozenRegion("-t ppm", 'satty -f "$f"'))
-- Just Copy screenshot to clipboard
hl.bind(mainMod .. " + S", screenshotFocused('f=$XDG_RUNTIME_DIR/screen-capture; grim -l 1 -o %s "$f" && ' .. copyWithEdit))
hl.bind("CTRL + ALT + S", frozenRegion("-l 1", copyWithEdit))
hl.bind(
	"SUPER + O",
	frozenRegion("-t png", 'tesseract "$f" stdout --psm 6 -l eng 2>/dev/null | wl-copy && notify-send "Text copied"')
)

-- Move focus with mainMod + vim keys
hl.bind(mainMod .. " + H", hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + L", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + K", hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + J", hl.dsp.focus({ direction = "down" }))

-- Move windows with mainMod + shift + vim keys
hl.bind(mainMod .. " + SHIFT + h", hl.dsp.window.move({ direction = "l" }))
hl.bind(mainMod .. " + SHIFT + l", hl.dsp.window.move({ direction = "r" }))
hl.bind(mainMod .. " + SHIFT + k", hl.dsp.window.move({ direction = "u" }))
hl.bind(mainMod .. " + SHIFT + j", hl.dsp.window.move({ direction = "d" }))

-- Resize windows
hl.bind("CTRL + ALT + k", hl.dsp.window.resize({ x = 0, y = -20, relative = true }), { repeating = true })
hl.bind("CTRL + ALT + j", hl.dsp.window.resize({ x = 0, y = 20, relative = true }), { repeating = true })
hl.bind("CTRL + ALT + l", hl.dsp.window.resize({ x = 20, y = 0, relative = true }), { repeating = true })
hl.bind("CTRL + ALT + h", hl.dsp.window.resize({ x = -20, y = 0, relative = true }), { repeating = true })

-- Switch workspaces with mainMod + [1-10]
for i = 1, 10 do
	local num = i % 10
	hl.bind(mainMod .. " + " .. num, hl.dsp.focus({ workspace = i }))
	hl.bind(mainMod .. " + SHIFT + " .. num, hl.dsp.window.move({ workspace = i }))
end

-- Use arrow keys
hl.bind(mainMod .. " + SHIFT + right", hl.dsp.window.move({ workspace = "e+1" }))
hl.bind(mainMod .. " + SHIFT + left", hl.dsp.window.move({ workspace = "e-1" }))

-- Move/resize windows
hl.bind("SUPER + mouse:272", hl.dsp.window.drag())
hl.bind("SUPER + mouse:273", hl.dsp.window.resize())
