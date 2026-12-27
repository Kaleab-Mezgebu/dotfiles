#!/usr/bin/env python3
"""For the file explorer: makes a picture the wallpaper and theme.
  make-theme.py colours PICTURE    prints the colours it would give, without changing anything
  make-theme.py PICTURE            keeps a copy with your wallpapers and uses it
If you go on to another picture within ten minutes you were only trying, and the copy goes away again."""
import filecmp
import json
import shutil
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import index
import theme

path = Path(sys.argv[-1]).expanduser().resolve()
TRIED = index.CACHE / "tried.json"       # copy: [the picture it was made from, when]
try:
    tried = json.loads(TRIED.read_text())
except (OSError, ValueError):
    tried = {}
if not path.exists() and str(path) in tried:
    path = Path(tried[str(path)][0])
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
        tried[str(copy)] = [str(path), time.time()]
    path = copy
done = theme.apply(str(path))
for copy, (source, when) in list(tried.items()):
    copy, source, fresh = Path(copy), Path(source), time.time() - when < 600
    if copy != path and fresh and copy.exists() and source.exists() and filecmp.cmp(copy, source, shallow=False):
        copy.unlink()       # the picture itself stays where it was
    elif not fresh:
        del tried[str(copy)]
index.write_atomic(TRIED, json.dumps(tried))
index.update()          # so the theme switcher knows it too
sys.exit(0 if done else 1)
