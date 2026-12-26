#!/usr/bin/env bash
# Opens the gallery of idle screens. Click one, arrow keys for the next, Enter uses it, Esc closes.
cd "$(dirname "$(readlink -f "$0")")" && ./build.sh && exec qs -n -p gallery.qml
