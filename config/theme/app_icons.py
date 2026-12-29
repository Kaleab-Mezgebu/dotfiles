#!/usr/bin/env python3
"""The icons of the small apps, in the colours of the theme: each one shows the idea of its app.
They are drawn again when the theme changes. python3 app_icons.py does it by hand."""
import json
import math
import os
from pathlib import Path

DATA = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
OUT = DATA / "icons/hicolor/scalable/apps"          # every icon theme looks here too


def rgb(text):
    return [int(text[i:i + 2], 16) for i in (1, 3, 5)]


def mix(a, b, part):
    return "#" + "".join(f"{round(x + (y - x) * part):02x}" for x, y in zip(rgb(a), rgb(b)))


def ring(count, inner, outer, wave):
    """The face of a recording: lines around a middle, as long as the sound is loud."""
    lines = ""
    for n in range(count):
        a, long = n / count * math.tau - math.pi / 2, inner + (outer - inner) * wave(n / count)
        lines += f"M{32 + math.cos(a) * inner:.1f} {32 + math.sin(a) * inner:.1f}L{32 + math.cos(a) * long:.1f} {32 + math.sin(a) * long:.1f}"
    return lines


def draw(colors):
    bg, accent, ink = colors["bg"], colors["accent"], colors["text"]
    light = sum(rgb(bg)) > 382
    top, low = mix(bg, accent, 0.34), mix(bg, accent, 0.18)             # the tile
    bright, soft = mix(accent, ink if light else "#ffffff", 0.55), mix(bg, accent, 0.62)
    deep = mix(bg, accent, 0.1)
    red = colors.get("red", "#e78284")
    hill = '<path fill="{}" d="M0 {}C14 {} 22 {} 34 {}S54 {} 64 {}V64H0Z"/>'

    def rows(*all):
        return "".join(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{c}"/>' for x, y, w, h, r, c in all)
    art = {
        # Four keys, and the one that answers
        "calculator": rows((14, 14, 16, 16, 5, soft), (34, 14, 16, 16, 5, soft), (14, 34, 16, 16, 5, soft), (34, 34, 16, 16, 5, accent))
        + f'<path stroke="{deep}" stroke-width="2.6" stroke-linecap="round" d="M38.5 40h7M38.5 44.5h7"/>',
        # The sun is the clock
        "clock": f'<circle cx="32" cy="29" r="16.5" fill="{accent}"/><path fill="none" stroke="{deep}" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round" d="M32 19v10l7 4.5"/>'
        + hill.format(soft, 46, 41, 41, 45, 47, 42) + hill.format(mix(bg, accent, 0.4), 54, 49, 52, 52, 49, 52),
        "weather": f'<circle cx="41" cy="24" r="10.5" fill="{accent}"/><path fill="{bright}" d="M22 47a9.5 9.5 0 0 1-1-18.9A13 13 0 0 1 45.6 31.6 7.8 7.8 0 0 1 45 47Z"/>',
        # A sheet with one line done
        "notes": f'<path fill="{bright}" d="M20 11h17l11 11v26a5 5 0 0 1-5 5H20a5 5 0 0 1-5-5V16a5 5 0 0 1 5-5Z"/><path fill="{soft}" d="M37 11l11 11H40a3 3 0 0 1-3-3Z"/>'
        + f'<circle cx="24" cy="31" r="4.4" fill="{mix(bg, accent, 0.45)}"/><path fill="none" stroke="{bright}" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" d="M22 31.2l1.5 1.5 2.7-3"/>'
        + f'<circle cx="24" cy="43" r="3.6" fill="none" stroke="{mix(bg, accent, 0.45)}" stroke-width="1.7"/><path stroke="{mix(bg, accent, 0.45)}" stroke-width="2.6" stroke-linecap="round" d="M32 31h9M32 43h7"/>',
        # A month, and the day that counts
        "calendar": f'<rect x="12" y="13" width="40" height="39" rx="8" fill="{bright}"/><path fill="{soft}" d="M20 13h24a8 8 0 0 1 8 8v3H12v-3a8 8 0 0 1 8-8Z"/>'
        + rows(*[(17.5 + 11 * x, 28.5 + 10.5 * y, 7, 7, 2, mix(bg, accent, 0.72)) for y in range(2) for x in range(3) if (x, y) != (1, 1)])
        + f'<circle cx="32" cy="42.5" r="6.4" fill="{red}"/>',
        # Two prints, one on the other
        "photos": f'<rect x="19" y="13" width="32" height="32" rx="6" fill="{soft}" transform="rotate(9 35 29)"/>'
        f'<clipPath id="p"><rect x="13" y="19" width="33" height="33" rx="6"/></clipPath><g clip-path="url(#p)"><path fill="{bright}" d="M13 19h33v33H13Z"/><circle cx="36" cy="28" r="4.2" fill="{accent}"/>'
        f'<path fill="{mix(bg, accent, 0.72)}" d="M13 44l9-11 9 11 5-6 10 11v5H13Z"/><path fill="{mix(bg, accent, 0.45)}" d="M13 49l9-6 12 9H13Z"/></g>',
        "recorder": f'<path stroke="{accent}" stroke-width="2" stroke-linecap="round" d="{ring(40, 13.5, 23, lambda t: (1, .5, .78, .42, .9, .55, .72, .45)[round(t * 40) % 8])}"/><circle cx="32" cy="32" r="8" fill="{red}"/>',
        "camera": f'<path fill="{soft}" d="M25 15h14l3.5 5H48a6 6 0 0 1 6 6v18a6 6 0 0 1-6 6H16a6 6 0 0 1-6-6V26a6 6 0 0 1 6-6h5.500Z"/><circle cx="32" cy="34.5" r="11" fill="{bright}"/><circle cx="32" cy="34.5" r="7.6" fill="{deep}"/><circle cx="32" cy="34.5" r="4" fill="{accent}"/><circle cx="29.4" cy="31.8" r="1.7" fill="{bright}"/>',
        "settings": f'<path stroke="{soft}" stroke-width="4" stroke-linecap="round" d="M14 21h36M14 32h36M14 43h36"/><circle cx="41" cy="21" r="5.6" fill="{accent}"/><circle cx="24" cy="32" r="5.6" fill="{bright}"/><circle cx="36" cy="43" r="5.6" fill="{accent}"/>',
        "files": f'<path fill="{soft}" d="M17 15h9.500a5 5 0 0 1 3.7 1.700L32.5 19H47a6 6 0 0 1 6 6v14H11V21a6 6 0 0 1 6-6Z"/><rect x="11" y="24" width="42" height="26" rx="6" fill="{accent}"/>',
        # One key of the keyboard
        "shortcuts": f'<rect x="13" y="14" width="38" height="38" rx="10" fill="{soft}"/><rect x="13" y="12" width="38" height="34" rx="10" fill="{accent}"/><path stroke="{deep}" stroke-width="4" stroke-linecap="round" d="M36 21.500l-8 15"/>',
        # The computer, on your phone
        "away": f'<rect x="20" y="10" width="24" height="44" rx="6.5" fill="{bright}"/><rect x="23" y="14" width="18" height="34" rx="3" fill="{deep}"/><path fill="none" stroke="{accent}" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" d="M27 23l4 4-4 4M33 32h4"/><circle cx="32" cy="51" r="1.2" fill="{deep}"/>',
    }
    head = (f'<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64"><linearGradient id="t" x2="0" y2="1"><stop stop-color="{top}"/><stop offset="1" stop-color="{low}"/></linearGradient>'
            f'<clipPath id="c"><rect x="4" y="4" width="56" height="56" rx="15"/></clipPath><rect x="4" y="4" width="56" height="56" rx="15" fill="url(#t)"/><g clip-path="url(#c)">')
    return {name: head + drawing + "</g></svg>\n" for name, drawing in art.items()}


def build(colors):
    OUT.mkdir(parents=True, exist_ok=True)
    for name, svg in draw(colors).items():
        file = OUT / f"desktop-{name}.svg"
        if not file.exists() or file.read_text(errors="replace") != svg:
            part = file.with_suffix(".part")
            part.write_text(svg)
            part.replace(file)


if __name__ == "__main__":
    build(json.loads((Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "theme/current.json").read_text())["colors"])
