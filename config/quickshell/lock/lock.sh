#!/usr/bin/env bash
# Locks the screen. If the lock screen ever crashes, it is started again, still locked.
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/lock-screen.lock"
flock -n 9 || exit 0                    # already locked
export QS_DISABLE_CRASH_HANDLER=1       # its own restart gets confused after unlocking; this loop is enough
for try in 1 2 3 4 5; do
    qs -p "${1:-$HOME/.config/quickshell/lock/shell.qml}" 9>&- && exit 0
    sleep 0.5
done
notify-send -u critical "Couldn't lock the screen"
