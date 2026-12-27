#!/usr/bin/env bash
# Asks first, then ends the session cleanly.
[ "$(printf 'Stay\nLog out' | rofi -dmenu -i -p 'Log out?' -theme-str 'mode-switcher { enabled: false; }')" = "Log out" ] || exit 0
if uwsm check is-active; then
    uwsm stop
else
    hyprctl dispatch 'hl.dsp.exit()'
fi
