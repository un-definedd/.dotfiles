return {
	foreground = "{{foreground}}",
	background = "{% if (background | red | int) + (background | green | int) + (background | blue | int) > 384 %}{{background}}{% else %}#000000{% endif %}",
	selection = "{{color0}}",
	surface = "{{color0}}",
	accent = "{{cursor}}",
	muted = "{{color6}}",
	dim = "{{color8}}",
	status = "{{color8}}",
	ansi = { "{{color0}}", "{{color1}}", "{{color2}}", "{{color3}}", "{{color4}}", "{{color5}}", "{{color6}}", "{{color7}}" },
	brights = { "{{foreground | blend(background)}}","{{color9}}", "{{color10}}", "{{color11}}", "{{color12}}", "{{color13}}", "{{color14}}", "{{color15}}" },
}
