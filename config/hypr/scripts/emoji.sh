#!/usr/bin/env bash
# Search an emoji; Enter puts it where you are typing. It is also copied, so Ctrl+V repeats it.
# Shift+Enter adds one and keeps the list open (again for more), Shift+Backspace takes one back.
list=/usr/share/rofi-emoji/all_emojis.txt
out=${XDG_RUNTIME_DIR:-/tmp}/emoji-picked

if [ -n "$ROFI_RETV" ]; then # rofi runs this script to fill the list; ROFI_DATA is what was added so far, with spaces between
	added=$ROFI_DATA
	case $ROFI_RETV in
	1) # Enter: everything added, and the chosen one unless it is what was added last
		[ "$ROFI_INFO" = "${added##* }" ] || added+=" $ROFI_INFO"
		printf '%s' "${added// /}" >"$out"
		exit ;;
	10) added+=" $ROFI_INFO" ;;
	11) added=${added% *} ;;
	esac
	opt() { printf '\0%s\x1f%s\n' "$@"; }
	opt no-custom true use-hot-keys true keep-filter true keep-selection true data "$added"
	[ -z "$added" ] || opt message "${added// /}"
	# The list has many emojis twice (with and without the "in colour" mark): show each once.
	# The other words are searched but not shown, or they would push the plain emoji down the list
	exec awk -F'\t' '
		!($4 in emoji) { emoji[$4] = $1; name[++n] = $4 }
		$5 != "" { words[$4] = $5 }
		END { for (i = 1; i <= n; i++) {
			k = name[i]; w = words[k]; gsub(/ \| /, " ", w)
			printf "%s %s%cmeta\037%s\037info\037%s\n", emoji[k], toupper(substr(k, 1, 1)) substr(k, 2), 0, w, emoji[k]
		} }' "$list"
fi

[ -e "$list" ] || { notify-send "Emojis need rofi-emoji" "sudo pacman -S rofi-emoji"; exit 1; }
rm -f "$out"
rofi -modi "Emojis:$0" -show Emojis -theme-str 'element-icon { enabled: false; } entry { placeholder: "Search   (Shift+Enter for several)"; }' \
	-kb-accept-alt "" -kb-custom-1 "Shift+Return,Shift+KP_Enter" \
	-kb-remove-char-back "BackSpace,Control+h" -kb-custom-2 "Shift+BackSpace"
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
