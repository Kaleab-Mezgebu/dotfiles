#!/usr/bin/env bash
# Installs this desktop for the current user. Needs Arch Linux or something based on it.
#   ./install.sh             packages, files and services; asks before each step
#   ./install.sh --dry-run   only show which files would change
#   ./install.sh --files     skip the packages
#   ./install.sh --nvim      also install the Neovim setup
#   ./install.sh --update    first get the newest version
#   ./install.sh --yes       don't ask
# Files that would be replaced are kept in ~/dotfiles-backup-<date>. Nothing outside your home folder
# is touched, except by pacman. ./uninstall.sh takes everything away again.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

dry= packages=1 nvim= yes= restart= update= rest=()
for option in "$@"; do
[ "$option" = --update ] || rest+=("$option")
case $option in
--update) update=1 ;;
--dry-run) dry=1 ;;
--files) packages= ;;
--nvim) nvim=1 ;;
--yes) yes=1 ;;
*) sed -n '2,10p' "$0" | sed 's/^# \?//'; exit 1 ;;
esac; done

say() { printf '\n\e[1m%s\e[0m\n' "$*"; }
stop() { echo "$*" >&2; exit 1; }
ask() { [ -n "$yes" ] && return; local answer; read -rp "$1 [y/N] " answer; [[ $answer == [yY]* ]]; }

[ "$EUID" != 0 ] || stop "Run this as your normal user, not with sudo."
[ "${XDG_CONFIG_HOME:-$HOME/.config}" = "$HOME/.config" ] || stop "This setup expects your settings in ~/.config, but XDG_CONFIG_HOME is $XDG_CONFIG_HOME."

# ---- The newest version, then start again with it
if [ -n "$update" ]; then
    old=$(git rev-parse HEAD)
    git pull --quiet --ff-only || stop "Couldn't get the newest version. If you changed files in this folder, keep them with: git stash"
    if [ "$old" = "$(git rev-parse HEAD)" ]; then
        echo "You already have the newest version. To repair something, run ./install.sh without --update."
        exit 0
    fi
    say "What is new:"
    git log --format='  %s' "$old..HEAD"
    exec ./install.sh "${rest[@]}"
fi

# What uninstall.sh needs to know
state=~/.local/state/dotfiles again=
[ ! -f "$state/files" ] || again=1
[ -n "$dry" ] || mkdir -p "$state"

# ---- Packages
if [ -n "$packages" ] && [ -z "$dry" ]; then
    command -v pacman >/dev/null || stop "This needs pacman (Arch Linux). With the packages from packages/pacman.txt in place, use --files."
    cards=$(./graphics.sh)
    mapfile -t missing < <(pacman -T $(< packages/pacman.txt) $(sed -n 's/^package //p' <<< "$cards") || true)
    # Without this, pacman asks which "jack" you want. PipeWire's fits here; one you already have stays
    [ -z "${missing[*]}" ] || pacman -T jack >/dev/null || missing+=(pipewire-jack)
    if [ -n "${missing[*]}" ]; then
        say "Packages to install:"
        echo "${missing[*]}"
        ask "Install them, and update the system?" || stop "Stopped; nothing was changed."
        sudo pacman -Syu --needed ${yes:+--noconfirm} "${missing[@]}"
        printf '%s\n' "${missing[@]}" >> "$state/packages"
    fi
    sed -n 's/^note /\n/p' <<< "$cards"
    # NVIDIA's driver replaces the one Linux is using now, so this is always asked, even with --yes
    driver=$(sed -n 's/^driver //p' <<< "$cards" | head -1)
    if [ -n "$driver" ]; then
        say "Your NVIDIA card works best with NVIDIA's own driver:"
        echo "$driver"
        if [ -t 0 ] && yes='' ask "Install it? It is used after a restart."; then
            sudo pacman -S --needed $driver
            restart=1
        else
            echo "Skipped. To install it later: sudo pacman -S --needed $driver"
        fi
    fi
    helper=$(command -v yay || command -v paru || true)
    if ! pacman -Qq bibata-cursor-theme-bin bibata-cursor-theme 2>/dev/null | grep -q .; then
        if [ -n "$helper" ] && ask "Install the cursor theme from the AUR?"; then
            "$helper" -S --needed $(< packages/aur.txt) || echo "Skipped: the default cursor is used instead."
        else
            echo "Optional, from the AUR: $(< packages/aur.txt)"
        fi
    fi
fi
if [ -z "$dry" ]; then      # a dry run also works before anything is installed
    for need in rsync ffmpeg python3 jq; do command -v $need >/dev/null || stop "$need is missing. Run ./install.sh without --files."; done
    python3 -c 'import sys; sys.exit(sys.version_info < (3, 9))' || stop "Python 3.9 or newer is needed."
