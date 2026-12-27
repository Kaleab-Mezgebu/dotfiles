#!/usr/bin/env bash
# Screenshot to ~/Pictures/Screenshots and the clipboard.   screenshot.sh area | screen
if [ "$1" = area ]; then
    where=$(slurp) || exit 0            # cancelled
    args=(-g "$where")
else
    args=(-o "$(hyprctl monitors -j | jq -r '.[] | select(.focused).name')")
fi
folder=~/Pictures/Screenshots
mkdir -p "$folder"
file="$folder/$(date +%Y-%m-%d_%H-%M-%S).png"
if grim "${args[@]}" "$file"; then
    wl-copy --type image/png < "$file"
    notify-send -a Screenshot -i "$file" -h "string:x-open:$file" "Screenshot saved" "Also copied, ready to paste"
else
    notify-send -u critical "Couldn't take the screenshot"
fi
