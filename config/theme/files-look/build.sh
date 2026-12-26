#!/usr/bin/env bash
# Builds the file explorer look into ~/.local/lib/qt6
set -e
cd "$(dirname "$0")"
out=~/.local/lib/qt6/files-look.so
g++ -std=c++20 -O2 -fPIC -shared -Wall $(pkg-config --cflags Qt6Widgets) look.cpp -o "$out.new" $(pkg-config --libs Qt6Widgets)
mv "$out.new" "$out"        # replaced, not rewritten: open windows keep the old copy
