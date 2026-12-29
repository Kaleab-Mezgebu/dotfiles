#!/usr/bin/env bash
# The bar clock: time, date, any running timer and the second, sent right as each second begins.
# Uses only the shell itself, so it costs next to nothing.
timer=$XDG_RUNTIME_DIR/clock-timer      # written by the clock panel
settings=~/.config/hypr/settings.json       # written by the Settings app
bar="  <span alpha='22000'>|</span>  "
exec {never}<> <(:)                     # something that never has input, to wait on
while :; do
    # Looked at every second with the shell alone, which costs next to nothing
    mine=; [[ -s $settings ]] && mine=$(< "$settings")
    [[ $mine == *'"clock.hours": 12'* ]] && hours='%-I:%M %p' || hours='%H:%M'
    printf -v time "<span font_weight='700' size='6912'>%($hours)T</span>" -1
    date=; [[ $mine == *'"clock.date": false'* ]] || printf -v date '%(%a %-d %b)T' -1
    printf -v second '%(%-S)T' -1       # how far the border line has filled, see clock.css
    left=; [[ -s $timer ]] && read -r left < "$timer"
    printf '{"text":"%s","class":"s%s"}\n' "$time${date:+$bar$date}${left:+$bar<span font_weight='700'>$left</span>}" "$second" || exit
    part=$((10#${EPOCHREALTIME#*[.,]}))
    printf -v wait '0.%06d' $((part < 3000 ? 999999 : 1002000 - part))
    read -rt "$wait" -u "$never"
done
