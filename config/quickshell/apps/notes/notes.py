#!/usr/bin/env python3
"""Notes are plain text files in Documents/Notes, so any other program can read them too.
notes.py list            all of them, newest first
notes.py save [FILE]     text from the input; the file is called like the title; prints its path
notes.py bin FILE        into the bin"""
import json, os, re, subprocess, sys
from pathlib import Path
def documents():
    try:
        for l in (Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "user-dirs.dirs").read_text().splitlines():
            if m := re.match(r'XDG_DOCUMENTS_DIR="(.+)"', l):
                d = Path(m[1].replace("$HOME", str(Path.home())))
                if d != Path.home(): return d
    except OSError: pass
    return Path.home() / "Documents"
folder = documents() / "Notes"
def split(text):
    m = re.match(r"# (.*)\n\n?", text)
    return (m[1], text[m.end():]) if m else ("", text)
what, arg = (sys.argv + ["", ""])[1:3]
if what == "list":
    out = []
    for f in folder.glob("*.md"):
        try:
            if f.stat().st_size > 1_000_000: continue
            title, body = split(f.read_text(errors="replace"))
            out.append({"path": str(f), "title": title or (f.stem if not body else ""), "body": body, "time": int(f.stat().st_mtime * 1000)})
        except OSError: pass
    print(json.dumps(sorted(out, key=lambda n: -n["time"])))
elif what == "save":
    text = sys.stdin.read(); title, body = split(text)
    name = re.sub(r'[/\\\0:*?"<>|\n\t]+', " ", title or next((l for l in body.splitlines() if l.strip()), "")).strip(" .")
    name = re.sub(r"^\[[ x]\] ", "", name)[:60].strip() or "Note"
    old = Path(arg) if arg else None
    folder.mkdir(parents=True, exist_ok=True)
    new, n = folder / f"{name}.md", 2
    while new.exists() and new != old: new = folder / f"{name} {n}.md"; n += 1
    # Written beside it first, so a note is never half there
    part = folder / f".{os.getpid()}.part"; part.write_text(text); part.replace(old if old and old.exists() else new)
    if old and old.exists() and old != new: old.rename(new)
    print(new)
elif what == "bin":
    if subprocess.run(["gio", "trash", "--", arg], stderr=subprocess.DEVNULL).returncode:
        keep = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "Trash/files"
        keep.mkdir(parents=True, exist_ok=True); f = Path(arg); f.rename(keep / f"{f.stem} {os.getpid()}.md")
else: print(__doc__)
