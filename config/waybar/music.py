#!/usr/bin/env python3
"""The music on the bar: a drop of liquid that flows while a song plays and splits into a pause sign when it
is paused, then title and artist. Prints the text for Waybar's custom/music and draws the drop for its image
module. It follows the player's own messages, so changes show at once. The look of the text is in music.css."""
import fcntl
import html
import json
import math
import os
import re
import select
import signal
import subprocess
import sys
import time
from pathlib import Path

SIZE = 16
DROP = 5.7                  # half the width of the drop, roughly
SPEED = 5                   # seconds for the drop to go through all its shapes once
SIGN = 2.8, 9, 1, 2.5       # the pause sign's bars: width, height, corners, distance from the middle
FRAMES = 15                 # pictures a second while playing
CHANGE = 0.45               # seconds to turn into the pause sign
TITLE, ARTIST = 30, 24      # longest texts, in letters
SIGNAL = signal.SIGRTMIN + 9    # "signal": 9 in config.jsonc

HERE = Path(__file__).resolve().parent
RUN = Path(os.environ["XDG_RUNTIME_DIR"])
PICTURE, PLAYER = RUN / "bar-music.svg", RUN / "bar-music.player"
FIELDS = ("playerInstance", "status", "title", "artist", "album")
FORMAT = "\x1f".join("{{%s}}" % f for f in FIELDS)


def parent_bar():
    pid = os.getppid()
    while pid > 1:
        stat = Path(f"/proc/{pid}/stat").read_text()
        if "(waybar)" in stat:
            return pid
        pid = int(stat.rsplit(")", 1)[1].split()[1])
    return None


BAR = parent_bar()

# With two screens there are two copies of this script; only one of them draws
lock = open(RUN / "bar-music.lock", "w")
drawing = False


def may_draw():
    global drawing
    if not drawing:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            drawing = True
        except OSError:
            pass
    return drawing


# ---- The picture ----
def ink():                  # the colour theme/apps.py chose to stand out from the wallpaper
    found = dict(re.findall(r"@define-color (\w+) #(\w{6});", (HERE / "colors.css").read_text()))
    value = found.get("tune") or found.get("accent") or "ffffff"
    return "#" + value


def mix(a, b, k):
    return a + (b - a) * k


def ease(k):
    return k * k * (3 - 2 * k)


def bar_outline(n):         # one bar of the pause sign, from low on its inner side, around the outside, to the top
    w, h, r, _ = SIGN
    w, h = w / 2 - r, h / 2 - r
    pts = []
    for cx, cy, start in ((-w, h, 0), (w, h, 90), (w, -h, 180), (-w, -h, 270)):
        for i in range(9):  # the four corners; the straight sides join them
            a = math.radians(start + i * 11.25)
            pts.append((cx - r * math.cos(a), cy + r * math.sin(a)))
    ends = [math.dist(a, b) for a, b in zip(pts, pts[1:])]
    out, i, gone = [], 0, 0.0
    for j in range(n):      # evenly spread points
        want = sum(ends) * j / (n - 1)
        while i < len(ends) - 1 and gone + ends[i] < want:
            gone += ends[i]
            i += 1
        k = min(1, (want - gone) / ends[i]) if ends[i] else 0
        out.append((mix(pts[i][0], pts[i + 1][0], k), mix(pts[i][1], pts[i + 1][1], k)))
    return out


POINTS = 37                 # on the outside of each half of the drop
BAR_SHAPE = bar_outline(POINTS)


def draw(colour, k, t, full):
    """k runs from 0, one flowing drop, to 1, the pause sign; full from 0, a small drop, to 1."""
    m, a = SIZE / 2, 2 * math.pi * t / SPEED
    size = mix(0.4, 1, full)
    halves = []
    for side in (-1, 1):
        half = []
        for i, (x, y) in enumerate(BAR_SHAPE):
            b = math.pi / 2 - side * math.pi * i / (POINTS - 1)
            r = size * (DROP + 0.75 * math.sin(3 * b + a) + 0.5 * math.sin(2 * b - 2 * a) + 0.3 * math.sin(4 * b + 3 * a))
            half.append((m + mix(r * math.cos(b), side * (SIGN[3] + x), k), m + mix(r * math.sin(b), y, k)))
        halves.append(half)
    shapes = halves if k > 0 else [halves[0] + halves[1][::-1]]
    path = "".join("M" + "L".join(f"{x:.2f} {y:.2f}" for x, y in shape) + "Z" for shape in shapes)
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="{SIZE}" height="{SIZE}"><path d="{path}" fill="{colour}"/>'
    if k < 0.08:            # the light on its surface
        b, r = -2.5 + 0.25 * math.sin(a), 3.6 * size
        svg += (f'<path d="M{m + r * math.cos(b):.2f} {m + r * math.sin(b):.2f}A{r:.2f} {r:.2f} 0 0 1 '
                f'{m + r * math.cos(b + 1.1):.2f} {m + r * math.sin(b + 1.1):.2f}" fill="none" stroke="#fff" '
                f'stroke-width="{1.1 * size:.2f}" stroke-linecap="round" opacity="{0.6 - 7.5 * k:.2f}"/>')
    new = PICTURE.with_suffix(".new")
    new.write_text(svg + "</svg>")
    new.replace(PICTURE)


