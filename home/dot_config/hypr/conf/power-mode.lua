local function read_mode()
	local runtime = os.getenv("XDG_RUNTIME_DIR") or "/tmp"
	local f = io.open(runtime .. "/hypr-power-mode", "r")
	if f then
		local mode = f:read("*l")
		f:close()
		if mode == "ac" or mode == "bat" then
			return mode
		end
	end

	local ac = io.open("/sys/class/power_supply/AC0/online", "r")
	if ac then
		local val = ac:read("*l")
		ac:close()
		if val == "0" then
			return "bat"
		end
	end

	return "ac"
end

if read_mode() == "bat" then
	hl.config({
		animations = { enabled = false },
		decoration = { blur = { enabled = false }, rounding = 0 },
		general = { gaps_in = 0, gaps_out = 0, border_size = 1 },
	})
end
