#!/usr/bin/env python3
"""Draws the bar's Wi-Fi, volume, brightness and battery icons: icons/status/*.svg and status.css.
One family: the same line weight, and every icon is a gauge, faint where empty and solid where full.
Run it again after changing a number here. The levels are named in config.jsonc ("states")."""
import math
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
WEIGHT = 2                  # thickness of the lines, before they are made small
FAINT = 0.26                # strength of the empty part
SIZE = 12                   # Wi-Fi, volume and brightness; the battery keeps its own size
MELT = 0.3                  # seconds to melt from one level to the next
LEVELS = range(0, 101, 10)

icons = HERE / "icons/status"
icons.mkdir(exist_ok=True)
for old in icons.glob("*-symbolic.svg"):
    old.unlink()


# ---- Shapes. Only fills: the bar recolours those, not strokes ----
def path(d, strength=1.0, kind=""):
    return f'<path{f" class={chr(34)}{kind}{chr(34)}" if kind else ""} fill-rule="evenodd" fill-opacity="{strength:.2f}" d="{d}"/>'


def at(cx, cy, r, degrees):  # 0 is up, clockwise
    a = math.radians(degrees)
    return f"{cx + r * math.sin(a):.3f} {cy - r * math.cos(a):.3f}"


def arc(cx, cy, r, a, b, w=WEIGHT):  # part of a ring with round ends
    o, i, e = r + w / 2, r - w / 2, w / 2
    return (f"M{at(cx, cy, o, a)}A{o} {o} 0 0 1 {at(cx, cy, o, b)}A{e} {e} 0 0 1 {at(cx, cy, i, b)}"
            f"A{i} {i} 0 0 0 {at(cx, cy, i, a)}A{e} {e} 0 0 1 {at(cx, cy, o, a)}Z")


def line(x0, y0, x1, y1, w=WEIGHT):  # with round ends
    d, e = math.hypot(x1 - x0, y1 - y0), w / 2
    nx, ny = (y1 - y0) / d * e, -(x1 - x0) / d * e
    return (f"M{x0 + nx:.3f} {y0 + ny:.3f}L{x1 + nx:.3f} {y1 + ny:.3f}A{e} {e} 0 0 1 {x1 - nx:.3f} {y1 - ny:.3f}"
            f"L{x0 - nx:.3f} {y0 - ny:.3f}A{e} {e} 0 0 1 {x0 + nx:.3f} {y0 + ny:.3f}Z")


def disc(cx, cy, r):
    return f"M{cx - r} {cy}A{r} {r} 0 1 1 {cx + r} {cy}A{r} {r} 0 1 1 {cx - r} {cy}Z"


def box(x, y, w, h, r):
    r = min(r, w / 2, h / 2)
    return (f"M{x + r} {y}H{x + w - r}A{r} {r} 0 0 1 {x + w} {y + r}V{y + h - r}A{r} {r} 0 0 1 {x + w - r} {y + h}"
            f"H{x + r}A{r} {r} 0 0 1 {x} {y + h - r}V{y + r}A{r} {r} 0 0 1 {x + r} {y}Z")


def soft(points, r):        # a polygon with rounded corners
    d = ""
    for i, (x, y) in enumerate(points):
        ends = []
        for px, py in (points[i - 1], points[(i + 1) % len(points)]):
            far = math.hypot(px - x, py - y)
            t = min(r / far, 0.5)
            ends.append(f"{x + (px - x) * t:.3f} {y + (py - y) * t:.3f}")
        d += f"{'L' if d else 'M'}{ends[0]}Q{x} {y} {ends[1]}"
    return d + "Z"