scene = None                # what to draw: playing or not, colour
shown = None
rest, full, leaving = 1.0, 1.0, False   # rest: 0 flowing, 1 paused
clock, ticked = 0.0, 0.0    # clock: seconds flowed


def show_picture(song):
    global scene, rest
    if not may_draw():
        return
    if song:
        new = song["status"] == "Playing", ink()
        PLAYER.write_text(song["playerInstance"])
        if scene is None:       # nothing was there: no need to turn into anything
            rest = 0.0 if new[0] else 1.0
        scene = new
    else:
        scene = None
        PLAYER.unlink(missing_ok=True)
    tick()


def toward(value, goal, step):
    return min(goal, value + step) if value < goal else max(goal, value - step)


def tick():
    """Draws the next moment, if it looks any different from the last."""
    global shown, rest, full, clock, ticked
    if not drawing:
        return
    now = time.monotonic()
    passed, ticked = min(0.1, now - ticked), now
    if scene:
        playing, colour = scene
        rest = toward(rest, 0 if playing else 1, passed / CHANGE)
        full = toward(full, 0 if leaving else 1, passed / 0.2)
        if playing:
            clock += passed
        state = (colour, ease(rest), clock, ease(full)) if rest < 1 else (colour, 1, 0, 1)
        if state != shown or not PICTURE.exists():
            shown = None
            draw(*state)
    else:
        state = None
        PICTURE.unlink(missing_ok=True)
    if state != shown and BAR:
        os.kill(BAR, SIGNAL)
    shown = state


def pause_between():
    """Seconds until the picture needs drawing again."""
    if not (drawing and scene):
        return 1
    if rest != (0 if scene[0] else 1) or (full < 1 and scene[0]):
        return 1 / 30
    return 1 / FRAMES if scene[0] else 1


# ---- The text ----
def short(text, most):
    # "Song (feat. Someone) - Remastered 2011" is just "Song"
    plain = re.sub(r"\s*[(\[](feat|ft|with|prod|official|remaster|lyric|audio|video)[^)\]]*[)\]]"
                   r"|\s+-\s+[^-]*\b(remaster|version|edit|mix)[^-]*$", "", text, flags=re.I).strip() or text
    return plain if len(plain) <= most else plain[:most - 1].rstrip() + "…"


def words(song):
    if not song or not (song["title"] or song["artist"]):
        return "", ""
    title, artist = song["title"] or song["artist"], song["artist"] if song["title"] else ""
    text = f"<span font_weight='600'>{html.escape(short(title, TITLE))}</span>"
    if artist:
        text += f"<span alpha='80%'>   {html.escape(short(artist, ARTIST))}</span>"
    return text, html.escape("\n".join(filter(None, (song["title"], song["artist"], song["album"]))))


said = (None, None, None)


def say(text, tip, state):
    global said
    if (text, tip, state) != said:
        print(json.dumps({"text": text, "tooltip": tip, "class": state}), flush=True)
        said = (text, tip, state)


def show(song):
    global leaving
    text, tip = words(song)
    state = "playing" if song and song["status"] == "Playing" else "paused"
    if said[0] and text != said[0]:     # fade the old song out before the new one comes in
        say(said[0], said[1], "leaving")
        leaving = True      # and let the drop shrink
        for _ in range(6):
            time.sleep(1 / 30)
            tick()
        leaving = False
    show_picture(song if text else None)
    say(text, tip, state)


# ---- The players ----
players, latest = {}, None


def current():
    playing = [p for p in players.values() if p["status"] == "Playing"]
    if latest in players and (not playing or players[latest]["status"] == "Playing"):
        return players[latest]
    return (playing or list(players.values()) or [None])[0]


def prune():
    alive = subprocess.run(["playerctl", "-l"], capture_output=True, text=True).stdout.split()
    for name in [n for n in players if n not in alive]:
        del players[name]


def follow():
    global latest
    feed = subprocess.Popen(["playerctl", "-a", "-F", "metadata", "--format", FORMAT],
                            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    try:
        left, checked, looked = b"", time.monotonic(), 0.0
        while True:
            ready, _, _ = select.select([feed.stdout], [], [], pause_between())
            if os.getppid() == 1:
                sys.exit()
            if time.monotonic() - checked > 0.8:  # has a player closed without a word?
                checked = time.monotonic()
                prune()
            if ready:
                data = os.read(feed.stdout.fileno(), 65536)
                if not data:
                    return
                *lines, left = (left + data).split(b"\n")
                for line in lines:
                    values = line.decode(errors="replace").split("\x1f")
                    if len(values) != len(FIELDS):
                        prune()         # an empty line: a player has closed
                        continue
                    song = dict(zip(FIELDS, values))
                    if song["status"] == "Stopped":
                        players.pop(song["playerInstance"], None)
                        continue
                    players[song["playerInstance"]] = song
                    if song["status"] == "Playing" or latest not in players:
                        latest = song["playerInstance"]
            if ready or time.monotonic() - looked > 0.8:
                looked = time.monotonic()
                show(current())
            else:
                tick()
    finally:
        feed.kill()


signal.signal(signal.SIGTERM, lambda *_: sys.exit())
say("", "", "paused")
while True:
    follow()
    players.clear()
    show(None)
    time.sleep(2)
