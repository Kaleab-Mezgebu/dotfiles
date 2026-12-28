#!/usr/bin/env bash
# Started by "wl-paste --watch" for everything you copy: keeps it, and when it was, for the clipboard panel.
cliphist store
times=${XDG_STATE_HOME:-$HOME/.local/state}/clipboard-times
id=$(cliphist list | head -n 1 | cut -f 1)
[ -n "$id" ] || exit 0
mkdir -p "${times%/*}"
{ tail -n 800 "$times" 2>/dev/null; echo "$id $(date +%s)"; } >"$times.new" && mv "$times.new" "$times"
