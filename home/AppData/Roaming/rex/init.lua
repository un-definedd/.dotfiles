-- Windows Rex loads its server configuration from %AppData%\rex.
-- Keep the actual setup shared with WSL/Linux at ~/.config/rex/init.lua.
local home = os.getenv("USERPROFILE") or os.getenv("HOME")
if not home then
	error("Rex config: USERPROFILE/HOME is not set")
end

local separator = package.config:sub(1, 1)
dofile(home .. separator .. ".config" .. separator .. "rex" .. separator .. "init.lua")
