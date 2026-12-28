"""The launcher's app icons, a little less colourful than Papirus, so they sit quietly beside the theme.
An icon theme of its own with only the apps on this computer; everything else comes from Papirus."""
import os
import re
from pathlib import Path

DATA = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"))
OUT = DATA / "icons/Calm-Apps"
COLOUR = 0.6                # 1 is as colourful as the original
FOLDERS = [DATA / "applications", Path("/usr/local/share/applications"), Path("/usr/share/applications"),
           DATA / "flatpak/exports/share/applications", Path("/var/lib/flatpak/exports/share/applications")]
SOURCES = [Path("/usr/share/icons") / p for p in ("Papirus-Dark/64x64/apps", "Papirus/64x64/apps", "hicolor/scalable/apps")] + [
    DATA / "icons/hicolor/scalable/apps", Path("/var/lib/flatpak/exports/share/icons/hicolor/scalable/apps")]


def calm(svg):
    """The same drawing inside a filter, or None if it isn't a plain SVG."""
    svg = re.sub(r"<\?xml.*?\?>|<!DOCTYPE[^>\[]*>", "", svg, flags=re.S).strip()
    head = re.search(r"<svg\b[^>]*>", svg)
    if not head or "<!DOCTYPE" in svg:
        return None
    size = {k: re.search(rf'\b{k}="([\d.]+)', head[0]) for k in ("width", "height")}
    box = re.search(r'viewBox="\s*([\d.-]+)[ ,]+([\d.-]+)[ ,]+([\d.]+)[ ,]+([\d.]+)', head[0])
    wide, high = (float(size["width"][1]), float(size["height"][1])) if all(size.values()) else (float(box[3]), float(box[4])) if box else (64, 64)
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{wide:g}" height="{high:g}" viewBox="0 0 {wide:g} {high:g}">'
            f'<filter id="calm-apps" x="0" y="0" width="1" height="1" color-interpolation-filters="sRGB"><feColorMatrix type="saturate" values="{COLOUR}"/></filter>'
            f'<g filter="url(#calm-apps)">{svg}</g></svg>\n')


def build():
    names = set()
    for folder in FOLDERS:
        for entry in folder.glob("**/*.desktop"):
            try:
                found = re.search(r"^Icon=([^/\n]+)$", entry.read_text(errors="replace"), re.M)
            except OSError:
                continue
            if found:
                names.add(found[1].strip())
    apps = OUT / "scalable/apps"
    apps.mkdir(parents=True, exist_ok=True)
    changed = False
    for name in names:
        source = next((s / f"{name}.svg" for s in SOURCES if (s / f"{name}.svg").exists()), None)
        new = apps / f"{name}.svg"
        if not source or (new.exists() and new.stat().st_mtime >= source.stat().st_mtime and f'values="{COLOUR}"' in new.read_text(errors="replace")):
            continue
        try:
            drawing = calm(source.read_text(errors="replace"))
        except (OSError, ValueError):
            continue
        if drawing:
            new.write_text(drawing)
            changed = True
    index = OUT / "index.theme"
    if changed or not index.exists():
        index.write_text("[Icon Theme]\nName=Calm-Apps\nComment=App icons for the launcher\nInherits=Papirus-Dark,hicolor\nDirectories=scalable/apps\n\n"
                         "[scalable/apps]\nSize=64\nMinSize=8\nMaxSize=512\nType=Scalable\nContext=Applications\n")
