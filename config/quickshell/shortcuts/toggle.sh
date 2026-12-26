#!/usr/bin/env bash
# Close the shortcut panel if it is open (with its animation), otherwise open it.
ui="$HOME/.config/quickshell/shortcuts/shell.qml"
qs -p "$ui" ipc call shortcuts close >/dev/null 2>&1 && exit
qs -n -p "$ui"
# Whatever happened to the panel: all shortcuts work again
hyprctl dispatch 'hl.dsp.submap("reset")' >/dev/null
