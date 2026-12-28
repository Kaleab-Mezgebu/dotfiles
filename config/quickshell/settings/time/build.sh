#!/usr/bin/env bash
# Prepares the glasses and the moons (shaders) after a change to them. The finished ones are included.
cd "$(dirname "$(readlink -f "$0")")" || exit
for f in *.frag; do
    [ "$f.qsb" -nt "$f" ] || /usr/lib/qt6/bin/qsb --glsl "300 es,330" --hlsl 50 --msl 12 -O -o "$f.qsb" "$f" || exit
done
