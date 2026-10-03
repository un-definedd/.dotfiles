hl.config({
	general = {
		gaps_in = 5,
		gaps_out = 10,
		border_size = 1,
		col = {
			active_border = foregroundCol,
			inactive_border = dimCol or backgroundCol,
		},
		layout = "dwindle",
		resize_on_border = false,
	},
})
