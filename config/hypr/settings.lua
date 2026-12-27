-- What you choose in the Settings app (Super + I). It writes settings.json next to this file, one choice
-- per line; this applies them at the very end, so they win over every other file. Delete a line to go back.
local M = {}
local home = os.getenv("HOME")

-- ---- Your choices ----
local chosen = {}
local file = io.open(home .. "/.config/hypr/settings.json")
if file then
	for line in file:lines() do
		local key, value = line:match('^%s*"(.-)":%s*(.-),?%s*$')
		if key then
			local text = value:match('^"(.*)"$')
			if text then
				chosen[key] = text:gsub("\\(.)", "%1")
			elseif value == "true" or value == "false" then
				chosen[key] = value == "true"
			else
				chosen[key] = tonumber(value)
			end
		end
	end
	file:close()
end

function M.get(key, first)
	if chosen[key] == nil then return first end
	return chosen[key]
end

-- ---- Hyprland's own options that the app can change ----
local options = {
	"general.gaps_in", "general.gaps_out", "general.border_size", "general.layout", "general.snap.enabled",
	"decoration.rounding", "decoration.active_opacity", "decoration.inactive_opacity", "decoration.dim_strength",
	"decoration.blur.enabled", "decoration.blur.size", "decoration.shadow.enabled",
	"animations.enabled",
	"input.kb_layout", "input.kb_variant", "input.kb_options", "input.repeat_rate", "input.repeat_delay", "input.numlock_by_default",
	"input.sensitivity", "input.accel_profile", "input.scroll_factor", "input.natural_scroll", "input.left_handed", "input.follow_mouse",
	"input.touchpad.natural_scroll", "input.touchpad.tap_to_click", "input.touchpad.disable_while_typing", "input.touchpad.scroll_factor",
	"cursor.inactive_timeout", "cursor.hide_on_key_press",
}
local known, first = {}, {}
for _, key in ipairs(options) do known[key] = true end

local function put(key, value)
	local config = value
	for part in key:gmatch("[^.]+$") do config = { [part] = config } end
	local above = key:match("^(.*)%.[^.]+$")
	while above do
		config = { [above:match("[^.]+$")] = config }
		above = above:match("^(.*)%.[^.]+$")
	end
	hl.config(config)
end

local function apply(key, value)
	put(key, value)
	if key == "decoration.dim_strength" then
		put("decoration.dim_inactive", value > 0)
	elseif key == "decoration.rounding" then -- a power of 1 cuts corners off straight; 2 makes them round
		put("decoration.rounding_power", value == first[key] and M.power or 2)
	elseif key == "decoration.blur.size" then -- wide blur needs more rounds to stay smooth
		put("decoration.blur.passes", value == first[key] and M.passes or value <= 4 and 1 or value <= 8 and 2 or 3)
	end
end

-- ---- Screens: found by what they are, not by the socket they are in ----
-- "mode|position|scale|turn|on"; a screen that doesn't say what it is goes by its socket, as "socket DP-1"
local function screen(name, value)
	local mode, position, scale, turn, on = value:match("^(.-)|(.-)|(.-)|(.-)|(.-)$")
	if not mode then return end
	local output = name:match("^socket (.+)$") or "desc:" .. name
	if on == "off" then
		-- Never the only one: with the other screen unplugged this one comes on, whatever you chose
		local other = false
		for _, m in ipairs(hl.get_monitors()) do
			if m.description ~= name and "socket " .. m.name ~= name and not m.name:find("^HEADLESS") and not m.name:find("^FALLBACK") then other = true end
		end
		return hl.monitor({ output = output, disabled = other, mode = mode, position = position, scale = tonumber(scale) or "auto", transform = tonumber(turn) or 0 })
	end
	hl.monitor({
		output = output, disabled = false, mode = mode, position = position,
		scale = tonumber(scale) or "auto", transform = tonumber(turn) or 0,
	})
end

-- ---- Changing something now, without a reload. The app calls this; nil puts the original back ----
function M.set(key, value)
	chosen[key] = value
	if known[key] then
		if value == nil then value = first[key] end
		apply(key, value)
	elseif key:find("^motion%.") then
		require("motion").tune()
	elseif key:find("^screen ") and value then
		screen(key:sub(8), value)
	elseif key:find("^cursor%.") then
		M.cursor()
	end
end

function M.cursor()
	local theme, size = M.get("cursor.theme", first["cursor.theme"]), math.floor(M.get("cursor.size", first["cursor.size"]))
	hl.env("XCURSOR_THEME", theme)
	hl.env("HYPRCURSOR_THEME", theme)
	hl.env("XCURSOR_SIZE", tostring(size))
	hl.env("HYPRCURSOR_SIZE", tostring(size))
	hl.exec_cmd("hyprctl setcursor '" .. theme:gsub("'", "") .. "' " .. size)
end

-- A new screen setting is only on trial: if nobody says it is fine, everything goes back
local trial = 0
function M.try(seconds, changes)
	trial = trial + 1
	local mine = trial
	for name, value in pairs(changes) do pcall(screen, name, value) end
	hl.timer(function()
		if mine == trial then hl.exec_cmd("hyprctl reload") end
	end, { timeout = seconds * 1000, type = "oneshot" })
end
function M.keep() trial = trial + 1 end

-- ---- At the very end of hyprland.lua ----
function M.finish()
	local folder, instance = os.getenv("XDG_RUNTIME_DIR"), os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
	local out = folder and instance and io.open(folder .. "/hypr/" .. instance .. "/settings.json", "w")
	M.passes, M.power = hl.get_config("decoration.blur.passes"), hl.get_config("decoration.rounding_power")
	local lines = {}
	first["cursor.theme"], first["cursor.size"] = os.getenv("XCURSOR_THEME") or "default", tonumber(os.getenv("XCURSOR_SIZE")) or 24
	for _, key in ipairs({ "cursor.theme", "cursor.size", table.unpack(options) }) do
		local fine, value = true, first[key]
		if value == nil then fine, value = pcall(hl.get_config, key) end
		if fine and value ~= nil then
			if type(value) == "table" then value = value.top end -- gaps: the same on every side
			if key == "decoration.dim_strength" and not hl.get_config("decoration.dim_inactive") then value = 0 end
			first[key] = value
			local text = type(value) == "string" and '"' .. value:gsub('[\\"]', "\\%0") .. '"'
				or type(value) == "number" and (string.format("%.4f", value):gsub("0+$", ""):gsub("%.$", ""))
				or tostring(value)
			lines[#lines + 1] = '"' .. key .. '": ' .. text
		end
	end
	if out then
		out:write("{\n", table.concat(lines, ",\n"), "\n}\n")
		out:close()
	end
	-- One bad line must never spoil the rest
	for key, value in pairs(chosen) do
		if known[key] and type(value) == type(first[key]) then pcall(apply, key, value) end
		if key:find("^screen ") then pcall(screen, key:sub(8), value) end
	end
	-- Plugged in or out: look again at the ones you turned off
	local function again()
		for key, value in pairs(chosen) do
			if key:find("^screen ") and value:find("|off$") then pcall(screen, key:sub(8), value) end
		end
	end
	for _, event in ipairs({ "monitor.added", "monitor.removed" }) do
		hl.on(event, function() hl.timer(again, { timeout = 200, type = "oneshot" }) end)
	end
	if chosen["cursor.theme"] or chosen["cursor.size"] then pcall(M.cursor) end
end

return M
