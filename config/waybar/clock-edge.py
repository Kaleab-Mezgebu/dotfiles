#!/usr/bin/env python3
"""Draws the bar clock and its border line: icons/edge/*.svg and clock.css.
The line stands a little away from the clock, and fills with light over each minute:
empty at :00, half way at :30, all the way round at :59. clock.sh says which second it is.
Run it again after changing a number here."""
import math
from pathlib import Path

HERE = Path(__file__).resolve().parent
CAP = 22                    # width of each curved end, and the height of the bar
THICK, GAP = 1.5, 1.7       # the line, and the space between it and the clock
FAINT = 0.35                # strength of the line where the light has not reached
LIGHT = 0.8                 # how far the lit line goes from the theme's accent towards white
GLIDE = 0.45                # seconds the line takes to reach its next place
MIDDLE = 82                 # usual length of the straight part

icons = HERE / "icons/edge"
icons.mkdir(exist_ok=True)
for old in icons.glob("*-symbolic.svg"):
    old.unlink()


def curve(points, n=40):    # a cubic
    a, b, c, d = points
    return [tuple((1-t)**3*p + 3*(1-t)**2*t*q + 3*(1-t)*t*t*r + t**3*s for p, q, r, s in zip(a, b, c, d))
            for t in (i / n for i in range(n + 1))]


# The outer edge, the same curve as the workspaces and icons: shoulder, side, corner, bottom
EDGE = (curve(((0, 0), (6.3, 0), (9, 2.7), (9, 9))) + [(9, 10.5), (9, 12)]
        + curve(((9, 12), (9, 18.67), (12.33, 22), (19, 22)))[1:] + [(20.5, 22), (CAP, 22)])


def inside(by):             # the outer edge, moved inwards
    moved = []
    for i, (x, y) in enumerate(EDGE):
        (x0, y0), (x1, y1) = EDGE[max(0, i-1)], EDGE[min(len(EDGE)-1, i+1)]
        d = math.hypot(x1-x0, y1-y0)
        moved.append((x + (y1-y0) / d * by, y - (x1-x0) / d * by))
    return moved


OUTER, INNER = EDGE, inside(THICK)
AT = [0]
for p, q in zip(EDGE, EDGE[1:]):
    AT.append(AT[-1] + math.dist(p, q))
LENGTH = AT[-1]


def piece(a, b):            # the line from a to b, measured along the edge
    a, b = max(0, a), min(LENGTH, b)
    if b - a < 0.05:
        return "M0 0Z"

    def point(line, v):
        i = next((i for i in range(1, len(AT)) if AT[i] >= v - 1e-9), len(AT) - 1)
        t = (v - AT[i-1]) / (AT[i] - AT[i-1])
        return tuple(p + (q - p) * t for p, q in zip(line[i-1], line[i]))
    spots = [a] + [v for v in AT if a < v < b] + [b]
    return draw([point(OUTER, v) for v in spots] + [point(INNER, v) for v in reversed(spots)])


def draw(points):
    return "M" + "L".join(f"{x:.2f} {y:.2f}" for x, y in points) + "Z"


def svg(name, path, flip, strength=1):
    turn = f' transform="translate({CAP} 0) scale(-1 1)"' if flip else ""
    (icons / f"{name}-symbolic.svg").write_text(
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{CAP}" height="{CAP}" viewBox="0 0 {CAP} {CAP}">'
        f'<path class="success" fill-opacity="{strength}"{turn} d="{path}"/></svg>\n')


body = [(x, y) for x, y in inside(THICK + GAP) if y >= 0]
for side in "lr":
    svg(side + "-clock", draw([(body[0][0], 0)] + body + [(CAP, 0)]), side == "r")
    svg(side + "-line", piece(0, LENGTH), side == "r", FAINT)

image = lambda name, colour="@accent": f'-gtk-recolor(url("icons/edge/{name}-symbolic.svg"), success {colour})'
lit = f"mix(@accent, #ffffff, {LIGHT})"
flat = lambda colour: f"linear-gradient({colour}, {colour})"
still = ", ".join([image("l-line"), image("r-line"), flat(f"alpha(@accent, {FAINT})"),
                   image("l-clock"), image("r-clock"), flat("@accent")])
cap, floor = f"{CAP}px {CAP}px", CAP - THICK - GAP


def moment(second):         # the line is bright from the left end up to this second
    whole = 2 * LENGTH + MIDDLE
    head = whole * second / 60
    svg(f"l{second}", piece(0, head), False)
    svg(f"r{second}", piece(whole - head, LENGTH), True)    # the right end is the left one mirrored
    wide = min(1, max(0, (head - LENGTH) / MIDDLE))
    return (f"background-image: {image(f'l{second}', lit)}, {image(f'r{second}', lit)}, {flat(lit)}, {still}; "
            f"background-size: {cap}, {cap}, {wide * 100:.2f}% {THICK}px, {cap}, {cap}, 100% {THICK}px, {cap}, {cap}, 100% {floor}px;")


css = f"""/* Written by clock-edge.py: the bar clock and the border line that fills over each minute */
window#waybar #custom-time {{
  padding: 0 {CAP}px {THICK + GAP:.0f}px;
  background-color: transparent;
  background-repeat: no-repeat;
  background-origin: {", ".join(["border-box, border-box, content-box"] * 3)};
  background-position: 0 0, 100% 0, 0 {CAP - THICK}px, 0 0, 100% 0, 0 {CAP - THICK}px, 0 0, 100% 0, 0 0;
  {moment(0)}
  transition: background-image {GLIDE}s ease-out, background-size {GLIDE}s ease-out;
}}
"""
# clock.sh names the second: .s1 to .s59
for second in range(1, 60):
    css += f"window#waybar #custom-time.s{second} {{ {moment(second)} }}\n"
(HERE / "clock.css").write_text(css)
