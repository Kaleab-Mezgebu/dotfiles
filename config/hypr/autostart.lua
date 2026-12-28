-- Started once, at login. Panels start their own background part in panels.lua.
-- The idle steps, password prompt and battery warning are systemd user services instead,
-- so they come back by themselves after a crash.
hl.on("hyprland.start", function()
	hl.exec_cmd("waybar")
	hl.exec_cmd("awww-daemon")
	hl.exec_cmd("~/.config/theme/first-wallpaper.sh") -- only for screens without a wallpaper yet
	hl.exec_cmd("qs -n -p ~/.config/quickshell/osd/shell.qml") -- volume and brightness display
	-- These two need: sudo pacman -S cliphist hyprsunset
	hl.exec_cmd("command -v cliphist && wl-paste --watch ~/.config/hypr/scripts/clipboard-store.sh") -- clipboard history
	hl.exec_cmd("~/.config/quickshell/settings/helper.py night") -- night light
	hl.exec_cmd("~/.config/quickshell/settings/helper.py morning") -- a new theme every day, if you chose that
end)

-- A newly plugged in monitor gets the wallpaper too
hl.on("monitor.added", function()
	hl.exec_cmd("~/.config/theme/first-wallpaper.sh")
end)
