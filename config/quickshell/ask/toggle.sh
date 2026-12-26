#!/usr/bin/env bash
# Open or close the Claude search. It stays loaded in the background, so it opens at once.
# "toggle.sh load" only loads it, without showing it (used at login).
if [ ! -x "$HOME/.local/bin/claude" ]; then     # optional: this panel needs Claude Code
    [ "$1" = load ] || notify-send "Ask Claude needs Claude Code" "See https://claude.com/claude-code"
    exit 0
fi
ui="$HOME/.config/quickshell/ask/shell.qml"
if [ "$1" = load ]; then
    ASK_HIDDEN=1 exec qs -n -p "$ui"
fi
qs -p "$ui" ipc call ask toggle >/dev/null 2>&1 || exec qs -n -p "$ui"
