-- Shortcuts. Super + / shows them all and changes them; every one needs a description to appear there.
-- The keys here are the ones you start with: changes are kept in shortcuts.conf, see shortcuts.lua.
-- Panels made with Quickshell have theirs in panels.lua.
local shortcuts = require("shortcuts")
local settings = require("settings")
local mainMod = "SUPER"
local menu = "rofi -show drun"
-- The one chosen as default
local browser = [[b=$(xdg-settings get default-web-browser); if [ -n "$b" ]; then gtk-launch "$b"
	else notify-send "There is no browser yet" "For example: sudo pacman -S firefox"; fi]]

shortcuts.section("Apps and panels")
hl.bind(mainMod .. " + RETURN", function()
	hl.exec_cmd(settings.get("apps.terminal", "kitty"))
end, { description = "Terminal" })
hl.bind(mainMod .. " + M", hl.dsp.exec_cmd("~/.config/quickshell/control/toggle.sh"), { description = "Control panel" })
hl.bind(mainMod .. " + E", function()
	hl.exec_cmd(settings.get("apps.files", "dolphin"))
end, { description = "Files" })
hl.bind(mainMod .. " + D", hl.dsp.exec_cmd(menu), { description = "Apps" })
hl.bind(mainMod .. " + V", hl.dsp.exec_cmd(browser), { description = "Browser" })
hl.bind(mainMod .. " + T", hl.dsp.exec_cmd("~/.config/quickshell/wallpapers/toggle.sh"), { description = "Quick wallpapers" })

shortcuts.section("Windows")
hl.bind(mainMod .. " + C", hl.dsp.window.close(), { description = "Close window" })
-- Hyprland floats a tiled window at the size of its tile, partly off the screen. The first time, make it
-- a comfortable one in the middle; after that it comes back the way you left it.
local floated = {}
hl.bind(mainMod .. " + Q", function()
	local window = hl.get_active_window()
	if not window then return end
	local again = window.floating or floated[window.address]
	floated[window.address] = true
	hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
	local screen = window.monitor
	if again or not screen then return end
	local wide, high = screen.width / screen.scale, screen.height / screen.scale
	if screen.transform % 2 == 1 then wide, high = high, wide end
	hl.dispatch(hl.dsp.window.resize({ x = math.floor(wide * 0.62), y = math.floor(high * 0.7) }))
	hl.dispatch(hl.dsp.window.center())
end, { description = "Float or tile the window" })
hl.bind(mainMod .. " + P", hl.dsp.window.pseudo(), { description = "Pseudo-tile the window" })
hl.bind(mainMod .. " + J", hl.dsp.layout("togglesplit"), { description = "Turn the split" }) -- dwindle only

-- Move focus with mainMod + arrow keys
hl.bind(mainMod .. " + left", hl.dsp.focus({ direction = "left" }), { description = "Focus left" })
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }), { description = "Focus right" })
hl.bind(mainMod .. " + up", hl.dsp.focus({ direction = "up" }), { description = "Focus up" })
hl.bind(mainMod .. " + down", hl.dsp.focus({ direction = "down" }), { description = "Focus down" })

shortcuts.section("Workspaces")
-- Switch workspaces with mainMod + [0-9]
-- Move active window to a workspace with mainMod + SHIFT + [0-9]
for i = 1, 10 do
	local key = i % 10 -- 10 maps to key 0
	hl.bind(mainMod .. " + " .. key, hl.dsp.focus({ workspace = i }), { description = "Workspace " .. i })
end
for i = 1, 10 do
	local key = i % 10
	hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }), { description = "Move window to workspace " .. i })
end

-- Scratchpad
hl.bind(mainMod .. " + S", hl.dsp.workspace.toggle_special("magic"), { description = "Scratchpad" })
hl.bind(mainMod .. " + SHIFT + M", hl.dsp.window.move({ workspace = "special:magic" }), { description = "Move window to the scratchpad" })

-- Scroll through existing workspaces with mainMod + scroll
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }), { description = "Next workspace" })
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }), { description = "Previous workspace" })

shortcuts.section("Windows")
-- Move/resize windows with mainMod + LMB/RMB and dragging
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true, description = "Move window with the mouse" })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Resize window with the mouse" })

shortcuts.section("Sound and light")
-- Laptop multimedia keys for volume and LCD brightness
-- A tap moves by `tap` percent; holding the key glides by `hold` percent, 25 times a second.
-- `step` is what the Settings app calls it
local function level(name, key, step, tap, hold, command)
	local held = false
	hl.bind(key, function()
		hl.exec_cmd(string.format(command, math.floor(settings.get(step, tap) * (held and hold / tap or 1) + 0.5)))
		held = true
	end, { locked = true, repeating = true, description = name })
	hl.bind(key, function()
		held = false
	end, { locked = true, release = true, description = name })
