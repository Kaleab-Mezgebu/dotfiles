-- How certain windows open.

hl.window_rule({
	-- Ignore maximize requests from all apps. You'll probably like this.
	name = "suppress-maximize-events",
	match = { class = ".*" },

	suppress_event = "maximize",
})

hl.window_rule({
	-- Fix some dragging issues with XWayland
	name = "fix-xwayland-drags",
	match = {
		class = "^$",
		title = "^$",
		xwayland = true,
		float = true,
		fullscreen = false,
		pin = false,
	},

	no_focus = true,
})

-- Hyprland-run windowrule
hl.window_rule({
	name = "move-hyprland-run",
	match = { class = "hyprland-run" },

	move = "20 monitor_h-120",
	float = true,
})

-- File pickers and small settings windows float in the middle
hl.window_rule({
	name = "dialogs",
	match = { class = "(xdg-desktop-portal-gtk|org\\.kde\\.polkit-kde-authentication-agent-1|org\\.pulseaudio\\.pavucontrol|nm-connection-editor)" },
	float = true,
	center = true,
})
hl.window_rule({
	name = "file-dialogs",
	match = { title = "(Open|Save|Select|Choose)( a)?( File| Files| Folder| As| Image)(\\.\\.\\.|…)?" },
	float = true,
	center = true,
})

-- The file picker remembers its size from the largest screen, and then its buttons would be off a smaller one
hl.window_rule({
	name = "portal-fits-screen",
	match = { class = "xdg-desktop-portal-gtk" },
	max_size = "(monitor_w*0.9) (monitor_h*0.86)",
})
hl.window_rule({
	name = "file-picker-size",
	match = { class = "xdg-desktop-portal-gtk", title = ".*(Open|Save|Select|Choose|Upload|File|Folder|Image).*" },
	size = "min(monitor_w*0.8,1080) min(monitor_h*0.8,700)",
	center = true,
})

-- Picture-in-picture stays in the corner, on every workspace
hl.window_rule({
	name = "picture-in-picture",
	match = { title = "[Pp]icture[- ]in[- ][Pp]icture" },
	float = true,
	pin = true,
	keep_aspect_ratio = true,
	size = "(monitor_w*0.28) (monitor_w*0.1575)",
	move = "(monitor_w*0.98-window_w) (monitor_h*0.97-window_h)",
})

-- Nothing dims, locks or sleeps while something is fullscreen
hl.window_rule({ name = "fullscreen-awake", match = { class = ".*" }, idle_inhibit = "fullscreen" })

-- The Settings app: a window of its own, not a tile, so you see the desktop change around it
hl.window_rule({
	name = "settings-app",
	match = { class = "^desktop-settings$" },
	float = true,
	center = true,
	size = "min(monitor_w*0.94,980) min(monitor_h*0.88,680)",
	rounding = 18,
	rounding_power = 2,
	border_size = 0,
})
-- Its small window that shows how windows open
hl.window_rule({ name = "settings-motion", match = { class = "^desktop-settings$", title = "^Settings: motion$" }, size = "420 270", rounding = 14, border_size = 1 })
