"""Builds the wallpaper library: a thumbnail, palette and category for each file.

Only new or changed files are analysed, so re-running is nearly free.
"""
import hashlib
import json
import os
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import palette

WALLPAPERS = Path.home() / "Pictures/Wallpapers"
CACHE = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "theme-switcher"
LIBRARY = CACHE / "library.json"
EXTENSIONS = {".png", ".jpg", ".jpeg", ".webp", ".gif"}
VERSION = 4          # bump when palette.py changes, to rebuild everything


def write_atomic(path, text):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.{os.getpid()}.tmp")
    tmp.write_text(text)
    if path.exists():
        tmp.chmod(path.stat().st_mode & 0o777)
    tmp.replace(path)


def load():
    try:
        data = json.loads(LIBRARY.read_text())
        return data["items"] if data["version"] == VERSION else []
    except (OSError, ValueError, KeyError):
        return []


def analyse(path):
    stat = path.stat()
    thumb = CACHE / "thumbs" / (hashlib.sha1(str(path).encode()).hexdigest()[:16] + ".jpg")
    info = palette.analyse(palette.read_pixels(str(path), str(thumb)))
    category, colours = palette.build(info)
    return {"path": str(path), "name": path.stem, "mtime": stat.st_mtime, "thumb": str(thumb),
            "category": category, "hue": round(info["h1"]), "animated": path.suffix.lower() == ".gif",
            "colors": colours}


def update(progress=None):
    (CACHE / "thumbs").mkdir(parents=True, exist_ok=True)
    known = {i["path"]: i for i in load()}
    files = [f for f in WALLPAPERS.rglob("*") if f.suffix.lower() in EXTENSIONS and f.is_file()]
    items, todo, failed = [], [], []
    for f in files:
        old = known.get(str(f))
        if old and old["mtime"] == f.stat().st_mtime and os.path.exists(old["thumb"]):
            items.append(old)
        else:
            todo.append(f)

    def safe(f):
        try:
            return analyse(f)
        except Exception as e:          # one bad image must not stop the rest
            failed.append(f"{f.name}: {e}")

    # Half the cores: this may run while you are using the desktop.
    with ThreadPoolExecutor(max(1, (os.cpu_count() or 2) // 2)) as pool:
        for n, item in enumerate(pool.map(safe, todo), 1):
            if item:
                items.append(item)
            if progress:
                progress(n, len(todo))

    order = {c: n for n, c in enumerate(palette.CATEGORIES)}
    items.sort(key=lambda i: (order[i["category"]], i["hue"], i["name"].lower()))
    if todo or len(items) != len(known):
        write_atomic(LIBRARY, json.dumps({"version": VERSION, "items": items}))
    return items, failed
