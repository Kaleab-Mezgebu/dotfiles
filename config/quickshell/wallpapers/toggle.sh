#!/usr/bin/env bash
# Close the wallpaper picker if it is open (with its animation), otherwise open it.
ui="$HOME/.config/quickshell/wallpapers/shell.qml"
qs -p "$ui" ipc call wallpapers close >/dev/null 2>&1 || exec qs -p "$ui"
