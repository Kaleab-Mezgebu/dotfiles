#!/usr/bin/env bash
# For the maintainer: copies the live setup here, without anything personal or tied to one computer.
#   ./sync.sh              nothing is committed or pushed
#   ./sync.sh NAME...      also publishes these new wallpapers; no other picture ever goes along
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
[[ ${1-} != -* ]] || { sed -n '2,4p' "$0" | sed 's/^# \?//'; exit; }

skip=(
    --exclude=.git --exclude=__pycache__ --exclude='*~' --exclude='*.bak' --exclude='*.backup-*'
    --exclude='*.island' --exclude='*.before-*' --exclude=before --exclude='before-*' --exclude='*.wants'
    # Only for this computer
    --exclude=/hypr/{hyprland-gui.lua,user.lua,shortcuts.conf,settings.json} --exclude='remind-install.*' --exclude='posts-*' --exclude=keep-ready.service --exclude=desktop-bell.timer.d --exclude=KNOWN-CRASH.md
    --exclude=/theme/{boot,system,original,onlyoffice-plugin,connect.py}
    # Written by the theme engine for the current wallpaper
    --exclude=/theme/{current.json,spotify.json,wallpaper.tdesktop-theme}
    --exclude=/waybar/colors.css --exclude=/rofi/colors.rasi --exclude=/kitty/theme.conf
    --exclude=/dunst/dunstrc.d/90-theme.conf --exclude=/btop/themes/wallpaper.theme --exclude=/hypr/theme-colors.lua
    # Drafts and leftovers
    --exclude=/quickshell/{shell.qml,toggle-claude.sh,clock-faces,music-faces,idle/samples.png} --exclude=/waybar/V22.png
    --exclude=/rofi/{gruvbox.rasi,wallpaper.rasi,wallpaper.sh} --exclude=/rofi/themes/minimal'*'
)
folders=(btop dunst environment.d fastfetch hypr kitty mpv quickshell rofi systemd theme waybar)
live=("${folders[@]/#/$HOME/.config/}")

rsync -rlpt --delete --delete-excluded "${skip[@]}" "${live[@]}" config/
rsync -rlpt --delete --exclude=.git ~/.config/nvim/ extras/nvim/
echo Strings > config/quickshell/idle/choice      # everyone starts with this one
grep -vE '^(Version|ViewPropsTimestamp)=' ~/.config/dolphinrc > config/dolphinrc
printf '\n[Sidebar]\nCalmStart=true\n' >> config/dolphinrc      # a new installation starts with a short sidebar
cp ~/.config/kservicemenurc config/
mkdir -p local/share/kxmlgui5/dolphin
cp ~/.local/share/kxmlgui5/dolphin/dolphinui.rc local/share/kxmlgui5/dolphin/
cp ~/.config/starship.toml config/
# Not everyone has a separate /home
sed -i 's|"folders": "/home"|"folders": "/"|' config/fastfetch/config.jsonc
# Without a prompt that starts with an empty line, the picture would cover the prompt
sed -i 's|^\( *\){ "type": "colors".*|&,\n\1"break"|' config/fastfetch/config.jsonc
mkdir -p local/bin local/share/fonts
cp ~/.local/bin/{screensaver-{start,stop},away} local/bin/
mkdir -p local/share/applications
cp ~/.local/share/applications/{shortcuts,away-mode,desktop-settings,desktop-{calculator,clock,weather,notes,calendar,photos,recorder,camera},org.kde.dolphin,uuctl}.desktop local/share/applications/
mkdir -p local/share/dbus-1/services
cp ~/.local/share/dbus-1/services/org.freedesktop.Notifications.service local/share/dbus-1/services/
rsync -rlpt ~/.local/share/fonts/outfit local/share/fonts/

# Wallpapers: at most 2560x1600, and without hidden data such as where a photo was taken
# From games, films, anime, Windows and picture shops, so not for sharing
keep_private=" hollow-knight golden-ring green-travellers kirby-dive blue-watchtower purple-watchtower spiderman-yellow
    black-hole crescent-village itachi-crows kakashi-lines naruto-sage naruto-silhouette sasuke uchiha-crest galaxy-hills
    night-island breezy-valley hidden-cliffs hill-cottage meadow-nap sunbeam-glade mint-forest cedar-path
    blue-bloom dark-bloom green-hill golden-desert red-arches yellow-umbrella "
export wanted=" $* "
export keep_private=$(echo " "$keep_private" ")
shrink() {
    local new="wallpapers/$(basename "${1%.*}").jpg"
    [[ $keep_private != *" $(basename "${1%.*}") "* ]] || return 0
    if [ ! -e "$new" ] && [[ $wanted != *" $(basename "${1%.*}") "* ]]; then echo "Not published: $(basename "$1")"; return 0; fi
    [ "$new" -nt "$1" ] || ffmpeg -nostdin -v error -y -i "$1" -frames:v 1 -map_metadata -1 -q:v 4 -vf \
        "scale=w='min(2560,iw)':h='min(1600,ih)':force_original_aspect_ratio=increase:flags=lanczos,format=yuvj420p" "$new"
}
export -f shrink
find ~/Pictures/Wallpapers -maxdepth 1 -type f \( -name '*.jpg' -o -name '*.png' \) -print0 | xargs -0 -P 4 -I{} bash -c 'shrink "$1"' _ {}
for old in wallpapers/*.jpg; do       # ones you deleted or keep private
    name=$(basename "$old" .jpg)
    [[ $keep_private != *" $name "* ]] || { rm "$old"; continue; }
    [ -e ~/Pictures/Wallpapers/"$name".jpg ] || [ -e ~/Pictures/Wallpapers/"$name".png ] || rm "$old"
done

git add -A
# Nothing personal may slip through
found=0
look() { if git grep --cached -nIE "$1" -- ':!sync.sh'; then echo "^ $2" >&2; found=1; fi; }
look "/home/$USER|/run/user/[0-9]+" "a path from this computer"
look '[A-Za-z0-9._%+-]+@(gmail|outlook|hotmail|yahoo|proton|icloud)' "an email address"
look '(gh[pousr]_|github_pat_|sk-ant-|AKIA)[A-Za-z0-9_-]{12,}|BEGIN [A-Z ]*PRIVATE KEY' "a secret"
look '(password|passwd|secret|api_?key|token)["'\'']? *[=:] *["'\''][^"'\'' ]{8,}["'\'']' "maybe a secret"
[ $found = 0 ] || exit 1
echo "Ready. Review with: git diff --cached --stat"
