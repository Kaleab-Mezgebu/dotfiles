#!/usr/bin/env bash
# Warns once at 20% and once more at 10%, until the charger is plugged in.
warned=100
ls /sys/class/power_supply/BAT* >/dev/null 2>&1 || exit 0     # no battery: a desktop computer
while true; do
    for b in /sys/class/power_supply/BAT*; do
        level=$(<"$b/capacity")
        if [ "$(<"$b/status")" != Discharging ]; then
            warned=100
        elif [ "$level" -le 10 ] && [ "$warned" -gt 10 ]; then
            notify-send -u critical -i battery-caution "Battery almost empty: $level%" "Plug the charger in now"
            warned=10
        elif [ "$level" -le 20 ] && [ "$warned" -gt 20 ]; then
            notify-send -i battery-low "Battery low: $level%" "Plug the charger in soon"
            warned=20
        fi
    done
    sleep 60
done
