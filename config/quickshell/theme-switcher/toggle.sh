#!/usr/bin/env bash
# Close the switcher if it is open (with its animation), otherwise open it.
ui="$HOME/.config/quickshell/theme-switcher/shell.qml"
qs -p "$ui" ipc call switcher close >/dev/null 2>&1 || exec qs -p "$ui"
