#!/usr/bin/env bash
# Asks first, then ends the session cleanly ("logout.sh now", which the question itself uses).
if [ "$1" != now ]; then
    ui="$HOME/.config/quickshell/logout/shell.qml"
    qs -p "$ui" ipc call log-out close >/dev/null 2>&1 || exec qs -n -p "$ui"
    exit
fi
if uwsm check is-active; then
    uwsm stop
else
    hyprctl dispatch 'hl.dsp.exit()'
fi
