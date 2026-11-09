-- System Settings
hl.window_rule({
	match = {
		class = "org.pulseaudio.pavucontrol",
	},
	workspace = "10",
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
		class = "^(btop)$",
	},
	float = true,
	size = "(monitor_w*0.6) (monitor_h*0.65)",
	center = true,
})

hl.window_rule({
	match = {
		class = "^(wiremix|impala|bluetui)$",
	},
	float = true,
	size = "(monitor_w*0.5) (monitor_h*0.55)",
	center = true,
})

hl.window_rule({
	match = {
		title = "Bitwarden",
	},
	float = true,
})

hl.window_rule({
	match = {
		class = ".*nngceckbapebfimnlniiiahkandclblb.*",
	},
	float = true,
	center = true,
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

hl.window_rule({
	match = {
		class = "^(com.gabm.satty)$",
	},
	float = true,
	size = "(monitor_w*0.8) (monitor_h*0.8)",
	center = true,
})

hl.window_rule({
	match = {
		class = "^(io.bassi.Amberol)$",
	},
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
		class = "^(Spotify)$",
	},
	opacity = 0.95,
})

-- Dont show borders for single window
hl.workspace_rule({ workspace = "w[t1]", border_size = 0 })

-- Smart Gaps
hl.workspace_rule({ workspace = "w[tv1]", gaps_out = 0, gaps_in = 0 })
hl.workspace_rule({ workspace = "f[1]", gaps_out = 0, gaps_in = 0 })
hl.window_rule({ match = { float = false, workspace = "w[tv1]" }, border_size = 0, rounding = 0 })
hl.window_rule({ match = { float = false, workspace = "f[1]" }, border_size = 0, rounding = 0 })

hl.window_rule({
	name = "suppress-maximize-events",
	match = { class = ".*" },
	suppress_event = "maximize",
})

hl.window_rule({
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
hl.layer_rule({ match = { namespace = "selection" }, no_anim = true, animation = "none" })
hl.layer_rule({ match = { namespace = "rofi" }, no_anim = true, animation = "none" })
hl.layer_rule({ match = { namespace = "notifications" }, animation = "slide right" })