fi

# ---- Files
# Programs keep your own choices in these, so after the first time they are yours
yours=()
if [ -n "$again" ]; then
    for file in quickshell/idle/choice dolphinrc kservicemenurc btop/btop.conf; do [ ! -s ~/.config/$file ] || yours+=("$file"); done
fi
# The theme writes its colour into this one, so another colour alone is no change
plain() { sed -E 's/38;2;[0-9]+;[0-9]+;[0-9]+/colour/g' "$1" 2>/dev/null || true; }
if [ "$(plain config/fastfetch/config.jsonc)" = "$(plain ~/.config/fastfetch/config.jsonc)" ]; then yours+=(fastfetch/config.jsonc); fi
different() { (cd "$1" && find . \( -type f -o -type l \) -printf '%P\n' | sort | while IFS= read -r file; do
    [[ " ${yours[*]} " != *" $file "* ]] || continue
    cmp -s "$file" "$2/$file" || echo "$3/$file"
done); }
changes=$(
    different config ~/.config "~/.config"
    different local ~/.local "~/.local"
    [ -z "$nvim" ] || different extras/nvim ~/.config/nvim "~/.config/nvim"
)
if [ -n "$changes" ]; then
    say "$(wc -l <<< "$changes") files are new or different:"
    awk 'NR <= 25 { print "  " $0 } NR == 26 { print "  ..." }' <<< "$changes"
    [ -z "$dry" ] || exit 0
    ask "Copy them? Replaced files are kept." || stop "Stopped; no files were changed."
    backup=~/dotfiles-backup-$(date +%Y%m%d-%H%M%S)
    [ -f "$state/before" ] || echo "$backup" > "$state/before"      # only the first one has your own files
    rsync -rlpc "${yours[@]/#/--exclude=/}" --backup --backup-dir="$backup/config" config/ ~/.config/
    rsync -rlpc --backup --backup-dir="$backup/local" local/ ~/.local/
    [ -z "$nvim" ] || rsync -rlpc --backup --backup-dir="$backup/config/nvim" extras/nvim/ ~/.config/nvim/
    if [ -d "$backup" ]; then echo "Your old files are in $backup"; fi
    # File sizes are written the same way in every app. Yours stays if you chose one
    if [[ " ${yours[*]} " == *" dolphinrc "* ]] && ! grep -qs '^BinaryUnitDialect' ~/.config/dolphinrc; then
        kwriteconfig6 --file dolphinrc --group Locale --key BinaryUnitDialect 1 || true
    fi
else
    echo "All files are already in place."
    [ -z "$dry" ] || exit 0
fi
{
    cat "$state/files" 2>/dev/null || true
    find config local \( -type f -o -type l \) -printf '.%p\n'
    [ -z "$nvim" ] || find extras/nvim \( -type f -o -type l \) -printf '.config/nvim/%P\n'
} | sort -u > "$state/files.new"
mv "$state/files.new" "$state/files"
fc-cache -f

# ---- Colours: made from the wallpaper you had, or the one that comes with this
say "Making the colours"
wallpapers=~/Pictures/Wallpapers
mkdir -p "$wallpapers"
for picture in wallpapers/*; do           # not the ones you had already: you may have deleted them
    grep -qsxF "${picture##*/}" "$state/wallpapers" || cp -n "$picture" "$wallpapers/" 2>/dev/null || true
