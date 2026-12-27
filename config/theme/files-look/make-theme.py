#!/usr/bin/env python3
"""For the file explorer: makes a picture the wallpaper and theme.
  make-theme.py colours PICTURE    prints the colours it would give, without changing anything
  make-theme.py PICTURE            keeps a copy with your wallpapers and uses it"""
import filecmp
import json
import shutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import index
import theme

path = Path(sys.argv[-1]).expanduser().resolve()
if path.suffix.lower() not in index.EXTENSIONS:
    sys.exit("This kind of picture can't be a wallpaper")
if len(sys.argv) == 3 and sys.argv[1] == "colours":
    known = next((i for i in index.load() if i["path"] == str(path) and i["mtime"] == path.stat().st_mtime), None)
    (index.CACHE / "thumbs").mkdir(parents=True, exist_ok=True)
    print(json.dumps((known or index.analyse(path))["colors"]))
    sys.exit()
if index.WALLPAPERS.resolve() not in path.parents:
    index.WALLPAPERS.mkdir(parents=True, exist_ok=True)
    copy, n = index.WALLPAPERS / path.name, 2
    while copy.exists() and not filecmp.cmp(copy, path, shallow=False):
        copy, n = index.WALLPAPERS / f"{path.stem}-{n}{path.suffix}", n + 1
    if not copy.exists():
        shutil.copy2(path, copy)
    path = copy
done = theme.apply(str(path))
index.update()          # so the theme switcher knows it too
sys.exit(0 if done else 1)
