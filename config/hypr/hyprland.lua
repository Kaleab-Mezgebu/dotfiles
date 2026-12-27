-- Hyprland. Each part has its own file; see https://wiki.hypr.land for every option.
-- Later files win over earlier ones.

require("env")
require("monitors")
require("autostart")
require("look")
require("motion") -- springy windows, panels and workspaces
require("graphics") -- lighter in virtual machines
require("input")
require("rules")
local shortcuts = require("shortcuts") -- your changes to them, made with Super + /
require("keys")
require("panels") -- Quickshell panels

shortcuts.section("Your own")
-- Only on this computer, so neither is in the repository (nor are shortcuts.conf and settings.json):
-- hyprland-gui.lua is written by HyprMod (screens, cursor); user.lua is for your own changes
for _, name in ipairs({ "hyprland-gui", "user" }) do
	local file = io.open(os.getenv("HOME") .. "/.config/hypr/" .. name .. ".lua")
	if file then
		file:close()
		require(name)
	end
end

require("settings").finish() -- what you chose in the Settings app (Super + I) wins
shortcuts.finish()

-- Theme switcher
-- Read by hand rather than with require(), so a colour change
-- doesn't make Hyprland reload its whole config
local themeColors = io.open(os.getenv("HOME") .. "/.config/hypr/theme-colors.lua")
if themeColors then
	load(themeColors:read("a"))()
	themeColors:close()
end
