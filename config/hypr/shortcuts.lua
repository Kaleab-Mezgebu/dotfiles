-- Lets you change every shortcut in the shortcut panel (Super + /), without touching these files.
-- The panel writes your changes to shortcuts.conf, one per line, with tabs in between:
--   keys  Terminal  SUPER + T                       other keys for a shortcut
--   off   Browser                                   no keys
--   new   Firefox   SUPER + B    gtk-launch firefox   one of your own
-- Nothing else needs to know: hl.bind() below looks up the keys. A shortcut is found by its description.
local M = {}
local panel = "Shortcuts" -- opens the panel itself, so it can't be turned off

local changed, own = {}, {}
-- Shortcuts that got a new name: changes made under the old one still count
local renamed = { Movies = "Films", Wallpapers = "Quick wallpapers" }
local file = io.open(os.getenv("HOME") .. "/.config/hypr/shortcuts.conf")
if file then
	for line in file:lines() do
		local part = {}
		for text in (line .. "\t"):gmatch("([^\t]*)\t") do
			part[#part + 1] = text
		end
		if part[1] ~= "new" then part[2] = renamed[part[2]] or part[2] end
		if part[1] == "keys" and part[3] and part[3] ~= "" then
			changed[part[2]] = part[3]
		elseif part[1] == "off" and part[2] and part[2] ~= panel then
			changed[part[2]] = false
		elseif part[1] == "new" and part[4] and part[4] ~= "" then
			own[#own + 1] = { name = part[2], keys = part[3], command = part[4] }
		end
	end
	file:close()
end

local list, known, section = {}, {}, "Other"
local bind = hl.bind

local function add(kind, name, default, keys, command, problem)
	list[#list + 1] = { kind, section, name, default, keys, command or "", problem and "problem" or "" }
end

-- The shortcuts after this belong together in the panel
function M.section(name)
	section = name
end

-- While the panel waits for new keys, the old ones do nothing. Should it ever stop halfway, Esc ends this too
local inside = false
local submap = hl.define_submap
function hl.define_submap(...) -- shortcuts in a mode of your own are left alone
	inside = true
	submap(...)
	inside = false
end
hl.define_submap("shortcut-recording", function()
	bind("escape", hl.dsp.submap("reset"), { non_consuming = true })
end)

function hl.bind(keys, action, options)
	if inside then return bind(keys, action, options) end
	local settings = {}
	for name, value in pairs(options or {}) do
		settings[name] = value
	end
	local name = settings.description
	if not name or name == "" or tostring(keys):find("mouse") then
		add("fixed", name or "", keys, keys)
		return bind(keys, action, options)
	end

	-- What happens when the key is let go belongs to the shortcut of the same name
	local first = known[name]
	if settings.release and first and first.default == keys then
		settings.description = nil
		local made = bind(first.keys, action, settings)
		if first.off then made:set_enabled(false) end
		return made
	end

	local id, copy = name, 1
	while known[id] do -- the same thing on a second key
		copy = copy + 1
		id = name .. " #" .. copy
	end
	local this = { default = keys, keys = keys, off = changed[id] == false }
	known[id] = this

	local made, problem
	if changed[id] then
		local fine, result = pcall(bind, changed[id], action, settings)
		if fine and result then
			made, this.keys = result, changed[id]
		else
			problem = true -- not a key Hyprland knows, so keep the original
		end
	end
	made = made or bind(keys, action, settings)
	if this.off then made:set_enabled(false) end
	add("keys", id, keys, this.off and "" or this.keys, nil, problem)
	return made
end

-- At the very end: your own shortcuts, and the list for the panel
function M.finish()
	section = "Your own"
	for _, new in ipairs(own) do
		local problem
		if new.keys ~= "" then
			local fine, made = pcall(bind, new.keys, hl.dsp.exec_cmd(new.command), { description = new.name })
			problem = not (fine and made)
		end
		add("new", new.name, "", problem and "" or new.keys, new.command, problem)
	end

	local folder, instance = os.getenv("XDG_RUNTIME_DIR"), os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
	local out = folder and instance and io.open(folder .. "/hypr/" .. instance .. "/shortcuts", "w")
	if out then
		for _, line in ipairs(list) do
			out:write(table.concat(line, "\t"), "\n")
		end
		out:close()
	end
end

return M
