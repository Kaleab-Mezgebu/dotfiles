-- Borders, gaps, shadows, blur and layouts. Border colours come from the theme (theme-colors.lua).

hl.config({
	general = {
		gaps_in = 2,
		gaps_out = 4,

		border_size = 1,

		col = {
			active_border = "rgba(186, 187, 241, 0.9)",
			inactive_border = "rgba(186, 218, 241, 0.5)",
		},

		-- Set to true to enable resizing windows by clicking and dragging on borders and gaps
		resize_on_border = true,

		-- Please see https://wiki.hypr.land/Configuring/Advanced-and-Cool/Tearing/ before you turn this on
		allow_tearing = false,

		layout = "dwindle",
	},

	decoration = {
		rounding = 0,
		rounding_power = 1,

		-- Change transparency of focused and unfocused windows
		active_opacity = 1.0,
		inactive_opacity = 1.0,

		shadow = {
			enabled = true,
			range = 4,
			render_power = 3,
			color = 0xee1a1a1a,
		},

		blur = {
			enabled = true,
			size = 3,
			passes = 1,
			vibrancy = 0.1696,
		},
	},
	animations = {
		enabled = true,
	},
})

-- Basic animations; motion.lua replaces the window, panel and workspace ones
hl.curve("default", { type = "bezier", points = { { 0.12, 0.92 }, { 0.08, 1.0 } } })
hl.curve("wind", { type = "bezier", points = { { 0.12, 0.92 }, { 0.08, 1.0 } } })
hl.curve("overshot", { type = "bezier", points = { { 0.18, 0.95 }, { 0.22, 1.03 } } })
hl.curve("linear", { type = "bezier", points = { { 1, 1 }, { 1, 1 } } })

hl.animation({ leaf = "windows", enabled = true, speed = 5, bezier = "wind", style = "popin 60%" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 4, bezier = "overshot", style = "popin 60%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 4, bezier = "overshot", style = "popin 60%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 4, bezier = "overshot", style = "slide" })
hl.animation({ leaf = "layers", enabled = true, speed = 4, bezier = "default", style = "popin" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 7, bezier = "default" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 7, bezier = "default" })
hl.animation({ leaf = "fadeSwitch", enabled = true, speed = 7, bezier = "default" })
hl.animation({ leaf = "fadeShadow", enabled = true, speed = 7, bezier = "default" })
hl.animation({ leaf = "fadeDim", enabled = true, speed = 7, bezier = "default" })
hl.animation({ leaf = "fadeLayers", enabled = true, speed = 7, bezier = "default" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 5, bezier = "overshot", style = "slide" })
hl.animation({
	leaf = "specialWorkspace",
	enabled = true,
	speed = 5,
	bezier = "overshot",
	style = "slidefadevert 100%",
})
hl.animation({ leaf = "border", enabled = true, speed = 1, bezier = "linear" })

-- Layouts
hl.config({
	dwindle = {
		preserve_split = true, -- You probably want this
	},
})

hl.config({
	master = {
		new_status = "master",
	},
})

hl.config({
	scrolling = {
		fullscreen_on_one_column = true,
	},
})

-- Tabs of grouped windows; their colours come from the theme too
hl.config({
	group = {
		groupbar = {
			font_family = "Outfit",
			font_size = 10,
			height = 16,
			indicator_height = 2,
		},
	},
})

hl.config({
	misc = {
		disable_hyprland_logo = true, -- plain background until the wallpaper is up
		force_default_wallpaper = 0,
		-- If the lock screen ever crashes, a new one may take its place (see quickshell/lock/lock.sh)
		allow_session_lock_restore = true,
		-- A dark screen always wakes up
		key_press_enables_dpms = true,
		mouse_move_enables_dpms = true,
	},
})

-- No window about what is new after every Hyprland update
hl.config({ ecosystem = { no_update_news = true } })
