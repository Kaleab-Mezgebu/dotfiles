#!/usr/bin/env python3
"""The Movies panel's librarian: which films and series there are, and where you stopped.
  library.py list                        everything, as JSON
  library.py picture FILE SECONDS        the picture at that moment (SECONDS -1: only the length)
  library.py mark FILE watched|new       set it by hand"""
import hashlib
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
# ---- Where your films are. Add a folder here if you keep some elsewhere ----
FOLDERS = [HOME / "Movies", HOME / "Videos", HOME / "Downloads", Path("/run/media") / HOME.name]
SMALLEST = 5_000_000        # bytes; tiny clips are not films
DATA = Path(os.environ.get("MOVIES_DATA", HOME / ".local/share/movies"))
CACHE = Path(os.environ.get("MOVIES_CACHE", HOME / ".cache/movies"))
MPV = Path(os.environ.get("MOVIES_MPV", HOME / ".local/state/mpv/watch_later"))
if os.environ.get("MOVIES_FOLDERS"):
    FOLDERS = [Path(p) for p in os.environ["MOVIES_FOLDERS"].split(":")]
PLACES = DATA / "places"
VIDEO = {".mkv", ".mp4", ".avi", ".webm", ".m4v", ".mov", ".wmv", ".flv", ".mpg", ".mpeg", ".ts", ".m2ts", ".ogv", ".divx", ".vob"}
JUNK = re.compile(r"\b(\d{3,4}[pi]|4k|uhd|x26[45]|h ?26[45]|hevc|avc|xvid|divx|blu-?ray|b[dr]-?rip|dvd-?rip|dvd|web-?(rip|dl)?|hdtv|hdrip|10 ?bits?|"
                  r"nf|amzn|dsnp|hmax|repack|proper|remux|extended|unrated|remastered|complete|multi|dual audio|aac|ac3|dts|ddp?5 1|6ch|hdr|imax)\b.*", re.I)
EPISODE = re.compile(r"(?:\bs(\d{1,2})[ ._-]*e(\d{1,3})|\b(\d{1,2})x(\d{2,3})\b|\bseason[ ._-]*(\d{1,2})[ ._-]*(?:episode|ep)[ ._-]*(\d{1,3}))", re.I)
SMALL = {"a", "an", "and", "as", "at", "but", "by", "for", "from", "in", "of", "on", "or", "the", "to", "vs", "with"}


def tidy(s):
    s = re.sub(r"\[[^]]*\]?|\{[^}]*\}?", " ", s)
    if " " not in s.strip():
        s = re.sub(r"[._]", " ", s)
    s = JUNK.sub("", s.replace("_", " "))
    s = re.sub(r"\(\s*\)?\s*$", "", s)
    s = re.sub(r"\s+", " ", s).strip(" -.,")
    if s and s == s.lower():
        s = " ".join(w if i and w in SMALL else w[:1].upper() + w[1:] for i, w in enumerate(s.split()))
    return s


def read_name(p, roots):
    """name, year, season, episode, the episode's title"""
    stem = p.stem
    m = EPISODE.search(stem)
    if m:
        season, number = (int(x) for x in m.groups() if x is not None)
        name = tidy(stem[:m.start()])
        folder = p.parent
        while not name and folder not in roots and folder != folder.parent:      # "S01E02.mkv": the folder has the name
            name = tidy(re.sub(r"\b(season|s)[ ._-]*\d+.*", "", folder.name, flags=re.I))
            folder = folder.parent
        year = re.search(r"\(?\b((?:19|20)\d\d)\)?$", name)
        if year and year.start() > 0:
            name = name[:year.start()].strip(" (-")
        return name or stem, None, season, number, tidy(stem[m.end():])
    plain = stem if " " in stem else re.sub(r"[._]", " ", stem)
    year = None
    for y in re.finditer(r"[\(\[ ]((?:19|20)\d\d)(?=[\)\] ]|$)", plain):
        if y.start() > 0:
            year = y
    if year and not re.match(r"[ -]\d\d-\d\d", plain[year.end():]) and "-" != plain[year.end():year.end() + 1]:
        return tidy(plain[:year.start()]) or stem, int(year[1]), None, None, ""
    return tidy(plain) or stem, None, None, None, ""


# ---- Places ----
def place_file(path):       # the same name as in where-i-stopped.lua
    h = 5381
    raw = os.fsencode(path)
    for b in raw:
        h = (h * 33 + b) % 2 ** 47
    name = re.sub(rb"[^A-Za-z0-9]+", b"-", raw.rsplit(b"/", 1)[-1])[:60].decode()
    return PLACES / f"{name}-{h}.jsonl"


