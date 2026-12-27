#!/usr/bin/env bash
# Open or close the list of notifications. "toggle.sh quiet" switches do not disturb.
# The pop-ups come from the same program; "toggle.sh load" starts it (notifications.service, at login).
ui="$HOME/.config/quickshell/notifications/shell.qml"
if [ "$1" = load ]; then
    qs -n -p "$ui" && exit
    # It can't even start, for example after an update: plain pop-ups are better than none
    [ $SECONDS -lt 5 ] && command -v dunst >/dev/null && exec dunst
    exit 1
fi
qs -p "$ui" ipc call notifications "${1:-toggle}" >/dev/null 2>&1 && exit
systemctl --user restart notifications.service && sleep 0.8 && qs -p "$ui" ipc call notifications "${1:-toggle}" >/dev/null
