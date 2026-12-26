-- How windows, panels and workspaces move.
-- Springs instead of timed curves: things have weight, and glide to a stop without bouncing.
-- Undo: ~/.config/theme/before-motion/undo.sh

-- Damping is how quickly a spring calms down: lower bounces more
hl.curve("bloom", { type = "spring", mass = 1, stiffness = 380, damping = 35 }) -- panels
hl.curve("unfurl", { type = "spring", mass = 1, stiffness = 2000, damping = 88 }) -- apps opening
hl.curve("glide", { type = "spring", mass = 1, stiffness = 1100, damping = 66 }) -- windows moving, and flying in
hl.curve("cruise", { type = "spring", mass = 1, stiffness = 1000, damping = 63 }) -- workspaces
hl.curve("leave", { type = "bezier", points = { { 0.3, 0.1 }, { 0.8, 0.7 } } }) -- closing: gathers speed and is gone
hl.curve("soft", { type = "bezier", points = { { 0.2, 0.6 }, { 0.3, 1 } } }) -- fades

-- Apps
hl.animation({ leaf = "windowsIn", enabled = true, speed = 5, spring = "unfurl", style = "popin 20%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.9, bezier = "leave", style = "popin 30%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 5, spring = "glide" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 1, bezier = "soft" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.9, bezier = "leave" })

-- Launcher, notifications and other panels
hl.animation({ leaf = "layersIn", enabled = true, speed = 4, spring = "bloom", style = "popin 88%" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 1.8, bezier = "leave", style = "popin 92%" })
hl.animation({ leaf = "fadeLayersIn", enabled = true, speed = 1.8, bezier = "soft" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.8, bezier = "leave" })

-- Workspaces: one drifts away and melts, the wallpaper shows for a moment, the next glides in
hl.animation({ leaf = "workspaces", enabled = true, speed = 5, spring = "cruise", style = "slidefade 35%" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 5, spring = "bloom", style = "slidefadevert 60%" })

-- Windows bend like silk when they open, move or change size. intensity: how far they bend;
-- lower stiffness: softer cloth; lower damping: more ripples
local silk = { enabled = true, intensity = 0.6, stiffness = 900, damping = 50, mesh = 32 } -- opening, dragging
local gust = { enabled = true, intensity = 0.95, stiffness = 620, damping = 42, mesh = 32 } -- workspaces flying in: quicker
hl.config({
	decoration = {
		wobble = silk,
		glow = { enabled = false, color = "rgba(ffffff00)", color_inactive = "rgba(ffffff00)" }, -- see FLARE
	},
})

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

local ASIDE, BELOW = 950, 420 -- how far away they start
local shown, away, flights = {}, {}, 0

for _, monitor in ipairs(hl.get_monitors()) do
	local workspace = hl.get_active_workspace(monitor)
	if workspace then shown[monitor.name] = workspace.id end
end

-- Keys, scrolling and clicks on the bar; a touchpad swipe already follows your fingers
local function wanted()
	if MOTION_TEST or hl.is_key_down("Super_L") or hl.is_key_down("Super_R") then return true end
	local cursor, monitor = hl.get_cursor_pos(), hl.get_active_monitor()
	return cursor and monitor and cursor.y - monitor.position.y < 24
end

hl.on("workspace.active", safely(function(workspace)
	if not workspace or workspace.special or not workspace.monitor then return end
	local before = shown[workspace.monitor.name]
	shown[workspace.monitor.name] = workspace.id
	if before == workspace.id or workspace.windows == 0 or workspace.has_fullscreen or not wanted() then return end

	local side = (before and workspace.id < before) and "right" or "left"
	local key = workspace.id .. side
	flights = flights + 1
	local mine = flights
	hl.config({ decoration = { wobble = gust } })
	hl.animation({ leaf = "windowsMove", enabled = false }) -- put them aside unseen
	if away[key] then
		away[key]:set_enabled(true)
	else
		local gaps = { top = BELOW, right = 3, bottom = 3, left = 3 }
		gaps[side] = ASIDE
		away[key] = hl.workspace_rule({ workspace = tostring(workspace.id), gaps_out = gaps })
	end
	hl.exec_scheduled_prop_refresh_immediately()
	hl.timer(function()
		hl.animation({ leaf = "windowsMove", enabled = true, speed = 5, spring = "glide" })
		away[key]:set_enabled(false)
		hl.exec_scheduled_prop_refresh_immediately()
	end, { timeout = 1, type = "oneshot" })
	hl.timer(function()
		if mine == flights then hl.config({ decoration = { wobble = silk } }) end
	end, { timeout = 600, type = "oneshot" })
	flare(0.8, 150)
end))