def save_place(place):
    PLACES.mkdir(parents=True, exist_ok=True)
    f = place_file(place["path"])
    with open(f, "a") as out:
        out.write("\n" + json.dumps(place) + "\n")
        out.flush()
        os.fsync(out.fileno())


def last_place(f):
    place = None
    for line in f.read_text(errors="replace").split("\n"):
        try:
            t = json.loads(line)
            if isinstance(t["path"], str) and t["pos"] >= 0 and t["length"] > 0:
                place = t
        except (ValueError, KeyError, TypeError):
            pass
    return place


def read_places():
    places = {}
    for f in PLACES.glob("*.jsonl"):
        try:
            place = last_place(f)
            if not place:
                continue
            if f.stat().st_size > 200_000:      # keep only the last line
                tmp = f.with_suffix(".tmp")
                with open(tmp, "w") as out:
                    out.write(json.dumps(place) + "\n")
                    out.flush()
                    os.fsync(out.fileno())
                tmp.replace(f)
        except OSError:
            continue
        places[place["path"]] = place
    return places


def length_of(path):
    r = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(path)], capture_output=True, text=True)
    try:
        return float(r.stdout.strip())
    except ValueError:
        return 0


def import_from_mpv(files):
    """Once: the places mpv saved before this existed. Its files are only read."""
    done = DATA / "imported"
    if done.exists():
        return
    for p, size in files.items():
        f = MPV / hashlib.md5(os.fsencode(p)).hexdigest().upper()
        try:
            start = re.search(r"^start=([\d.]+)", f.read_text(), re.M)
            at = f.stat().st_mtime
        except OSError:
            continue
        if start and not place_file(p).exists() and (length := length_of(p)) >= 120:
            save_place({"path": p, "size": size, "pos": float(start[1]), "length": length, "at": int(at), "finished": False})
    DATA.mkdir(parents=True, exist_ok=True)
    done.touch()


def is_finished(place):     # closing it during the credits counts too
    return bool(place.get("finished")) or place["length"] - place["pos"] <= max(90, place["length"] * 0.04)


def playing(place):
    try:
        return place["pid"] if Path(f"/proc/{int(place['pid'])}/comm").read_text().strip() == "mpv" else 0
    except (KeyError, OSError, TypeError, ValueError):
        return 0


# ---- The list ----
def find_files():
    files = {}
    for top in FOLDERS:
        for folder, folders, names in os.walk(top, followlinks=False):
            folders[:] = [d for d in folders if not d.startswith(".") and d.lower() not in ("sample", "samples", "recordings", "node_modules", "$recycle.bin")]
            for n in names:
                if os.path.splitext(n)[1].lower() in VIDEO and not n.startswith(".") and not re.search(r"\bsample\b", n, re.I):
                    p = os.path.realpath(os.path.join(folder, n))
                    try:
                        size = os.stat(p).st_size
                    except OSError:
                        continue
                    if size >= SMALLEST:
                        files[p] = size
    return files


