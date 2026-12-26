#!/usr/bin/env bash
# Search an emoji; it is copied, ready to paste.
[ -e /usr/lib/rofi/emoji.so ] || { notify-send "Emojis need rofi-emoji" "sudo pacman -S rofi-emoji"; exit 1; }
exec rofi -modi emoji -show emoji -emoji-mode copy -display-emoji Emojis -theme-str 'element-icon { enabled: false; }'
