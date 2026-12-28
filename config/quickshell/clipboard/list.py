#!/usr/bin/env python3
"""What the clipboard panel shows, read from cliphist.
  list.py list          everything, as JSON
  list.py pictures      makes the small pictures, one "id<tab>file" per line as each is ready
  list.py copy ID       copies it again
  list.py delete LINE   forgets it"""
import json
import os
import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import unquote, urlsplit

HOME = str(Path.home())
SMALL = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp")) / "clipboard-pictures"      # in memory, gone after a restart
TIMES = Path(os.environ.get("XDG_STATE_HOME", HOME + "/.local/state")) / "clipboard-times"      # written by clipboard-store.sh
BINARY = re.compile(r"^\[\[ binary data ([\d.]+ \w+) (\w+)(?: (\d+)x(\d+))? \]\]$")
COLOUR = re.compile(r"^(#(?:[0-9a-f]{3}|[0-9a-f]{6}))$", re.I)
PICTURES = (".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".svg")


def lines():
    out = subprocess.run(["cliphist", "-preview-width", "240", "list"], capture_output=True).stdout.decode(errors="replace")
    return [line.split("\t", 1) for line in out.split("\n") if "\t" in line]


def what(text):
    """kind, title, detail and more, from the preview cliphist gives"""
    if m := BINARY.match(text):
        if m[3]:
            return {"kind": "picture", "title": "Picture", "detail": f"{m[3]} × {m[4]}"}
        return {"kind": "file", "title": m[2].upper(), "detail": m[1].replace("iB", "B")}
    text = text.strip()
    if COLOUR.match(text):
        return {"kind": "colour", "title": text, "detail": "Colour", "colour": text}
    if text.startswith("file://"):
        files = [unquote(urlsplit(f).path) for f in text.split() if f.startswith("file://")]
        where = os.path.dirname(files[0]).replace(HOME, "Home", 1).strip("/").replace("/", " › ")
        more = f" and {len(files) - 1} more" if len(files) > 1 else ""
        found = {"kind": "file", "title": (os.path.basename(files[0]) or files[0]) + more, "detail": where}
        if files[0].lower().endswith(PICTURES) and os.path.exists(files[0]):
            found["picture"] = files[0]
        return found
    if re.match(r"^https?://\S+$", text):
        try:
            link = urlsplit(text)
            rest = unquote(link.path + ("?" + link.query if link.query else "")).strip("/")
            return {"kind": "link", "title": link.hostname.removeprefix("www."), "detail": rest}
        except (ValueError, AttributeError):
            pass
    if text.startswith("<") and (page := re.sub(r"\s+", " ", re.sub(r"<[^>]*(>|$)", " ", text)).strip()) != text:
        text = page or "Part of a web page"
    return {"kind": "text", "title": re.sub(r"\s+", " ", text) or "Only spaces", "detail": ""}


def show():
    times = {}
    try:
        for line in TIMES.read_text().splitlines():
            number, _, at = line.partition(" ")
            times[number] = int(at)
    except (OSError, ValueError):
        pass
    print(json.dumps([{"id": number, "line": f"{number}\t{text}", "detail": "", "time": times.get(number, 0), **what(text)}
                      for number, text in lines()]))


def pictures():
    SMALL.mkdir(mode=0o700, exist_ok=True)
    wanted = [number for number, text in lines() if (m := BINARY.match(text)) and m[3]][:60]
    for old in SMALL.iterdir():
        if old.stem not in wanted:
            old.unlink()
    for number in wanted:
        small = SMALL / f"{number}.png"
        if not small.exists():
            data = subprocess.run(["cliphist", "decode", number], capture_output=True).stdout
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", "pipe:0", "-frames:v", "1", "-vf", "scale=160:-2:flags=area", str(small)],
                           input=data, timeout=20)
        if small.exists():
            print(f"{number}\t{small}", flush=True)


def main(args):
    if args == ["list"]:
        show()
    elif args == ["pictures"]:
        pictures()
    elif len(args) == 2 and args[0] == "copy":
        data = subprocess.run(["cliphist", "decode", args[1]], capture_output=True).stdout
        if data:
            subprocess.run(["wl-copy"], input=data, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif len(args) == 2 and args[0] == "delete":
        subprocess.run(["cliphist", "delete"], input=args[1].encode())
    else:
        sys.exit(__doc__)


main(sys.argv[1:])
