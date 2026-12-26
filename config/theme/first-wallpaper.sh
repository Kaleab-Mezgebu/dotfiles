#!/usr/bin/env bash
# awww shows the last wallpaper by itself, except on screens it has not seen before:
# after a fresh installation, or when a new monitor is plugged in. Those get the theme's wallpaper,
# and so does a screen that still shows one from before this theme was installed.
# A screen that is still changing its size can lose it again, so look a few times.
exec 9> "$XDG_RUNTIME_DIR/first-wallpaper.lock"
flock 9
for _ in $(seq 50); do awww query >/dev/null 2>&1 && break; sleep 0.2; done
for _ in 1 2 3 4; do
    sleep 1
    wallpaper=$(jq -r .path ~/.config/theme/current.json)
    [[ -f $wallpaper ]] || exit 0
    wrong=$(awww query 2>/dev/null | awk -v want="displaying: image: $wallpaper" '
        !index($0, want) { sub(/^[^:]*: /, ""); sub(/: .*/, ""); print }' | paste -sd,)
    [[ -z $wrong ]] || awww img --outputs "$wrong" --transition-type none "$wallpaper" 9>&-
done
