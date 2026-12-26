-- Shortcuts. Super + / shows them all; every one needs a description to appear there.
-- Panels made with Quickshell have theirs in panels.lua.
local mainMod = "SUPER"
local terminal = "kitty"
local fileManager = "dolphin"
local menu = "rofi -show drun"
local browser = 'gtk-launch "$(xdg-settings get default-web-browser)"' -- the one chosen as default

hl.bind(mainMod .. " + RETURN", hl.dsp.exec_cmd(terminal), { description = "Terminal" })
hl.bind(mainMod .. " + C", hl.dsp.window.close(), { description = "Close window" })
hl.bind(mainMod .. " + M", hl.dsp.exec_cmd("~/.config/quickshell/control/toggle.sh"), { description = "Control panel" })
hl.bind(
	mainMod .. " + SHIFT + L",
	hl.dsp.exec_cmd("~/.config/hypr/scripts/logout.sh"),
	{ description = "Log out" }
)
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(fileManager), { description = "Files" })
hl.bind(mainMod .. " + Q", hl.dsp.window.float({ action = "toggle" }), { description = "Float or tile the window" })
hl.bind(mainMod .. " + D", hl.dsp.exec_cmd(menu), { description = "Apps" })
hl.bind(mainMod .. " + V", hl.dsp.exec_cmd(browser), { description = "Browser" })
hl.bind(mainMod .. " + P", hl.dsp.window.pseudo(), { description = "Pseudo-tile the window" })
hl.bind(mainMod .. " + J", hl.dsp.layout("togglesplit"), { description = "Turn the split" }) -- dwindle only
hl.bind(mainMod .. " + T", hl.dsp.exec_cmd("~/.config/quickshell/wallpapers/toggle.sh"), { description = "Wallpapers" })

-- Move focus with mainMod + arrow keys
hl.bind(mainMod .. " + left", hl.dsp.focus({ direction = "left" }), { description = "Focus left" })
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }), { description = "Focus right" })
hl.bind(mainMod .. " + up", hl.dsp.focus({ direction = "up" }), { description = "Focus up" })
hl.bind(mainMod .. " + down", hl.dsp.focus({ direction = "down" }), { description = "Focus down" })

-- Switch workspaces with mainMod + [0-9]
-- Move active window to a workspace with mainMod + SHIFT + [0-9]
for i = 1, 10 do
	local key = i % 10 -- 10 maps to key 0
	hl.bind(mainMod .. " + " .. key, hl.dsp.focus({ workspace = i }), { description = "Workspace " .. i })
	hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }), { description = "Move window to workspace " .. i })
end

-- Scratchpad
hl.bind(mainMod .. " + S", hl.dsp.workspace.toggle_special("magic"), { description = "Scratchpad" })
hl.bind(mainMod .. " + SHIFT + M", hl.dsp.window.move({ workspace = "special:magic" }), { description = "Move window to the scratchpad" })

-- Scroll through existing workspaces with mainMod + scroll
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }))

-- Move/resize windows with mainMod + LMB/RMB and dragging
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Laptop multimedia keys for volume and LCD brightness
-- A tap moves by `tap` percent; holding the key glides by `hold` percent, 25 times a second
local function level(key, tap, hold, command)
	local held = false
	hl.bind(key, function()
		hl.exec_cmd(string.format(command, held and hold or tap))
		held = true
	end, { locked = true, repeating = true })
	hl.bind(key, function()
		held = false
	end, { locked = true, release = true })
end
level("XF86AudioRaiseVolume", 2, 1, "wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ %d%%+")
level("XF86AudioLowerVolume", 2, 1, "wpctl set-volume @DEFAULT_AUDIO_SINK@ %d%%-")
-- -e2: curved like the sound scale, so every step looks equally big; -n1200: never too dark to read
level("XF86MonBrightnessUp", 4, 3, "brightnessctl -q -e2 set %d%%+")
level("XF86MonBrightnessDown", 4, 3, "brightnessctl -q -e2 -n1200 set %d%%-")
hl.bind(
	"XF86AudioMute",
	hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),
	{ locked = true, repeating = true }
)
hl.bind(
	"XF86AudioMicMute",
	hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),
	{ locked = true, repeating = true }
)

-- Requires playerctl
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true })

-- Everything below was added with the helper scripts in scripts/
local scripts = "~/.config/hypr/scripts/"

local function bind(keys, what, action, options)
	options = options or {}
	options.description = what
	hl.bind(keys, action, options)
end

-- System
bind(mainMod .. " + L", "Lock the screen", hl.dsp.exec_cmd("~/.config/quickshell/lock/lock.sh"))
bind(mainMod .. " + slash", "Show all shortcuts", hl.dsp.exec_cmd(scripts .. "shortcuts.sh"))
bind(mainMod .. " + SHIFT + V", "Clipboard history", hl.dsp.exec_cmd(scripts .. "clipboard.sh"))
bind(mainMod .. " + SHIFT + C", "Pick a colour from the screen", hl.dsp.exec_cmd("hyprpicker -a"))

-- Screenshots
bind("Print", "Screenshot of an area", hl.dsp.exec_cmd(scripts .. "screenshot.sh area"))
bind(mainMod .. " + SHIFT + S", "Screenshot of an area", hl.dsp.exec_cmd(scripts .. "screenshot.sh area"))
bind("SHIFT + Print", "Screenshot of the whole screen", hl.dsp.exec_cmd(scripts .. "screenshot.sh screen"))

-- Windows
bind(mainMod .. " + SHIFT + F", "Fullscreen", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }))
bind(mainMod .. " + CTRL + F", "Maximize, keeping the bar", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))
bind("ALT + Tab", "Next window", function()
	hl.dispatch(hl.dsp.window.cycle_next())
	hl.dispatch(hl.dsp.window.bring_to_top())
end)
bind(mainMod .. " + G", "Group windows as tabs", hl.dsp.group.toggle())
bind(mainMod .. " + Tab", "Next tab in the group", hl.dsp.group.next())

local step = 60
for direction, size in pairs({ left = { -step, 0 }, right = { step, 0 }, up = { 0, -step }, down = { 0, step } }) do
	bind(mainMod .. " + SHIFT + " .. direction, "Move window " .. direction, hl.dsp.window.move({ direction = direction }))
	bind(
		mainMod .. " + CTRL + " .. direction,
		"Resize window " .. direction,
		hl.dsp.window.resize({ x = size[1], y = size[2], relative = true }),
		{ repeating = true }
	)
end
