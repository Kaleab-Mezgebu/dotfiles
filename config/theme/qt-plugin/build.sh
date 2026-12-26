#!/usr/bin/env bash
# Builds the plugin into ~/.local/lib/qt6/plugins/generic
set -e
cd "$(dirname "$0")"
out=${1:-~/.local/lib/qt6/plugins/generic}
mkdir -p "$out"
flags="$(pkg-config --cflags Qt6Gui) -I/usr/include/KF6/KConfig -I/usr/include/KF6/KConfigCore"
/usr/lib/qt6/moc $flags wallpaper.cpp -o wallpaper.moc
g++ -std=c++20 -O2 -fPIC -shared -Wall $flags wallpaper.cpp -o "$out/.libwallpaper.new" $(pkg-config --libs Qt6Gui) -lKF6ConfigCore
mv "$out/.libwallpaper.new" "$out/libwallpaper.so"   # replaced, not rewritten: running apps keep the old copy
rm wallpaper.moc
