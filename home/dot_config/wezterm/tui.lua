local wezterm = require("wezterm")
local config = dofile(wezterm.home_dir .. "/.config/wezterm/wezterm.lua")

if config.colors.ansi and config.colors.brights then
	config.colors.brights[1] = config.colors.ansi[1]
end

return config
