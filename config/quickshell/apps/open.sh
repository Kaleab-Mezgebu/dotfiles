#!/usr/bin/env bash
# Opens one of the small apps, or brings it to the front: open.sh calculator, open.sh photos picture.jpg
app=$1 what=${2-}
ui="$HOME/.config/quickshell/apps/$app.qml"
[ -e "$ui" ] || { echo "Apps: $(cd "${ui%/*}" && ls ./*.qml | sed 's|^\./||; s|\.qml$||' | tr '\n' ' ')"; exit 1; }
[[ ! -e $what ]] || what=$(realpath -s -- "$what")
mkdir -p "${XDG_DATA_HOME:-$HOME/.local/share}/desktop-apps"
qs -p "$ui" ipc call app open "$what" >/dev/null 2>&1 && exit
export QT_FFMPEG_ENCODING_HW_DEVICE_TYPES=,          # films: the graphics card says it can, and then can't
APP_OPEN=$what QS_DISABLE_CRASH_HANDLER=1 exec qs -n -p "$ui"
