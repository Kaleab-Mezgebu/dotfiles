#!/usr/bin/env bash
# Locks the screen. If the lock screen ever crashes, it is started again, still locked.
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/lock-screen.lock"
flock -n 9 || exit 0                    # already locked
export QS_DISABLE_CRASH_HANDLER=1       # its own restart gets confused after unlocking; this loop is enough
# Passwords are typed with the first language, the one with Latin letters. Yours comes back after unlocking
language=$(timeout 1 hyprctl devices -j 2>/dev/null | jq -r '[.keyboards[] | select(.main)][0].active_layout_index // 0' 2>/dev/null)
[[ $language == [1-9]* ]] && timeout 1 hyprctl switchxkblayout all 0 >/dev/null 2>&1 || language=
for try in 1 2 3 4 5; do
    if qs -p "${1:-$HOME/.config/quickshell/lock/shell.qml}" 9>&-; then
        [ -z "$language" ] || timeout 1 hyprctl switchxkblayout all "$language" >/dev/null 2>&1
        exit 0
    fi
    sleep 0.5
done
notify-send -u critical "Couldn't lock the screen"
