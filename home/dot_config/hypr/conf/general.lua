hl.config({
	general = {
		gaps_in = 5,
		gaps_out = 10,
		border_size = 1,
		col = {
			active_border = activeBorderCol or foregroundCol,
			inactive_border = borderCol or backgroundCol,
		},
		layout = "dwindle",
		resize_on_border = false,
	},
})
