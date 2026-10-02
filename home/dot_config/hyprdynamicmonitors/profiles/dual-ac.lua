hl.monitor({
	output = "desc:Chimei Innolux Corporation 0x1521",
	mode = "1920x1080@144",
	position = "0x0",
	scale = "1",
})

hl.monitor({
	output = "desc:Lenovo Group Limited R27q-30 U533MLPB",
	mode = "2560x1440@165",
	position = "1920x-180",
	scale = "1",
})

-- Pin workspace 10 to the laptop screen; workspaces 1-9 to the external monitor
hl.workspace_rule({ workspace = "10", monitor = "desc:Chimei Innolux Corporation 0x1521", default = true })
for i = 1, 9 do
	hl.workspace_rule({
		workspace = tostring(i),
		monitor = "desc:Lenovo Group Limited R27q-30 U533MLPB",
		default = (i == 1),
	})
end
