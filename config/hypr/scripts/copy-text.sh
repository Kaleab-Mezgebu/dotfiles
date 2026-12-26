#!/usr/bin/env bash
# Copies the words in a part of the screen: from a picture, a film or an error window.
# Other languages: install tesseract-data-deu, for example. All installed ones are used.
command -v tesseract >/dev/null || { notify-send "Copying text from the screen needs tesseract" "sudo pacman -S tesseract tesseract-data-eng"; exit 1; }
where=$(slurp) || exit 0                # cancelled
languages=$(tesseract --list-langs 2>/dev/null | sed 1d | grep -vx osd | paste -sd+)
# Small letters are read much better when enlarged
text=$(grim -s 3 -g "$where" - | tesseract - - -l "${languages:-eng}" 2>/dev/null | sed 's/[[:space:]]*$//' | cat -s)
if [ -n "${text//[[:space:]]/}" ]; then
    wl-copy <<< "$text"
    notify-send -a "Copy text" "Text copied" "$(head -c 200 <<< "$text")"
else
    notify-send -a "Copy text" "No text found there"
fi
