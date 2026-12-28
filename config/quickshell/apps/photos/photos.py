#!/usr/bin/env python3
"""photos.py list [PICTURE or FOLDER]   the pictures beside it, or your newest ones
photos.py index [PICTURE or FOLDER]     small previews and colours of pictures it doesn't know yet, one line of JSON each
photos.py keep NEW.png PICTURE          keeps an edited picture beside the first one; prints its path"""
import colorsys, concurrent.futures, hashlib, json, os, re, subprocess, sys
from pathlib import Path
KINDS = {".jpg", ".jpeg", ".png", ".webp", ".gif", ".bmp", ".avif", ".heic", ".heif", ".jxl", ".tif", ".tiff", ".svg"}
def pictures():
    try:
        for l in (Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "user-dirs.dirs").read_text().splitlines():
            if m := re.match(r'XDG_PICTURES_DIR="(.+)"', l): return Path(m[1].replace("$HOME", str(Path.home())))
    except OSError: pass
    return Path.home() / "Pictures"
def natural(s): return [int(t) if t.isdigit() else t.lower() for t in re.split(r"(\d+)", s)]
def scan(folder, deep=0):
    out = []
    try:
        for e in os.scandir(folder):
            if e.name.startswith("."): continue
            try:
                if e.is_dir(follow_symlinks=False):
                    if deep: out += scan(e.path, deep - 1)
                elif Path(e.name).suffix.lower() in KINDS: s = e.stat(); out.append({"path": e.path, "name": e.name, "time": int(s.st_mtime * 1000), "size": s.st_size})
            except OSError: pass
    except OSError: pass
    return out
CACHE = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "desktop-photos"
def known():
    try: return json.loads((CACHE / "index.json").read_text())
    except (OSError, ValueError): return {}
# Red, orange, yellow, green, teal, blue, purple, pink, dark, light: how much of the picture each of them is, in per cent
def hues(raw):
    n = [0] * 10; px = len(raw) // 3
    for i in range(px):
        h, s, v = colorsys.rgb_to_hsv(raw[i * 3] / 255, raw[i * 3 + 1] / 255, raw[i * 3 + 2] / 255); d = h * 360
        if v < 0.17: n[8] += 1
        elif s < 0.14: n[9] += v > 0.8
        elif s * v > 0.12: n[0 if d < 14 or d >= 346 else 1 if d < 42 else 2 if d < 68 else 3 if d < 158 else 4 if d < 196 else 5 if d < 252 else 6 if d < 292 else 7] += 1
    return [round(c * 100 / max(1, px)) for c in n]
def learn(i):
    name = hashlib.md5(f"{i['path']}{i['time']}".encode()).hexdigest() + ".jpg"; to = CACHE / name; w = h = 0; raw = b""
    try:
        r = subprocess.run(["nice", "-n", "19", "ionice", "-c", "3", "ffmpeg", "-nostdin", "-y", "-v", "error", "-threads", "1", "-i", i["path"], "-filter_complex", "[0:v]scale=-2:'min(420,ih)':flags=area,split[a][b];[b]scale=24:24:flags=area,format=rgb24[c]",
            "-map", "[a]", "-frames:v", "1", "-update", "1", "-q:v", "4", "-pix_fmt", "yuvj420p", str(to), "-map", "[c]", "-frames:v", "1", "-f", "rawvideo", "-"], capture_output=True, timeout=40); raw = r.stdout
        if r.returncode == 0:
            b = to.read_bytes(); at = 2
            while at < len(b) - 9:
                m, l = b[at + 1], int.from_bytes(b[at + 2:at + 4], "big")
                if m in (0xC0, 0xC1, 0xC2): h, w = int.from_bytes(b[at + 5:at + 7], "big"), int.from_bytes(b[at + 7:at + 9], "big"); break
                at += 2 + l
    except (OSError, subprocess.SubprocessError): pass
    if not w: to.unlink(missing_ok=True); name = ""
    return i, [i["time"], i["size"], w, h, hues(raw) if w else [], name]
def add(i, k):
    if k and k[:2] == [i["time"], i["size"]]: i.update(shape=round(k[2] / k[3], 3) if k[3] else 0, hues=k[4], small=str(CACHE / k[5]) if k[5] else "", known=True)
    return i
def gather(p):
    if p and p.is_file(): return sorted(scan(p.parent), key=lambda i: natural(i["name"]))
    return sorted(scan(p or pictures(), 0 if p else 3), key=lambda i: -i["time"])[:6000]
what, *args = sys.argv[1:] or [""]
if what == "list":
    p = Path(args[0]) if args and args[0] else None; l = gather(p); at = -1; k = known()
    if p and p.is_file():
        at = next((n for n, i in enumerate(l) if i["path"] == str(p)), -1)
        if at < 0: s = p.stat(); l.insert(0, {"path": str(p), "name": p.name, "time": int(s.st_mtime * 1000), "size": s.st_size}); at = 0
    print(json.dumps({"list": [add(i, k.get(i["path"])) for i in l], "at": at, "folder": str(p.parent if p and p.is_file() else p or pictures()), "home": str(pictures())}))
elif what == "index":
    CACHE.mkdir(parents=True, exist_ok=True); k = known(); todo = [i for i in gather(Path(args[0]) if args and args[0] else None) if (k.get(i["path"]) or [])[:2] != [i["time"], i["size"]]]
    def save():
        # Others may have learned something meanwhile
        t = CACHE / f"index.{os.getpid()}"; t.write_text(json.dumps({**known(), **k})); t.replace(CACHE / "index.json")
    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        for n, (i, e) in enumerate(pool.map(learn, todo), 1):
            k[i["path"]] = e; print(json.dumps(add(i, e)), flush=True)
            if n % 40 == 0: save()
    k = {p: e for p, e in {**known(), **k}.items() if os.path.exists(p)}; t = CACHE / f"index.{os.getpid()}"; t.write_text(json.dumps(k)); t.replace(CACHE / "index.json")
    used = {e[5] for e in k.values()}
    for f in CACHE.glob("*.jpg"):
        if f.name not in used: f.unlink(missing_ok=True)
elif what == "keep":
    new, old = map(Path, args)
    end = old.suffix.lower() if old.suffix.lower() in (".jpg", ".jpeg", ".png", ".webp") else ".jpg"
    base = re.sub(r" \(edited( \d+)?\)$", "", old.stem); to, n = old.with_name(f"{base} (edited){end}"), 2
    while to.exists(): to = old.with_name(f"{base} (edited {n}){end}"); n += 1
    q = {".png": [], ".webp": ["-quality", "93"]}.get(end, ["-q:v", "2", "-pix_fmt", "yuvj444p"])
    r = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-n", "-i", str(new), "-frames:v", "1", "-update", "1", *q, str(to)])
    new.unlink(missing_ok=True)
    if r.returncode: to.unlink(missing_ok=True); sys.exit(1)
    print(to)
else: print(__doc__)
