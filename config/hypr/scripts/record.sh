#!/usr/bin/env bash
# Films the screen into ~/Videos/Recordings; the same keys stop it.   record.sh area | screen
command -v wf-recorder >/dev/null || { notify-send "Filming the screen needs wf-recorder" "sudo pacman -S wf-recorder"; exit 1; }
pkill -INT -x wf-recorder && exit 0     # it was filming: the one that started it says it is done

if [ "$1" = area ]; then
    where=$(slurp) || exit 0            # cancelled
    args=(-g "$where")
else
    args=(-o "$(hyprctl monitors -j | jq -r '.[] | select(.focused).name')")
fi
# The sound the computer makes, not the microphone
sound=$(pactl get-default-sink 2>/dev/null) && args+=("--audio=$sound.monitor")
folder=~/Videos/Recordings
mkdir -p "$folder"
file="$folder/$(date +%Y-%m-%d_%H-%M-%S).mp4"
# Said first and gone again, so it isn't in the film
notify-send -a Recording -t 1200 "Filming starts now" "Press the same keys again to stop"
sleep 1.7
raw="$folder/.$$.mp4"
# Even sizes and yuv420p, or phones and browsers can't play it
wf-recorder -y "${args[@]}" -c libx264 -p preset=veryfast -p crf=22 -f "$raw" \
    -F "crop=trunc(iw/2)*2:trunc(ih/2)*2,scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p" >/dev/null 2>&1 &
wait $!
# wf-recorder labels the colours wrongly, which makes them look pale; this corrects the label, not the picture
[ -s "$raw" ] && ffmpeg -nostdin -v error -y -i "$raw" -c copy -movflags +faststart -bsf:v \
    h264_metadata=video_full_range_flag=0:colour_primaries=1:transfer_characteristics=1:matrix_coefficients=1 "$file"
rm -f "$raw"
if [ -s "$file" ]; then
    printf 'file://%s\n' "$file" | wl-copy --type text/uri-list
    [ "$(notify-send -a Recording --action=default=Open "Recording saved" "$(basename "$file"), also copied")" = default ] && xdg-open "$file"
else
    notify-send -u critical "Couldn't film the screen"
fi
