#!/usr/bin/env bash
# Takes this desktop away again and puts back the files you had before.
#   ./uninstall.sh --dry-run   only show what would happen
#   ./uninstall.sh             asks first
# Nothing is thrown away: what is removed goes to ~/dotfiles-removed-<date>. Packages stay; see the end.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
[ "$EUID" != 0 ] || { echo "Run this as your normal user, not with sudo." >&2; exit 1; }
state=~/.local/state/dotfiles
[ -f "$state/files" ] || { echo "install.sh has not been used on this account, so there is nothing to remove." >&2; exit 1; }

before=$(cat "$state/before" 2>/dev/null || true) removed=~/dotfiles-removed-$(date +%Y%m%d-%H%M%S)
mapfile -t files < "$state/files"
# Written by the theme engine, so they are not in the list
generated=(
    .config/hypr/theme-colors.lua .config/waybar/colors.css .config/rofi/colors.rasi .config/kitty/theme.conf
    .config/dunst/dunstrc.d/90-theme.conf .config/btop/themes/wallpaper.theme
    .config/theme/{current.json,spotify.json,wallpaper.tdesktop-theme,__pycache__} .config/quickshell/{movies,settings,theme-switcher,apps/clock,apps/photos,apps/recorder}/__pycache__
    .local/lib/qt6/files-{look,peek}.so .local/lib/qt6/plugins/{generic/libwallpaper.so,kf6/overlayicon/songs.so} .local/share/icons/{wallpaper-files,Calm-Apps} .local/share/icons/hicolor/scalable/apps/desktop-{calculator,clock,weather,notes,calendar,photos,recorder,camera,settings,files,shortcuts,away}.svg
    .local/share/color-schemes/Wallpaper.colors .local/share/libgedit-gtksourceview-300/styles/wallpaper.xml
    .local/share/org.kde.syntax-highlighting/themes/wallpaper.theme .local/share/onlyoffice/desktopeditors/uithemes/wallpaper.json
    .local/share/themes/Wallpaper-{1,2} .cache/theme-switcher .config/away .local/state/{notifications,screen-time,clipboard-times}
    .config/systemd/user/desktop-bell.timer.d .cache/{desktop-photos,desktop-recorder.json,desktop-bell.wav}
)
for file in ~/.config/{gtk-4.0/gtk.css,vivaldi/custom-css/theme-colors.css} ~/.config/mozilla/firefox/*/chrome/userChrome.css; do
    if grep -qs "Written by the theme switcher" "$file"; then generated+=("${file#"$HOME"/}"); fi
done
for file in "${files[@]}"; do [ -e ~/"$file" ] && echo "$file"; done > "$state/there" || true

echo "$(wc -l < "$state/there") files of this desktop go to $removed"
if [ -d "$before" ]; then echo "$(find "$before" -type f ! -name gtk-theme.txt | wc -l) files you had before come back from $before"
else echo "You had none of these files before, so there is nothing to put back."; fi
echo "Kept: your own pictures, films, notes, recordings and plans, ~/.config/hypr/user.lua, shortcuts.conf and settings.json"
[ "${1:-}" != --dry-run ] || exit 0
read -rp "Go on? [y/N] " answer
[[ $answer == [yY]* ]] || { echo "Stopped; nothing was changed."; exit 1; }

# ---- Services
if [ -x ~/.local/bin/away ] && [ -d ~/.config/away ]; then ~/.local/bin/away off || true; fi
systemctl --user disable --now hypridle.service battery-warning.service notifications.service screen-time.service desktop-bell.timer 2>/dev/null || true
rm -f ~/.config/systemd/user/graphical-session.target.wants/plasma-polkit-agent.service

# ---- Files
away() { mkdir -p "$removed/$(dirname "$1")"; mv ~/"$1" "$removed/$1"; }
while IFS= read -r file; do away "$file"; done < "$state/there"
for file in "${generated[@]}"; do if [ -e ~/"$file" ]; then away "$file"; fi; done
# Firefox: only the line that was added
for file in ~/.config/mozilla/firefox/*/user.js; do
    if [ -f "$file" ]; then sed -i '/toolkit.legacyUserProfileCustomizations.stylesheets/d' "$file"; fi
done
# The pictures that came with this; yours, and any you changed, stay
for picture in wallpapers/*; do
    if cmp -s "$picture" ~/Pictures/"${picture/wallpapers/Wallpapers}"; then rm ~/Pictures/"${picture/wallpapers/Wallpapers}"; fi
done
# Folders that are empty now
{ cat "$state/there"; printf '%s\n' "${generated[@]}"; } | sed 's|/[^/]*$||' | sort -ru | while IFS= read -r folder; do (cd && rmdir -p --ignore-fail-on-non-empty "$folder" 2>/dev/null) || true; done

if [ -d "$before" ]; then
    for part in config local; do
        if [ -d "$before/$part" ]; then rsync -rlp --backup --backup-dir="$removed/.$part" "$before/$part/" ~/."$part"/; fi
    done
    if [ -f "$before/gtk-theme.txt" ]; then bash "$before/gtk-theme.txt" 2>/dev/null || true; fi
fi
if [ -f ~/.config/mimeapps.list ]; then sed -i '/^image\/.*=desktop-photos\.desktop;\?$/d' ~/.config/mimeapps.list; fi
systemctl --user daemon-reload 2>/dev/null || true
fc-cache -f

echo
echo "Done. Log out to leave the desktop that is still running."
if [ -s "$state/packages" ]; then
    echo "The packages stay, because other programs may use them by now. These were installed for this desktop:"
    echo "  $(sort -u "$state/packages" | paste -sd' ')"
    echo "To remove the ones you don't want: sudo pacman -Rns NAME..."
fi
rm -r "$state"
