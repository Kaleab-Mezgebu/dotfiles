#!/usr/bin/env bash
# Search an emoji; Enter puts it where you are typing. It is also copied, so Ctrl+V repeats it.
# Shift+Enter adds one and keeps the panel open (again for more), Shift+Backspace takes one back.
list=/usr/share/rofi-emoji/all_emojis.txt
out=${XDG_RUNTIME_DIR:-/tmp}/emoji-picked
ui="$HOME/.config/quickshell/emojis/shell.qml"

[ -e "$list" ] || { notify-send "Emojis need rofi-emoji" "sudo pacman -S rofi-emoji"; exit 1; }
qs -p "$ui" ipc call emojis close >/dev/null 2>&1 && exit
rm -f "$out"
EMOJI_LIST=$list EMOJI_OUT=$out qs -n -p "$ui"
[ -s "$out" ] || exit 0
# Shift+Insert pastes the copied text in most apps. Terminals would paste the marked text
# instead, and kitty can't read that after this list was open, so they get their own keys
wl-copy <"$out"
wl-copy --primary <"$out"
rm -f "$out"
sleep 0.15 # the window you were in gets the keyboard back
mods=SHIFT key=Insert
case $(hyprctl activewindow -j | jq -r '.class // "" | ascii_downcase') in
*kitty* | *alacritty* | foot* | *ghostty* | *wezterm* | *konsole* | *gnome-terminal* | *ptyxis*) mods="CTRL SHIFT" key=V ;;
esac
hyprctl dispatch "hl.dsp.send_shortcut({ mods = \"$mods\", key = \"$key\" })" >/dev/null
