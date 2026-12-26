#!/usr/bin/env python3
"""Writes the folder icons. KDE paints the ColorScheme-Accent parts in the theme colour."""
from pathlib import Path

OUT = Path.home() / ".local/share/icons/wallpaper-files"
BASE = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
 <defs><style type="text/css" id="current-color-scheme">.ColorScheme-Accent {{ color: #8fd0e0; }}</style>
  <linearGradient id="a" x1="0" y1="21" x2="0" y2="56" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#fff" stop-opacity=".34"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>
  <linearGradient id="b" x1="0" y1="21" x2="0" y2="56" gradientUnits="userSpaceOnUse"><stop offset=".45" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".16"/></linearGradient></defs>
 <rect x="5" y="24" width="54" height="34" rx="7" fill="#000" fill-opacity=".18"/>
 <path id="back" class="ColorScheme-Accent" fill="currentColor" d="{back}"/>
 <path fill="#000" fill-opacity=".34" d="{back}"/>
 <rect x="10" y="17" width="44" height="20" rx="3.5" fill="#fff" fill-opacity=".82"/>
 <rect class="ColorScheme-Accent" fill="currentColor" x="4" y="21" width="56" height="35" rx="7"/>
 <rect fill="url(#a)" x="4" y="21" width="56" height="35" rx="7"/>
 <rect fill="url(#b)" x="4" y="21" width="56" height="35" rx="7"/>
 <rect fill="#fff" fill-opacity=".45" x="10" y="21" width="44" height="1" rx=".5"/>
 {glyph}
</svg>
"""
BACK = "M11 8 H23 C25.2 8 26.6 8.8 28 10.4 L30 12.6 C30.8 13.5 31.6 14 33 14 H53 C56.9 14 60 17.1 60 21 V44 H4 V15 C4 11.1 7.1 8 11 8 Z"
LINE = '<g fill="none" stroke="#000" stroke-opacity=".5" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round">{}</g>'
GLYPHS = {
    "": "",
    "download": '<path d="M32 30 V43 M26.5 38 L32 43.5 L37.5 38 M25 48.5 H39"/>',
    "documents": '<path d="M25.5 29.5 H34 L39 34.5 V48.5 H25.5 Z M30 39 H34.5 M30 43.5 H34.5"/>',
    "music": '<path d="M29 45 V31.5 L39 29.5 V43"/><circle cx="26.5" cy="45.3" r="2.6"/><circle cx="36.5" cy="43.3" r="2.6"/>',
    "pictures": '<rect x="23" y="30" width="18" height="17" rx="3"/><path d="M24 44.5 L30 38.5 L34 42.5 L36.5 40 L40.5 44"/>',
    "videos": '<rect x="22.5" y="31" width="19" height="15.5" rx="3.5"/><path d="M30.3 35.8 L35 38.8 L30.3 41.8 Z"/>',
    "home": '<path d="M24 39 L32 31 L40 39 M26.5 37.5 V47.5 H37.5 V37.5"/>',
    "desktop": '<rect x="22.5" y="30.5" width="19" height="12.5" rx="2.5"/><path d="M28 48 H36 M32 43.5 V47.5"/>',
    "code": '<path d="M28 33.5 L22.5 39 L28 44.5 M36 33.5 L41.5 39 L36 44.5"/>',
    "templates": '<rect x="24" y="30" width="16" height="17.5" rx="2.5"/><path d="M24 36 H40 M30 36 V47"/>',
    "public": '<circle cx="28" cy="35" r="3.2"/><path d="M22 46.5 C22 41 34 41 34 46.5 M36 32.2 C39.5 32.6 39.5 37.6 36 38 M38 41.8 C40.5 42.6 41.8 44.2 41.8 46.5"/>',
}
NAMES = {
    "": ["folder", "inode-directory", "folder-open", "stock_folder"],
    "download": ["folder-download", "folder-downloads"], "documents": ["folder-documents", "folder-text", "folder-txt"],
    "music": ["folder-music", "folder-sound", "library-music"],
    "pictures": ["folder-pictures", "folder-picture", "folder-images", "folder-image"],
    "videos": ["folder-videos", "folder-video"], "home": ["user-home", "folder-home"],
    "desktop": ["user-desktop", "folder-desktop"], "code": ["folder-development", "folder-script", "folder-html", "folder-git"],
    "templates": ["folder-templates"], "public": ["folder-publicshare", "folder-public"],
}
places = OUT / "places/64"
places.mkdir(parents=True, exist_ok=True)
(OUT / "index.theme").write_text("""[Icon Theme]
Name=Wallpaper files
Comment=Folder icons in the wallpaper's colour
Inherits=breeze-dark,hicolor
FollowsColorScheme=true
Directories=places/64,places/22,places/16

[places/64]
Size=64
MinSize=33
MaxSize=512
Type=Scalable
Context=Places

[places/22]
Size=22
Type=Fixed
Context=Places

[places/16]
Size=16
Type=Fixed
Context=Places
""")
for kind, names in NAMES.items():
    svg = BASE.format(back=BACK, glyph=LINE.format(GLYPHS[kind]) if kind else "")
    for name in names:
        (places / f"{name}.svg").write_text(svg)

# Small sizes (the sidebar) keep Breeze's outline icons
for size in ("22", "16"):
    small = OUT / "places" / size
    small.mkdir(exist_ok=True)
    for icon in Path("/usr/share/icons/breeze-dark/places", size).glob("*.svg"):
        link = small / icon.name
        link.unlink(missing_ok=True)
        link.symlink_to(icon)
