#!/usr/bin/env bash
# Prepares the pictures that are drawn by the graphics card (shaders) after a change to them. The finished ones are included.
cd "$(dirname "$(readlink -f "$0")")" || exit
for f in */*.frag */*.vert; do
    [ -e "$f" ] || continue
    [ "$f.qsb" -nt "$f" ] || /usr/lib/qt6/bin/qsb --glsl "300 es,330" --hlsl 50 --msl 12 -b -O -o "$f.qsb" "$f" 2>/dev/null || /usr/lib/qt6/bin/qsb --glsl "300 es,330" --hlsl 50 --msl 12 -O -o "$f.qsb" "$f" || exit
done
