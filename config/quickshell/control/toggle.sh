#!/usr/bin/env bash
# Close the control panel if it is open (with its animation), otherwise open it.
ui="$HOME/.config/quickshell/control/shell.qml"
qs -p "$ui" ipc call control close >/dev/null 2>&1 || exec qs -p "$ui"
