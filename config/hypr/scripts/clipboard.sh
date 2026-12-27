#!/usr/bin/env bash
# Pick something you copied earlier; it is copied again, ready to paste.
command -v cliphist >/dev/null || { notify-send "Clipboard history needs cliphist" "sudo pacman -S cliphist"; exit 1; }
list=$(cliphist list)
[ -n "$list" ] || { notify-send -a Clipboard "Nothing copied yet" "What you copy from now on is kept here"; exit 0; }
picked=$(rofi -dmenu -i -display-columns 2 -p Clipboard -theme-str 'mode-switcher { enabled: false; }' <<< "$list") && [ -n "$picked" ] || exit 0
cliphist decode <<< "$picked" | wl-copy
