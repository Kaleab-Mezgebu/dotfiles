#!/usr/bin/env python3
"""Theme switcher.

  theme.py apply <wallpaper>    set the wallpaper and recolour everything
  theme.py random [category]    same, with a random pick
  theme.py index                scan for new wallpapers
  theme.py current              show the active theme
"""
import fcntl
import json
import os
import random
import subprocess
import sys
from pathlib import Path

import apps
import index

CURRENT = Path(__file__).resolve().parent / "current.json"
TRANSITIONS = [["grow", "--transition-pos", "0.5,0.5"], ["outer", "--transition-pos", "0.5,0.5"],
               ["wipe", "--transition-angle", "30"], ["wave", "--transition-angle", "30"]]


def apply(path, wallpaper=True):
    path = str(Path(path).expanduser().resolve())
    item = next((i for i in index.load() if i["path"] == path), None)
    if item is None or item["mtime"] != Path(path).stat().st_mtime:
        (index.CACHE / "thumbs").mkdir(parents=True, exist_ok=True)
        item = index.analyse(Path(path))

    with open(index.CACHE / "lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)       # two quick switches must not interleave
        if wallpaper and os.environ.get("WAYLAND_DISPLAY"):    # not while installing, without a desktop
            subprocess.Popen(["awww", "img", path, "--transition-type", *random.choice(TRANSITIONS),
                              "--transition-duration", "1.4", "--transition-fps", "60",
                              "--transition-bezier", ".45,0,.15,1"])
        index.write_atomic(CURRENT, json.dumps(item, indent=2) + "\n")
        failed = []
        for name, recolour in apps.ALL.items():
            try:
                recolour(item["colors"])
            except Exception as e:             # one app must not block the others
                failed.append(f"{name}: {e}")
    for f in failed:
        print("failed -", f, file=sys.stderr)
    if failed:
        subprocess.run(["notify-send", "Theme switcher", "Couldn't recolour:\n" + "\n".join(failed)])
    return not failed


def main(args):
    if args[:1] == ["apply"] and len(args) == 2:
        return apply(args[1])
    if args[:1] == ["random"] and len(args) <= 2:
        items, _ = index.update()
        pick = [i for i in items if len(args) == 1 or i["category"].lower() == args[1].lower()]
        if not pick:
            sys.exit(f"No wallpapers in category {args[1]!r}")
        return apply(random.choice(pick)["path"])
    if args == ["index"]:
        _, failed = index.update(lambda n, total: print(f"{n}/{total}", flush=True))
        for f in failed:
            print("skipped -", f, file=sys.stderr)
        return True
    if args == ["current"]:
        print(CURRENT.read_text())
        return True
    sys.exit(__doc__)


if __name__ == "__main__":
    sys.exit(0 if main(sys.argv[1:]) else 1)