def save(name, *parts, w=16):
    (icons / f"{name}-symbolic.svg").write_text(
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="16" viewBox="0 0 {w} 16">{"".join(parts)}</svg>\n')


def lit(level, i, n):       # strength of part i of n: each one brightens before the next begins
    return FAINT + (1 - FAINT) * min(1, max(0, level / 100 * n - i))


# ---- Wi-Fi: a dot and two waves, few and bold so they stay clear when small ----
WAVES = [arc(8, 12.6, r, -44, 44) for r in (4.7, 8.9)]
DOT = disc(8, 12.3, 1.6)
CROSS = path(line(11.3, 10.3, 14.3, 13.3)) + path(line(14.3, 10.3, 11.3, 13.3))
for level in LEVELS:
    # a signal of 80 is already as good as it gets
    save(f"wifi{level}", path(DOT), *(path(d, lit(level / 0.8, i, 2)) for i, d in enumerate(WAVES)))
quiet = [path(DOT, FAINT)] + [path(d, FAINT) for d in (WAVES[0], *WAVES[1:])]
save("wifi-lost", path(DOT, FAINT), *(path(arc(8, 12.6, r, -44, b), FAINT) for r, b in ((4.7, 14), (8.9, 44))), CROSS)
save("wifi-off", *quiet)
save("wired", path(box(5.4, 2.4, 5.2, 4, 1.2)), path(box(1.6, 9.6, 5.2, 4, 1.2)), path(box(9.2, 9.6, 5.2, 4, 1.2)),
     path("M7.35 6.3H8.65V7.4H12.4V9.7H11.1V8.6H4.9V9.7H3.6V7.4H7.35Z"))

# ---- Volume: a speaker and two waves ----
SPEAKER = soft([(0.9, 5.6), (3.3, 5.6), (6.9, 2.5), (6.9, 13.5), (3.3, 10.4), (0.9, 10.4)], 1.1)
SOUND = [arc(5.6, 8, r, 90 - a, 90 + a) for r, a in ((4.6, 36), (8.4, 43))]
for level in LEVELS:
    save(f"volume{level}", path(SPEAKER), *(path(d, lit(level, i, 2)) for i, d in enumerate(SOUND)))
save("volume-off", path(SPEAKER, 0.55), path(line(9.6, 6, 13.6, 10)), path(line(13.6, 6, 9.6, 10)))

# ---- Brightness: a sun that grows, its rays lit one after another ----
for level in LEVELS:
    rays = [f"M{at(8, 8, 0, 0)}" for _ in range(8)]
    for i in range(8):
        a = math.radians(i * 45)
        s, c = math.sin(a), -math.cos(a)
        rays[i] = line(8 + 5.6 * s, 8 + 5.6 * c, 8 + 6.9 * s, 8 + 6.9 * c, 1.8)
    save(f"sun{level}", path(disc(8, 8, 2.7 + 0.8 * level / 100)), *(path(d, lit(level, i, 8)) for i, d in enumerate(rays)))

# ---- Battery: the real charge, to the pixel ----
SHELL = box(0, 4, 13, 7, 2.3) + box(1.2, 5.2, 10.6, 4.6, 1.2)
NUB = "M13.8 6.2A1.4 1.4 0 0 1 13.8 8.8Z"
BOLT = [(7.9, 2), (3.1, 8.2), (5.8, 8.2), (5.1, 13), (9.9, 6.8), (7.2, 6.8)]
halo = "".join(path(line(*p, *q, 1.6), 1, "success") for p, q in zip(BOLT, BOLT[1:] + BOLT[:1]))
for level in range(5, 101, 5):
    charge = box(2, 6, round(max(1.6, 9 * level / 100), 2), 3, 0.9)
    body = [path(SHELL, 0.82), path(NUB, 0.82), path(charge)]
    save(f"battery{level}", *body, w=16)
    save(f"charging{level}", *body[:2], path(charge, 0.5), halo,    # softer, so the bolt stands out
         path(soft(BOLT, 0.5)), w=16)

# ---- The bar's rules ----
image = lambda name: f'background-image: -gtk-recolor(url("icons/status/{name}-symbolic.svg"), success @accent);'
css = f"""/* Written by status-icons.py: the Wi-Fi, volume, brightness and battery icons */
window#waybar #network, window#waybar #pulseaudio, window#waybar #backlight, window#waybar #battery {{
  min-width: {SIZE}px;
  margin: 2px 0;
  padding: 0 7px;
  border-radius: 7px;
  background-repeat: no-repeat;
  background-position: 50% 50%;
  background-size: {SIZE}px {SIZE}px;
  transition: background-image {MELT}s ease-out, background-color 0.18s ease-out, color {MELT}s ease-out;
}}
window#waybar #network {{ {image("wifi-off")} }}
window#waybar #pulseaudio {{ {image("volume0")} }}
window#waybar #backlight {{ {image("sun0")} }}
window#waybar #battery {{
  {image("battery100")}
  background-position: 7px 50%;
  background-size: 16px 16px;
  min-width: 0;
  padding: 0 8px 0 26px;
  font-family: 'Outfit', 'Adwaita Sans', sans-serif;
  font-size: 9.5px;
  font-weight: 600;
  font-feature-settings: "tnum";
}}
"""
for module, icon in (("network", "wifi"), ("pulseaudio", "volume"), ("backlight", "sun")):
    css += "".join(f"window#waybar #{module}.l{v} {{ {image(f'{icon}{v}')} }}\n" for v in LEVELS)
for kind, icon in (("", "battery"), (".charging", "charging"), (".plugged", "charging")):
    css += "".join(f"window#waybar #battery{kind}.l{v} {{ {image(f'{icon}{v}')} }}\n" for v in range(5, 101, 5))
css += "".join(f"window#waybar #network.{state} {{ {image(icon)} }}\n" for state, icon in
               (("ethernet", "wired"), ("disconnected", "wifi-lost"), ("disabled", "wifi-off")))
css += f"window#waybar #pulseaudio.muted {{ {image('volume-off')} }}\n"
css += ("window#waybar #network.disconnected, "
        + ", ".join(f"window#waybar #battery.l{v}:not(.charging):not(.plugged)" for v in range(5, 31, 5))
        + " { color: mix(@red, #5a0010, 0.8); } /* a red dark enough to read on the accent */\n")
# ONLY_BATTERY: the other three use the original font symbols
rules = re.findall(r"[^{}]+\{[^{}]*\}", css.split("*/", 1)[1])
keep = [r.strip().replace("window#waybar #network.disconnected, ", "") for r in rules if "#battery" in r]
keep[0] = keep[0].replace("window#waybar #network, window#waybar #pulseaudio, window#waybar #backlight, ", "")
(HERE / "status.css").write_text("/* Written by status-icons.py: the battery icon */\n" + "\n".join(keep) + "\n")