def build():
    files = find_files()
    import_from_mpv(files)
    places = read_places()
    # A film that was moved or put in another folder keeps its place
    known = {}
    for p, size in files.items():
        known.setdefault((os.path.basename(p), size), p)
    missing = []
    for p, place in list(places.items()):
        if p in files:
            continue
        if os.path.exists(p):
            files[p] = os.stat(p).st_size
            continue
        new = known.get((os.path.basename(p), place.get("size")))
        if new:
            if new not in places or places[new]["at"] < place["at"]:
                places[new] = place
        elif not is_finished(place) and time.time() - place["at"] < 30 * 86400:
            missing.append(p)           # shown for a month, in case the disk comes back
        if p not in missing:
            del places[p]

    titles = {}
    roots = set(FOLDERS)
    for p in list(files) + missing:
        path = Path(p)
        name, year, season, number, episode = read_name(path, roots)
        key = re.sub(r"[^\w]+", "", name.casefold()) + (f"-{year}" if year else "") + ("" if season is None else "-series")
        t = titles.setdefault(key, {"name": name, "year": year, "series": season is not None, "also": set(), "items": {}, "folder": 99})
        t["folder"] = min([t["folder"]] + [i for i, r in enumerate(FOLDERS) if r in path.parents])
        if name != name.lower() and sum(c.isupper() for c in name) > sum(c.isupper() for c in t["name"]) and not name.isupper():
            t["name"] = name
        folder = path.parent
        while folder not in roots and folder != folder.parent and folder != HOME:
            t["also"].add(tidy(folder.name))
            folder = folder.parent
        item = {"path": p, "season": season, "number": number, "title": episode, "missing": p in missing}
        if place := places.get(p):
            item |= {"pos": place["pos"], "length": place["length"], "at": place["at"], "finished": is_finished(place),
                     "words": place.get("words") or [], "pid": playing(place)}
            if place["pos"] <= 0 and not item["finished"]:
                item = {k: item[k] for k in ("path", "season", "number", "title", "missing")}       # marked as new
        # Two copies of an episode: the one you watch, else the better one
        spot = (season, number) if season is not None else p
        old = t["items"].get(spot)
        if not old or (item.get("at", 0), files.get(p, 0)) > (old.get("at", 0), files.get(old["path"], 0)):
            if old and not item["title"]:
                item["title"] = old["title"]
            t["items"][spot] = item
        elif not old["title"]:
            old["title"] = item["title"]

    out = []
    for key, t in titles.items():
        items = [t["items"][k] for k in sorted(t["items"])]
        watched = [i for i, x in enumerate(items) if x.get("at")]
        at, now, state = 0, 0, "new"
        if watched:
            last = max(watched, key=lambda i: (items[i]["at"], i))
            at, now, state = items[last]["at"], last, "stopped"
            if items[last]["finished"]:
                later = next((i for i in range(last + 1, len(items)) if not items[i].get("finished")), None)
                now, state = (last, "done") if later is None else (later, "stopped" if items[later].get("pos") else "next")
            t["last"] = last
        out.append({"key": key, "name": t["name"], "year": t["year"], "series": t["series"], "also": sorted(t["also"]),
                    "items": items, "now": now, "state": state, "at": at, "last": t.get("last", -1), "folder": t["folder"]})
    out.sort(key=lambda t: (-t["at"], t["folder"], t["name"].casefold()))
    return out


def bright(path, pos, length):
    """The moment itself, or one soon after it when that one is black, such as between two scenes."""
    first = max(0, min(pos, length - 2))
    for later in (0, 4, 15, 40, 90):
        at = first + later
        if at > length - 2:
            break
        try:
            seen = subprocess.run(["ffmpeg", "-v", "error", "-ss", f"{at:.2f}", "-i", path, "-frames:v", "1", "-vf", "scale=32:18:flags=area,format=gray",
                                   "-f", "rawvideo", "-"], stdin=subprocess.DEVNULL, capture_output=True, timeout=10).stdout
        except subprocess.TimeoutExpired:
            break
        if seen and sum(seen) / len(seen) > 26:
            return at
    return first


def picture(path, pos):
    length = length_of(path)
    shot = ""
    if pos >= 0 and length:
        CACHE.mkdir(parents=True, exist_ok=True)
        f = CACHE / (hashlib.md5(f"{path}|{pos:.0f}".encode(errors="surrogateescape")).hexdigest() + ".jpg")
        if not f.exists():
            tmp = f.with_suffix(".part.jpg")
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", f"{bright(path, pos, length):.2f}", "-i", path, "-frames:v", "1",
                            "-vf", "scale=1120:-2", "-q:v", "3", str(tmp)], stdin=subprocess.DEVNULL, timeout=20)
            if tmp.exists():
                tmp.replace(f)
            for old in sorted(CACHE.glob("*.jpg"), key=lambda x: x.stat().st_mtime)[:-150]:
                old.unlink()
        shot = str(f) if f.exists() else ""
    return {"path": path, "length": length, "picture": shot}


def mark(path, what):
    length = length_of(path) or 1
    save_place({"path": path, "size": os.stat(path).st_size, "pos": length if what == "watched" else 0, "length": length,
                "at": int(time.time()), "finished": what == "watched"})


if __name__ == "__main__":
    if sys.argv[1:] == ["list"]:
        text = json.dumps(build())
        print(text)
        DATA.mkdir(parents=True, exist_ok=True)
        tmp = DATA / f"library.{os.getpid()}.tmp"
        tmp.write_text(text)
        tmp.replace(DATA / "library.json")
    elif len(sys.argv) == 4 and sys.argv[1] == "picture":
        print(json.dumps(picture(sys.argv[2], float(sys.argv[3]))))
    elif len(sys.argv) == 4 and sys.argv[1] == "mark" and sys.argv[3] in ("watched", "new"):
        mark(sys.argv[2], sys.argv[3])
    else:
        sys.exit(__doc__)
