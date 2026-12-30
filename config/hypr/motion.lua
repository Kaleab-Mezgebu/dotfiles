-- How windows, panels and workspaces move.
-- Springs instead of timed curves: things have weight, and glide to a stop without bouncing.

local settings = require("settings")
local M = {}
local silk, gust -- how windows bend: when opening or dragged, and quicker when flying in
local calm = 600 -- how long a window that flew in needs to come to rest, in ms
-- A number from the Settings app; a slip in the file made by hand counts as not chosen
local function number(key, first, low, high)
	local value = settings.get(key, first)
	return type(value) == "number" and math.max(low, math.min(high, value)) or first
end

-- Speed and bend come from the Settings app; 1 is how it was designed
function M.tune()
	local speed, bend = settings.get("motion.speed", 1), settings.get("motion.bend", 1)
	-- How they bend. swing: 0 comes to rest at once, 1 keeps rippling; weight: how many times longer a bend lasts
	local swing, weight = number("motion.swing", 0, 0, 1), number("motion.weight", 1, 0.6, 2.5)

	-- Damping is how quickly a spring calms down: lower bounces more
	local function spring(name, stiffness, damping)
		hl.curve(name, { type = "spring", mass = 1, stiffness = stiffness * speed * speed, damping = damping * speed })
	end
	spring("bloom", 380, 35) -- panels
	spring("unfurl", 2000, 88) -- apps opening
	spring("glide", 1100, 66) -- windows moving, and flying in
	spring("cruise", 1000, 63) -- workspaces
	hl.curve("leave", { type = "bezier", points = { { 0.3, 0.1 }, { 0.8, 0.7 } } }) -- closing: gathers speed and is gone
	hl.curve("soft", { type = "bezier", points = { { 0.2, 0.6 }, { 0.3, 1 } } }) -- fades

	-- Apps
	hl.animation({ leaf = "windowsIn", enabled = true, speed = 5, spring = "unfurl", style = "popin 20%" })
	hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.9 / speed, bezier = "leave", style = "popin 30%" })
	hl.animation({ leaf = "windowsMove", enabled = true, speed = 5, spring = "glide" })
	hl.animation({ leaf = "fadeIn", enabled = true, speed = 1 / speed, bezier = "soft" })
	hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.9 / speed, bezier = "leave" })

	-- Launcher, notifications and other panels
	hl.animation({ leaf = "layersIn", enabled = true, speed = 4, spring = "bloom", style = "popin 88%" })
	hl.animation({ leaf = "layersOut", enabled = true, speed = 1.8 / speed, bezier = "leave", style = "popin 92%" })
	hl.animation({ leaf = "fadeLayersIn", enabled = true, speed = 1.8 / speed, bezier = "soft" })
	hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.8 / speed, bezier = "leave" })

	-- Workspaces: one drifts away and melts, the wallpaper shows for a moment, the next glides in
	hl.animation({ leaf = "workspaces", enabled = true, speed = 5, spring = "cruise", style = "slidefade 35%" })
	hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 5, spring = "bloom", style = "slidefadevert 60%" })

	-- Windows bend like silk when they open, move or change size. intensity: how far they bend;
	-- lower stiffness: softer cloth (at most 1000); lower damping: more ripples.
	-- The preview in the Settings app does the same sums: quickshell/settings/cloth.js
	local function cloth(intensity, stiffness, damping)
		stiffness, damping = math.min(1000, stiffness * speed * speed), math.min(damping * speed, 80)
		local rest = (damping / 2 / math.sqrt(stiffness)) ^ (1 - swing) * 0.12 ^ swing -- 1: no ripple at all
		stiffness = stiffness / weight ^ 2
		damping = 2 * math.sqrt(stiffness) * rest
		local mass = math.min(1, 1000 / stiffness) -- stiffer than Hyprland allows: a lighter cloth does the same
		return {
			enabled = bend > 0, intensity = math.min(0.98, intensity * bend),
			stiffness = math.min(1000, stiffness * mass), damping = damping * mass, mass = mass, -- rounding must not pass 1000
			mesh = settings.get("motion.crease", false) and 3 or 32, -- in how many places it can bend: few make creases
		}
	end
	silk, gust = cloth(0.6, 900, 50), cloth(0.95, 620, 42)
	silk.intensity = math.min(silk.intensity, 0.9 / weight ^ 0.25) -- a heavy window lags further: more would fold its corner over
	calm = math.max(600, math.floor(250 + 8800 * gust.mass / gust.damping))
	hl.config({ decoration = { wobble = silk } })
end
M.tune()
hl.config({ decoration = { glow = { enabled = false, color = "rgba(ffffff00)", color_inactive = "rgba(ffffff00)" } } }) -- see FLARE

-- Nothing below may ever break switching or opening: a mistake here only means no effect
local function safely(effect)
	return function(...)
		pcall(effect, ...)
	end
end

----------------
---- FLARE  ----
----------------
-- A rim of light, in the theme's colour, catches a window's edges and melts away

