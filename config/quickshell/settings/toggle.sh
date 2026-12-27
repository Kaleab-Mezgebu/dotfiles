#!/usr/bin/env bash
# The Settings app (Super + I). "toggle.sh screens" opens it at a page; the names are in catalog.js.
ui="$HOME/.config/quickshell/settings/shell.qml"
if [ -n "$1" ]; then qs -p "$ui" ipc call settings open "$1" >/dev/null 2>&1 && exit
else qs -p "$ui" ipc call settings toggle >/dev/null 2>&1 && exit; fi
SETTINGS_PAGE=$1 QS_DISABLE_CRASH_HANDLER=1 exec qs -n -p "$ui"
