#!/usr/bin/env python3
"""Notes are plain text files in Documents/Notes, so any other program can read them too.
notes.py list            all of them, newest first
notes.py save [FILE [NAME]]  text from the input; prints its path. A new file is called like the title. One that is there
                         gets another name only if its title changes; NAME is the title of a file that has none inside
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
def called(title, body):
    """What a note is called on the disk: its title, or its first words"""
    name = re.sub(r'[/\\\0:*?"<>|\n\t]+', " ", title or next((l for l in body.splitlines() if l.strip()), ""))
    return re.sub(r"\s+", " ", re.sub(r"^\s*(?:[-*+] )?\[[ xX]\] ", "", name))[:60].strip(" .") or "Note"
def follows(stem, name):
    return stem == name or re.fullmatch(re.escape(name) + r" \d+", stem) is not None
def before(title, body):
    """As the first version of this app called it"""
    name = re.sub(r'[/\\\0:*?"<>|\n\t]+', " ", title or next((l for l in body.splitlines() if l.strip()), "")).strip(" .")
    return re.sub(r"^\[[ x]\] ", "", name)[:60].strip() or "Note"
what, arg, given = (sys.argv + ["", "", ""])[1:4]
if what == "list":
    out = []
    for f in folder.glob("*.md"):
        try:
            if f.stat().st_size > 1_000_000: continue
            title, body = split(f.read_text(errors="replace"))
            # No title inside: the name of the file is one, unless this app took it from the first words
            own = not title and body.strip() and (follows(f.stem, called("", body)) or follows(f.stem, before("", body)))
            out.append({"path": str(f), "title": title or ("" if own else f.stem), "plain": not title and not own, "body": body, "time": int(f.stat().st_mtime * 1000)})
        except OSError: pass
    print(json.dumps(sorted(out, key=lambda n: -n["time"])))
elif what == "save":
    text = sys.stdin.read(); title, body = split(text)
    old = Path(arg) if arg else None
    folder.mkdir(parents=True, exist_ok=True)
    name = called(given or title, body)
    if old and old.exists():
        was, first = split(old.read_text(errors="replace"))
        if given: change = name != called(old.stem, "")
        else: change = title != was if title else follows(old.stem, called(was, first)) or follows(old.stem, before(was, first))
        if not change or follows(old.stem, name): name = old.stem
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
