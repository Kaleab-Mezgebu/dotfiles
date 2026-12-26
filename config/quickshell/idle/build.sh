#!/usr/bin/env bash
# Prepares the small light programs (shaders) after a change to them.
cd "$(dirname "$(readlink -f "$0")")/shaders" || exit
[ -x /usr/lib/qt6/bin/qsb ] || exit 0       # the finished ones are included; changing them needs qt6-shadertools
for f in *.frag; do
    [ "$f.qsb" -nt "$f" ] && [ "$f.qsb" -nt _head.glsl ] && continue
    cat _head.glsl "$f" > "/tmp/idle-$$.frag"
    /usr/lib/qt6/bin/qsb --glsl "300 es,330" --hlsl 50 --msl 12 -O -o "$f.qsb" "/tmp/idle-$$.frag" > "/tmp/idle-$$.log" 2>&1 || { echo "$f:"; cat "/tmp/idle-$$.log"; }
done
rm -f "/tmp/idle-$$".*
