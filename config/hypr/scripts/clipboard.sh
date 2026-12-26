#!/usr/bin/env bash
# Pick something you copied earlier; it is copied again, ready to paste.
command -v cliphist >/dev/null || { notify-send "Clipboard history needs cliphist" "sudo pacman -S cliphist"; exit 1; }
picked=$(cliphist list | rofi -dmenu -i -display-columns 2 -p Clipboard) && [ -n "$picked" ] || exit 0
cliphist decode <<< "$picked" | wl-copy
