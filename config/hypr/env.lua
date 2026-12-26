-- Environment variables for everything started from Hyprland.
-- HyprMod can change the cursor; its choice in hyprland-gui.lua wins.

hl.env("XCURSOR_THEME", "Bibata-Modern-Ice")
hl.env("XCURSOR_SIZE", "16")
hl.env("HYPRCURSOR_THEME", "Bibata-Modern-Ice")
hl.env("HYPRCURSOR_SIZE", "16")

hl.env("XDG_DATA_DIRS", "/var/lib/flatpak/exports/share:/usr/local/share:/usr/share")

-- Lets open KDE apps follow the theme switcher
hl.env("QT_PLUGIN_PATH", os.getenv("HOME") .. "/.local/lib/qt6/plugins")
hl.env("QT_QPA_GENERIC_PLUGINS", "wallpaper")
