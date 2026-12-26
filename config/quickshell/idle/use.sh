#!/usr/bin/env bash
# use.sh NAME   use that design (a file in designs/, without .qml) as the idle screen
# use.sh old    go back to the blue HYPRLAND blocks
cd "$(dirname "$(readlink -f "$0")")" || exit
if [ "$1" = old ]; then ui=screensaver/shell.qml; rm -f choice
elif [ -f "designs/$1.qml" ]; then ui=idle/saver.qml; echo "$1" > choice
else sed -n '2,3p' "$0"; ls designs | sed 's/\.qml$//' | column; exit 1; fi
sed -i "s|quickshell/[a-z]*/[a-z]*\.qml|quickshell/$ui|" ~/.local/bin/screensaver-start ~/.local/bin/screensaver-stop
