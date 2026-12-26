#!/usr/bin/env bash
# Open or close the Movies panel. It stays loaded in the background, so it opens at once.
# "toggle.sh load" only loads it, without showing it (used at login).
ui="$HOME/.config/quickshell/movies/shell.qml"
if [ "$1" = load ]; then
    MOVIES_HIDDEN=1 exec qs -n -p "$ui"
fi
qs -p "$ui" ipc call movies toggle >/dev/null 2>&1 || exec qs -n -p "$ui"
