-- System Settings
hl.window_rule({
	match = {
		class = "org.pulseaudio.pavucontrol",
	},
	float = true,
	size = "(monitor_w*0.4) (monitor_h*0.5)",
})

hl.window_rule({
	match = {
		class = "io.optimus_manager.OptimusManagerQt",
	},
	float = true,
})

hl.window_rule({
	match = {
		class = "nm-connection-editor",
	},
	float = true,
})

hl.window_rule({
	match = {
		class = "blueman-manager",
	},
	float = true,
	size = "(monitor_w*0.4) (monitor_h*0.5)",
})

-- Apps that need to float
hl.window_rule({
	match = {
		class = "org.qbittorrent.qBittorrent",
	},
	float = true,
})

hl.window_rule({
	match = {
		title = "^(btop)$",
	},
	float = true,
})

hl.window_rule({
	match = {
		title = "Bitwarden",
	},
	float = true,
})

hl.window_rule({
	match = {
		class = "^(Bitwarden)$",
	},
	size = "(monitor_w*0.55) (monitor_h*0.7)",
	center = true,
})

hl.window_rule({
	match = {
		class = "^(org.kde.kdeconnect.*)$",
	},
	float = true,
})

hl.window_rule({
	match = {
		class = "org.gnome.Calculator",
	},
	float = true,
})

-- File managers
hl.window_rule({
	match = {
		class = "org.gnome.Nautilus",
	},
	float = true,
})

hl.window_rule({
	match = {
		class = "org.kde.dolphin",
	},
	float = true,
})

hl.window_rule({
	match = {
		class = "thunar",
	},
	float = true,
})

hl.window_rule({
	match = {
		class = "^(io.bassi.Amberol)$",
	},
	float = true,
	opacity = 0.95,
})

-- Transparency
hl.window_rule({
	match = {
		class = "^(Code)$",
	},
	opacity = 0.95,
})

hl.window_rule({
	match = {
		class = "^(obsidian)$",
	},
	opacity = 0.95,
})

hl.window_rule({
	match = {
		class = "^(Spotify)$",
	},
	opacity = 0.95,
})

-- Dont show borders for single window
hl.workspace_rule({ workspace = "w[t1]", border_size = 0 })

-- Smart Gaps
hl.workspace_rule({ workspace = "w[tv1]", gaps_out = 0, gaps_in = 0 })
hl.workspace_rule({ workspace = "f[1]", gaps_out = 0, gaps_in = 0 })
hl.window_rule({ match = { float = false, workspace = "w[tv1]" }, border_size = 0 })
hl.window_rule({ match = { float = false, workspace = "w[tv1]" }, rounding = 0 })
hl.window_rule({ match = { float = false, workspace = "f[1]" }, border_size = 0 })
hl.window_rule({ match = { float = false, workspace = "f[1]" }, rounding = 0 })

local suppressMaximizeRule = hl.window_rule({
	-- Ignore maximize requests from all apps. You'll probably like this.
	name = "suppress-maximize-events",
	match = { class = ".*" },

	suppress_event = "maximize",
})
-- suppressMaximizeRule:set_enabled(false)

hl.window_rule({
	-- Fix some dragging issues with XWayland
	name = "fix-xwayland-drags",
	match = {
		class = "^$",
		title = "^$",
		xwayland = true,
		float = true,
		fullscreen = false,
		pin = false,
	},

	no_focus = true,
})