end
level("Louder", "XF86AudioRaiseVolume", "keys.volume", 2, 1, "wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ %d%%+")
level("Quieter", "XF86AudioLowerVolume", "keys.volume", 2, 1, "wpctl set-volume @DEFAULT_AUDIO_SINK@ %d%%-")
-- -e2: curved like the sound scale, so every step looks equally big; -n1200: never too dark to read
level("Brighter screen", "XF86MonBrightnessUp", "keys.light", 4, 3, "brightnessctl -q -e2 set %d%%+")
level("Darker screen", "XF86MonBrightnessDown", "keys.light", 4, 3, "brightnessctl -q -e2 -n1200 set %d%%-")
hl.bind(
	"XF86AudioMute",
	hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),
	{ locked = true, description = "Sound on or off" }
)
hl.bind(
	"XF86AudioMicMute",
	hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),
	{ locked = true, description = "Microphone on or off" }
)

-- Requires playerctl
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true, description = "Next song" })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true, description = "Play or pause" })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true, description = "Play or pause" })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true, description = "Previous song" })

-- Everything below was added with the helper scripts in scripts/
local scripts = "~/.config/hypr/scripts/"

local function bind(keys, what, action, options)
	options = options or {}
	options.description = what
	hl.bind(keys, action, options)
end

-- System
shortcuts.section("System")
bind(mainMod .. " + L", "Lock the screen", hl.dsp.exec_cmd("~/.config/quickshell/lock/lock.sh"))
bind(mainMod .. " + SHIFT + L", "Log out", hl.dsp.exec_cmd(scripts .. "logout.sh"))
bind(mainMod .. " + I", "Settings", hl.dsp.exec_cmd("~/.config/quickshell/settings/toggle.sh"))
bind(mainMod .. " + slash", "Shortcuts", hl.dsp.exec_cmd("~/.config/quickshell/shortcuts/toggle.sh"))
bind(mainMod .. " + SHIFT + V", "Clipboard history", hl.dsp.exec_cmd(scripts .. "clipboard.sh"))
bind(mainMod .. " + period", "Emojis", hl.dsp.exec_cmd(scripts .. "emoji.sh"))
bind(mainMod .. " + SHIFT + C", "Pick a colour from the screen", hl.dsp.exec_cmd("hyprpicker -a"))

-- Screenshots, text and films
bind("Print", "Screenshot of an area", hl.dsp.exec_cmd(scripts .. "screenshot.sh area"))
bind(mainMod .. " + SHIFT + S", "Screenshot of an area", hl.dsp.exec_cmd(scripts .. "screenshot.sh area"))
bind("SHIFT + Print", "Screenshot of the whole screen", hl.dsp.exec_cmd(scripts .. "screenshot.sh screen"))

bind(mainMod .. " + SHIFT + T", "Copy text from the screen", hl.dsp.exec_cmd(scripts .. "copy-text.sh"))
bind(mainMod .. " + SHIFT + R", "Film an area, or stop", hl.dsp.exec_cmd(scripts .. "record.sh area"))
bind(mainMod .. " + CTRL + R", "Film the whole screen, or stop", hl.dsp.exec_cmd(scripts .. "record.sh screen"))

-- Windows
shortcuts.section("Windows")
bind(mainMod .. " + SHIFT + F", "Fullscreen", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }))
bind(mainMod .. " + CTRL + F", "Maximize, keeping the bar", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))
bind("ALT + Tab", "Next window", function()
	hl.dispatch(hl.dsp.window.cycle_next())
	hl.dispatch(hl.dsp.window.bring_to_top())
end)
bind(mainMod .. " + G", "Group windows as tabs", hl.dsp.group.toggle())
bind(mainMod .. " + Tab", "Next tab in the group", hl.dsp.group.next())
bind(mainMod .. " + SHIFT + Tab", "Previous tab in the group", hl.dsp.group.prev())

local step = 60
for _, move in ipairs({ { "left", -step, 0 }, { "right", step, 0 }, { "up", 0, -step }, { "down", 0, step } }) do
	local direction = move[1]
	bind(mainMod .. " + SHIFT + " .. direction, "Move window " .. direction, hl.dsp.window.move({ direction = direction }))
	bind(
		mainMod .. " + CTRL + " .. direction,
		"Resize window " .. direction,
		hl.dsp.window.resize({ x = move[2], y = move[3], relative = true }),
		{ repeating = true }
	)
end

-- Small apps: start
shortcuts.section("Apps and panels")
bind(mainMod .. " + K", "Calculator", hl.dsp.exec_cmd("~/.config/quickshell/apps/open.sh calculator"))
hl.bind("XF86Calculator", hl.dsp.exec_cmd("~/.config/quickshell/apps/open.sh calculator"), { description = "Calculator key" })
bind(mainMod .. " + SHIFT + N", "Write a note", hl.dsp.exec_cmd("~/.config/quickshell/apps/open.sh notes new"))
-- Small apps: end
