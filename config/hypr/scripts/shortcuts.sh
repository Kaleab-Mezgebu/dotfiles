#!/usr/bin/env bash
# Every shortcut that has a description, searchable.
hyprctl binds -j | jq -r '
    def has($m; $bit): ($m / $bit | floor) % 2 == 1;
    .[] | select(.description != "") | .modmask as $m
    | ([if has($m; 64) then "Super" else empty end, if has($m; 4) then "Ctrl" else empty end,
        if has($m; 8) then "Alt" else empty end, if has($m; 1) then "Shift" else empty end, .key] | join(" + "))
      + "   ·   " + .description' | rofi -dmenu -i -p Shortcuts >/dev/null
