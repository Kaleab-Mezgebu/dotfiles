#!/usr/bin/env bash
# Close the overview if it is open (with its animation), otherwise open it.
ui="$HOME/.config/quickshell/overview/shell.qml"
qs -p "$ui" ipc call overview close >/dev/null 2>&1 || exec qs -n -p "$ui"
