#!/usr/bin/env bash
# Pick something you copied earlier; it is copied again, ready to paste.
command -v cliphist >/dev/null || { notify-send "Clipboard history needs cliphist" "sudo pacman -S cliphist"; exit 1; }
ui="$HOME/.config/quickshell/clipboard/shell.qml"
qs -p "$ui" ipc call clipboard close >/dev/null 2>&1 || exec qs -n -p "$ui"
