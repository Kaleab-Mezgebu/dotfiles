-- The Quickshell panels: their shortcuts, blur and background start.
local mainMod = "SUPER"
require("shortcuts").section("Apps and panels")

-- Theme switcher
hl.bind(mainMod .. " + W", hl.dsp.exec_cmd("~/.config/quickshell/theme-switcher/toggle.sh"), { description = "Themes" })
hl.layer_rule({
	name = "theme-switcher",
	match = { namespace = "^theme-switcher$" },
	no_anim = true, -- it has its own animations
	blur = true,
	ignore_alpha = 0.4, -- so the blur leaves with the backdrop
})

-- Overview: all workspaces and their windows
hl.bind(mainMod .. " + O", hl.dsp.exec_cmd("~/.config/quickshell/overview/toggle.sh"), { description = "Overview of all windows" })
hl.gesture({
	fingers = 3,
	direction = "up",
	action = function()
		hl.exec_cmd("~/.config/quickshell/overview/toggle.sh")
	end,
})
hl.layer_rule({
	name = "overview",
	match = { namespace = "^overview$" },
	no_anim = true, -- it has its own animations
})

-- Notifications: the pop-ups, and a list of what you missed
hl.bind(mainMod .. " + N", hl.dsp.exec_cmd("~/.config/quickshell/notifications/toggle.sh"), { description = "Notifications" })

-- Control panel, Wi-Fi, wallpapers, volume display, shortcuts, notifications
hl.layer_rule({
	name = "control-panel",
	match = { namespace = "^control-panel$" },
	no_anim = true, -- it has its own animations
	blur = true,
	ignore_alpha = 0.5, -- blur the panel, not its shadow
})

hl.layer_rule({
	name = "soft-panels",
	match = { namespace = "^(wifi-panel|wallpaper-picker|osd|shortcuts|notifications|notifications-panel|panel-shade|clipboard|emojis|log-out)$" },
	no_anim = true, -- they have their own animations
	blur = true,
	ignore_alpha = 0.5, -- blur the panel, not its shadow
})

-- Claude quick search
hl.bind(mainMod .. " + A", hl.dsp.exec_cmd("~/.config/quickshell/ask/toggle.sh"), { description = "Ask Claude" })
hl.on("hyprland.start", function()
	hl.exec_cmd("~/.config/quickshell/ask/toggle.sh load") -- ready in the background, so it opens at once
end)
hl.layer_rule({
	name = "claude-ask",
	match = { namespace = "^claude-ask$" },
	no_anim = true, -- it has its own animations
	blur = true,
	ignore_alpha = 0.5, -- blur the panel, not its shadow
})

-- Clock panel
hl.layer_rule({
	name = "clock-panel",
	match = { namespace = "^clock-panel$" },
	no_anim = true, -- it has its own animations
	blur = true,
	ignore_alpha = 0.5, -- blur the panel, not its shadow
})

-- Movies: where you stopped
hl.bind(mainMod .. " + F", hl.dsp.exec_cmd("~/.config/quickshell/movies/toggle.sh"), { description = "Films" })
hl.on("hyprland.start", function()
	hl.exec_cmd("~/.config/quickshell/movies/toggle.sh load") -- ready in the background, so it opens at once
end)
hl.layer_rule({
	name = "movies",
	match = { namespace = "^movies$" },
	no_anim = true, -- it has its own animations
	blur = true,
	ignore_alpha = 0.5, -- blur the panel, not its shadow
})

-- App launcher: its shadow is in the theme; the screen behind gets a little darker
hl.layer_rule({ name = "launcher", match = { namespace = "^rofi$" }, dim_around = true })

-- Choosing a part of the screen: gone at once, or its veil would still be in the screenshot
hl.layer_rule({ name = "selection", match = { namespace = "^selection$" }, no_anim = true })
