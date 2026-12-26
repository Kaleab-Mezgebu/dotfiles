"""Wallpaper -> palette. Standard library + ffmpeg only.

Colours are built in OKLCH (lightness, chroma, hue), where equal lightness
numbers look equally bright, so text stays readable for any wallpaper hue.
"""
import math
import subprocess

SAMPLE = 72          # pixels per side used for analysis
THUMB_W = 960

# Upper hue bound (OKLCH degrees) -> category.
HUES = [(34, "Red"), (52, "Coral"), (76, "Orange"), (108, "Gold"), (132, "Lime"),
        (158, "Green"), (192, "Mint"), (214, "Teal"), (244, "Sky"), (274, "Blue"),
        (298, "Indigo"), (324, "Purple"), (352, "Pink"), (361, "Red")]
CATEGORIES = list(dict.fromkeys(name for _, name in HUES)) + ["Mono"]


def _lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


LIN = [_lin(i / 255) for i in range(256)]


def rgb_to_oklab(r, g, b):
    r, g, b = LIN[r], LIN[g], LIN[b]
    l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ** (1 / 3)
    m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ** (1 / 3)
    s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ** (1 / 3)
    return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


def oklch_hex(L, C, h):
    """OKLCH -> #rrggbb, lowering chroma until the colour fits in sRGB."""
    a, b = math.cos(math.radians(h)), math.sin(math.radians(h))
    while True:
        l = (L + 0.3963377774 * C * a + 0.2158037573 * C * b) ** 3
        m = (L - 0.1055613458 * C * a - 0.0638541728 * C * b) ** 3
        s = (L - 0.0894841775 * C * a - 1.2914855480 * C * b) ** 3
        rgb = (4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
               -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
               -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)
        if C <= 0 or all(-0.001 <= c <= 1.001 for c in rgb):
            break
        C = max(0, C - 0.005)
    out = []
    for c in rgb:
        c = min(1, max(0, c))
        c = 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055
        out.append(round(c * 255))
    return "#%02x%02x%02x" % tuple(out)


def hue_gap(a, b):
    d = abs(a - b) % 360
    return min(d, 360 - d)


def toward(h, target, amount):
    """Rotate hue h a fraction of the way to target, the short way round."""
    return (h + ((target - h + 180) % 360 - 180) * amount) % 360


def read_pixels(path, thumb):
    """One ffmpeg pass: writes the thumbnail and returns raw RGB samples."""
    out = subprocess.run(
        ["ffmpeg", "-nostdin", "-loglevel", "error", "-y", "-threads", "1", "-i", path,
         "-filter_complex",
         f"[0:v]split[a][b];"
         f"[a]scale={THUMB_W}:-2:flags=area[t];"
         f"[b]scale={SAMPLE}:{SAMPLE}:flags=area,format=rgb24[s]",
         "-map", "[t]", "-frames:v", "1", "-q:v", "4", thumb,
         "-map", "[s]", "-frames:v", "1", "-f", "rawvideo", "-"],
        capture_output=True, timeout=120)
    if len(out.stdout) < SAMPLE * SAMPLE * 3:
        raise ValueError(out.stderr.decode(errors="replace").strip()[-200:] or "unreadable image")
    return out.stdout


def analyse(raw):
    """Dominant hue, a second distinct hue, their chroma, and how colourful it is."""
    bins, chroma = [0.0] * 36, [0.0] * 36
    coloured = total = 0
    for i in range(0, SAMPLE * SAMPLE * 3, 3):
        L, a, b = rgb_to_oklab(raw[i], raw[i + 1], raw[i + 2])
        C = math.hypot(a, b)
        total += 1
        # Near-black and near-white pixels carry unreliable hues.
        if C < 0.03 or L < 0.12 or L > 0.97:
            continue
        coloured += 1
        k = int(math.degrees(math.atan2(b, a)) % 360 // 10)
        bins[k] += C
        chroma[k] += C * C
    smooth = [bins[i - 1] * 0.5 + bins[i] + bins[(i + 1) % 36] * 0.5 for i in range(36)]

    def peak(allowed):
        k = max(allowed, key=lambda i: smooth[i])
        near = [(k - 1) % 36, k, (k + 1) % 36]
        weight = sum(bins[i] for i in near) or 1e-9
        x = sum(bins[i] * math.cos(math.radians(i * 10 + 5)) for i in near)
        y = sum(bins[i] * math.sin(math.radians(i * 10 + 5)) for i in near)
        return math.degrees(math.atan2(y, x)) % 360, sum(chroma[i] for i in near) / weight, weight

    if coloured / total < 0.04:
        return {"mono": True, "h1": 270.0, "h2": 270.0, "c": 0.0}
    h1, c1, w1 = peak(range(36))
    far = [i for i in range(36) if hue_gap(i * 10 + 5, h1) >= 45]
    h2, _, w2 = peak(far)
    if w2 < w1 * 0.12:
        h2 = (h1 + 40) % 360          # no real second colour: use a neighbour
    return {"mono": False, "h1": h1, "h2": h2, "c": c1}


def build(info):
    h1, h2, mono = info["h1"], info["h2"], info["mono"]
    tint = 0.004 if mono else min(0.026, 0.012 + info["c"] * 0.12)
    c = 0.0 if mono else min(0.125, max(0.07, info["c"]))

    def ansi(h, L=0.76):
        # Keep red red and green green, but lean them toward the wallpaper.
        return oklch_hex(L, 0.075 if mono else 0.115, h if mono else toward(h, h1, 0.12))

    p = {
        "bg": oklch_hex(0.215, tint, h1),
        "raised": oklch_hex(0.25, tint, h1),
        "hover": oklch_hex(0.295, tint * 1.1, h1),
        "line": oklch_hex(0.40, tint * 1.3, h1),
        "muted": oklch_hex(0.68, tint * 1.5, h1),
        "text": oklch_hex(0.895, tint, h1),
        "accent": oklch_hex(0.82, c, h1),
        "accent2": oklch_hex(0.81, c * 0.8, h2),
        "red": ansi(22), "green": ansi(145, 0.80), "yellow": ansi(88, 0.83),
        "blue": ansi(255), "magenta": ansi(325), "cyan": ansi(200, 0.80),
    }
    category = "Mono" if mono else next(name for top, name in HUES if h1 < top)
    return category, p
