#!/usr/bin/env bash
# Builds the file explorer's look, and Peek (Space), into ~/.local/lib/qt6
set -e
cd "$(dirname "$0")"
out=~/.local/lib/qt6
mkdir -p "$out"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
kf=/usr/include/KF6
flags="-I$work $(pkg-config --cflags Qt6Widgets Qt6Xml Qt6DBus Qt6Multimedia)"
for part in KIO KIOCore KIOGui KIOWidgets KIOFileWidgets KCoreAddons KConfig KConfigCore KBookmarks Solid KWidgetsAddons KSyntaxHighlighting; do flags+=" -I$kf/$part"; done
make_one() {        # NAME LIBRARIES...
    /usr/lib/qt6/moc $flags "$1.cpp" -o "$work/$1.moc"
    g++ -std=c++20 -O2 -fPIC -shared -Wall -Wno-deprecated-declarations $flags "$1.cpp" -o "$out/files-$1.so.new" "${@:2}"
    mv "$out/files-$1.so.new" "$out/files-$1.so"        # replaced, not rewritten: open windows keep the old copy
}
# The note on songs is a plugin of the file manager
make_songs() {
    mkdir -p "$out/plugins/kf6/overlayicon"
    /usr/lib/qt6/moc $flags songs.cpp -o "$work/songs.moc"
    g++ -std=c++20 -O2 -fPIC -shared -Wall $flags songs.cpp -o "$out/plugins/kf6/overlayicon/.songs.new" $(pkg-config --libs Qt6Core) -lKF6KIOCore
    mv "$out/plugins/kf6/overlayicon/.songs.new" "$out/plugins/kf6/overlayicon/songs.so"
}
make_songs || echo "The note on songs could not be built; the rest works."
make_one look $(pkg-config --libs Qt6Widgets Qt6DBus) -lKF6ConfigCore -lKF6KIOFileWidgets -lKF6WidgetsAddons -lKF6KIOCore -lKF6CoreAddons &
look=$!
make_one peek $(pkg-config --libs Qt6Widgets Qt6Multimedia) -lKF6KIOCore -lKF6KIOGui -lKF6CoreAddons -lKF6SyntaxHighlighting &
wait $! || echo "Peek (Space in the file explorer) could not be built; the rest works."
wait $look