done
ls wallpapers > "$state/wallpapers"
# These apps' own settings are changed too, so keep a copy of what was there
before=${backup:-~/dotfiles-backup-$(date +%Y%m%d-%H%M%S)}
if [ ! -f ~/.config/theme/current.json ]; then
    for file in ~/.config/gtk-4.0/gtk.css ~/.config/Code\ -\ OSS/User/settings.json ~/.config/mozilla/firefox/*/user.js; do
        [ -f "$file" ] || continue
        mkdir -p "$before/config/$(dirname "${file#"$HOME"/.config/}")"
        cp -L "$file" "$before/config/${file#"$HOME"/.config/}"
    done
    if theme=$(gsettings get org.gnome.desktop.interface gtk-theme 2>/dev/null); then
        mkdir -p "$before"; echo "gsettings set org.gnome.desktop.interface gtk-theme $theme" > "$before/gtk-theme.txt"
        if font=$(gsettings get org.gnome.desktop.interface font-name 2>/dev/null); then echo "gsettings set org.gnome.desktop.interface font-name $font" >> "$before/gtk-theme.txt"; fi
    fi
    if [ -d "$before" ]; then echo "The colour settings of other apps are also in $before"; fi
fi
current=$(jq -r .path ~/.config/theme/current.json 2>/dev/null || true)
if [ ! -f "$current" ]; then current=$wallpapers/green-porsche.jpg; cp -n wallpapers/green-porsche.jpg "$wallpapers/" 2>/dev/null || true; fi
python3 ~/.config/theme/theme.py apply "$current" || echo "Some apps could not be coloured; see above. The rest works."
for made in waybar/colors.css rofi/colors.rasi kitty/theme.conf hypr/theme-colors.lua; do
    [ -s ~/.config/$made ] || stop "~/.config/$made was not made, so the desktop would not start properly. Please report this with the messages above."
done

echo "Preparing the theme switcher (a minute or two)"
python3 ~/.config/theme/theme.py index | awk -F/ '$1 % 25 == 0 || $1 == $2 { print "  " $0 " wallpapers"; fflush() }' ||
    echo "Some wallpapers could not be read; the rest are ready."

# ---- KDE apps, such as the file manager
~/.config/theme/qt-plugin/build.sh && ~/.config/theme/files-look/build.sh ||
    echo "Dolphin keeps its normal look: its theme could not be built."
python3 ~/.config/theme/files-look/folders.py

# ---- The window for opening and saving files: folders first, and your usual folders at the side
gsettings set org.gtk.Settings.FileChooser sort-directories-first true 2>/dev/null || true
# The same letters in GNOME apps and that window, unless you have chosen a font yourself
case $(gsettings get org.gnome.desktop.interface font-name 2>/dev/null) in
    *Adwaita\ Sans* | *Cantarell*) gsettings set org.gnome.desktop.interface font-name 'Outfit 11' ;;
esac
# Folders open in the file manager; without a choice they would open in the terminal
case $(xdg-mime query default inode/directory 2>/dev/null) in
    "" | kitty-open.desktop) xdg-mime default org.kde.dolphin.desktop inode/directory || true ;;
esac
# Pictures open in Photos, unless you have chosen an app for them yourself
for kind in jpeg png webp gif bmp avif heic heif jxl tiff svg+xml; do
    grep -qs "^image/$kind=" ~/.config/mimeapps.list || xdg-mime default desktop-photos.desktop "image/$kind" || true
done
if [ ! -e ~/.config/gtk-3.0/bookmarks ] && [ ! -e ~/.config/user-dirs.dirs ]; then
    mkdir -p ~/.config/gtk-3.0
    for folder in Downloads Documents Pictures Videos; do
        if [ -d ~/$folder ]; then echo "file://$HOME/$folder"; fi
    done > ~/.config/gtk-3.0/bookmarks
fi

# ---- Services
if systemctl --user show-environment >/dev/null 2>&1; then
    systemctl --user daemon-reload
    systemctl --user enable hypridle.service battery-warning.service notifications.service screen-time.service desktop-bell.timer
    systemctl --user add-wants graphical-session.target plasma-polkit-agent.service
else
    echo "Later, once logged in, run: systemctl --user enable hypridle.service battery-warning.service notifications.service screen-time.service desktop-bell.timer"
fi

say "Done"
[ -z "$restart" ] || echo "Restart the computer first, so the NVIDIA driver is used."
# pacman -Syu may have replaced the Linux that is running; without its modules, new devices don't work
if [ -z "$restart" ] && [ ! -d "/usr/lib/modules/$(uname -r)" ]; then echo "Restart the computer first: Linux itself was updated."; fi
if [ -n "$again" ]; then
    echo "Log out and in again to use everything that is new."
else
    echo "Log out and choose \"Hyprland (uwsm-managed)\" on the login screen."
    echo "Without a login screen, log in and run: uwsm start hyprland-uwsm.desktop"
fi
off=()
for service in NetworkManager bluetooth; do systemctl is-enabled --quiet $service.service 2>/dev/null || off+=($service); done
if [ -n "${off[*]}" ]; then
    echo "Still switched off, so their buttons do nothing yet: ${off[*]}. To switch on: sudo systemctl enable --now ${off[*]}"
    [[ " ${off[*]} " != *" NetworkManager "* ]] || echo "(Use only one network manager at a time: switch off iwd or systemd-networkd if you use those.)"
fi
if PATH=$PATH:~/.local/bin command -v claude >/dev/null && [ ! -d ~/.config/away ]; then
    echo "You have Claude Code: to use it from your phone while you are out, run ~/.local/bin/away add FOLDER"
fi
echo "To take it all away again: ./uninstall.sh"
echo "Super + I opens Settings, and Super + / shows all shortcuts and changes them. Anything else of your own goes in ~/.config/hypr/user.lua."