local flashes = 0

-- The theme's border colour, brightened, with the given strength from 0 to 1
local function light(strength)
	local argb = tonumber(hl.get_config("general.col.active_border").colors[1])
	local out = 0
	for shift = 0, 16, 8 do
		local part = (argb >> shift) & 0xff
		out = out | (math.floor(part + (255 - part) * 0.55) << shift)
	end
	return string.format("rgba(%06x%02x)", out, math.floor(strength * 255))
end

local function flare(strength, hold)
	if not settings.get("motion.light", true) then return end
	flashes = flashes + 1
	local mine = flashes
	local function glow(settings)
		hl.config({ decoration = { glow = settings } })
	end
	glow({ enabled = true, range = 70, render_power = 2, color = light(strength), color_inactive = light(0) })
	hl.timer(safely(function()
		if mine == flashes then glow({ color = light(0) }) end
	end), { timeout = hold, type = "oneshot" })
	hl.timer(safely(function()
		if mine == flashes then glow({ enabled = false }) end -- costs nothing between flashes
	end), { timeout = hold + 900, type = "oneshot" })
end

hl.animation({ leaf = "fadeGlow", enabled = true, speed = 5, bezier = "soft" })

hl.on("window.open", safely(function(window)
	hl.config({ decoration = { wobble = silk } })
	if window and window.mapped then flare(0.8, 90) end
end))

------------------
---- FLY IN   ----
------------------
-- Windows of the workspace you go to swoop in from the side you are heading for, like one sheet of cloth.
-- They are put aside for a moment with a gap, then the spring above brings them home.

local ASIDE, BELOW, DEEP = 950, 420, 700 -- how far away they start; going back they come from deeper below
local shown, away, flights = {}, {}, 0
-- Put aside, a window keeps its size. A new size, even for a moment, makes browsers and Spotify lay out everything twice.
local keep = hl.window_rule({ name = "keep-size", match = { float = false }, min_size = "window_w window_h", enabled = false })

for _, monitor in ipairs(hl.get_monitors()) do
	local workspace = hl.get_active_workspace(monitor)
	if workspace then shown[monitor.name] = workspace.id end
end

-- Keys, and clicks on the bar. A touchpad swipe already follows your fingers, also when the mouse rests on the bar
local clicked = 0
hl.bind("mouse:272", safely(function()
	local cursor, monitor = hl.get_cursor_pos(), hl.get_active_monitor()
	if not cursor or not monitor or cursor.y - monitor.position.y >= 24 then return end
	clicked = clicked + 1
	local mine = clicked
	hl.timer(function() if mine == clicked then clicked = 0 end end, { timeout = 600, type = "oneshot" })
end), { non_consuming = true })
local function wanted()
	return MOTION_TEST or hl.is_key_down("Super_L") or hl.is_key_down("Super_R") or clicked > 0
end

hl.on("workspace.active", safely(function(workspace)
	if not workspace or workspace.special or not workspace.monitor then return end
	local before = shown[workspace.monitor.name]
	shown[workspace.monitor.name] = workspace.id
	if before == workspace.id or workspace.windows == 0 or workspace.has_fullscreen or not wanted() then return end
	if not settings.get("motion.swoop", true) or not hl.get_config("animations.enabled") then return end

	local side = (before and workspace.id < before) and "right" or "left"
	local edge = hl.get_config("general.gaps_out").top
	local screen = workspace.monitor
	local wide, high = screen.width / screen.scale, screen.height / screen.scale
	if screen.transform % 2 == 1 then wide, high = high, wide end
	local key = table.concat({ workspace.id, side, edge, wide, high }, " ")
	flights = flights + 1
	local mine = flights
	hl.config({ decoration = { wobble = gust } })
	hl.animation({ leaf = "windowsMove", enabled = false }) -- put them aside unseen
	hl.config({ misc = { size_limits_tiled = true } })
	keep:set_enabled(true)
	if away[key] then
		away[key]:set_enabled(true)
	else
		local gaps = { top = math.floor(math.min(BELOW, high * 0.55)), right = edge, bottom = edge, left = edge }
		if side == "left" then gaps.left = math.floor(math.min(ASIDE, wide * 0.7)) else gaps.top = math.floor(math.min(DEEP, high * 0.88)) end
		away[key] = hl.workspace_rule({ workspace = tostring(workspace.id), gaps_out = gaps })
	end
	hl.exec_scheduled_prop_refresh_immediately()
	hl.timer(function()
		hl.animation({ leaf = "windowsMove", enabled = true, speed = 5, spring = "glide" })
		away[key]:set_enabled(false)
		keep:set_enabled(false)
		hl.config({ misc = { size_limits_tiled = false } })
		hl.exec_scheduled_prop_refresh_immediately()
	end, { timeout = 1, type = "oneshot" })
	hl.timer(function()
		if mine == flights then hl.config({ decoration = { wobble = silk } }) end
	end, { timeout = calm, type = "oneshot" })
	flare(0.8, 150)
end))

return M
