#!/usr/bin/env bash
set -eu

config="$HOME/.config/quickshell/wifi"
pidfile="${XDG_RUNTIME_DIR:-/tmp}/quickshell-wifi-${UID}.pid"

if [[ -f "$pidfile" ]]; then
    read -r pid < "$pidfile" || true

    if [[ "${pid:-}" =~ ^[0-9]+$ ]] &&
       kill -0 "$pid" 2>/dev/null &&
       [[ "$(ps -p "$pid" -o comm= | tr -d ' ')" == "qs" ]]; then
        kill "$pid"
        rm -f "$pidfile"
        exit 0
    fi

    rm -f "$pidfile"
fi

qs -c "$config" &
pid=$!
printf '%s\n' "$pid" > "$pidfile"

wait "$pid" || true
rm -f "$pidfile"
