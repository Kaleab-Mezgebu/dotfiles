#!/usr/bin/env bash
# Open or close the clock panel. It only stays running while a timer is counting.
ui="$HOME/.config/quickshell/clock/shell.qml"
qs -p "$ui" ipc call clock toggle >/dev/null 2>&1 || exec qs -n -p "$ui"
