#!/usr/bin/env python3
"""Draws the file explorer's icons: folders, files, sidebar, buttons and menus, all in one style.
KDE paints the ColorScheme parts in the theme's colours, so they follow the theme switcher by themselves.
The symbols (glyphs.json) are from Material Design Icons, like the ones in the panels."""
import json
import re
import shutil
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = Path.home() / ".local/share/icons/wallpaper-files"
GLYPHS = json.loads((HERE / "glyphs.json").read_text())
BREEZE = Path("/usr/share/icons/breeze-dark")

HEAD = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {0} {0}">
<defs><style type="text/css" id="current-color-scheme">.ColorScheme-Text {{ color: #d5dbe8; }} .ColorScheme-Accent {{ color: #8fd0e0; }} .ColorScheme-NegativeText {{ color: #e78284; }} .ColorScheme-Background {{ color: #16181f; }}</style></defs>
{1}
</svg>
"""


def glyph(name, colour="Text", opacity=1.0, size=24.0, x=0.0, y=0.0):
    move = f' transform="translate({x} {y}) scale({size / 24:.4f})"' if (size, x, y) != (24.0, 0.0, 0.0) else ""
    fade = f' fill-opacity="{opacity}"' if opacity < 1 else ""
    return f'<path class="ColorScheme-{colour}" fill="currentColor"{fade}{move} d="{GLYPHS[name]}"/>'


# ---- Folders: two flat layers, and a symbol for the ones you know ----
BACK = "M12 10H22.6C24.6 10 26.4 10.9 27.7 12.4L29.6 14.6C30.4 15.5 31.5 16 32.7 16H52C56.4 16 60 19.6 60 24V46H4V18C4 13.6 7.6 10 12 10Z"
FOLDER = (f'<path class="ColorScheme-Accent" fill="currentColor" d="{BACK}"/><path fill="#000" fill-opacity=".36" d="{BACK}"/>'
          '<rect class="ColorScheme-Accent" fill="currentColor" x="4" y="22" width="56" height="34" rx="8"/>{}')


def folder(symbol):
    return FOLDER.format(f'<path fill="#000" fill-opacity=".42" transform="translate(21 28) scale(.9167)" d="{GLYPHS[symbol]}"/>' if symbol else "")


FOLDERS = {
    None: "folder inode-directory folder-open stock_folder folder-drag-accept folder-locked folder-visiting",
    "download": "folder-download folder-downloads",
    "file_document": "folder-documents folder-text folder-txt",
    "music": "folder-music folder-sound library-music",
    "image": "folder-pictures folder-picture folder-images folder-image folder-image-people",
    "play": "folder-videos folder-video", "home": "user-home folder-home",
    "monitor": "user-desktop folder-desktop", "code_tags": "folder-development folder-script folder-html folder-git",
    "view_dashboard_outline": "folder-templates", "account_group_outline": "folder-publicshare folder-public",
    "star": "folder-favorites folder-bookmark", "cloud_outline": "folder-cloud folder-onedrive folder-gdrive folder-dropbox",
    "web": "folder-remote folder-network", "archive": "folder-tar", "lock": "folder-encrypted",
}

# ---- Files: a quiet sheet with one symbol ----
SHEET = "M18 4H37.2C39.3 4 41.3 4.8 42.8 6.3L51.7 15.2C53.2 16.7 54 18.7 54 20.8V52C54 56.4 50.4 60 46 60H18C13.6 60 10 56.4 10 52V12C10 7.6 13.6 4 18 4Z"
FOLD = "M39 4.2C40.4 4.6 41.7 5.2 42.8 6.3L51.7 15.2C52.8 16.3 53.4 17.6 53.8 19H45C41.7 19 39 16.3 39 13Z"


def sheet(symbol):
    return (f'<path class="ColorScheme-Text" fill="currentColor" fill-opacity=".13" d="{SHEET}"/>'
            f'<path class="ColorScheme-Text" fill="currentColor" fill-opacity=".2" d="{FOLD}"/>'
            + (glyph(symbol, "Accent", 1, 25, 19.5, 25.5) if symbol else ""))


# The first line that fits a type decides its symbol
FILES = [
    ("cog_outline", r"desktop$|x-executable$|sharedlib|x-object|x-core|vnd.appimage|mimearchive|plasma|theme"),
    ("console", r"shellscript|executable-script|x-script$|awk"),
    ("android", r"android"),
    ("language_markdown", r"markdown|readme"), ("language_python", r"python"), ("language_html5", r"html$|wap.wml|web-template"),
    ("language_css3", r"css|sass"), ("language_javascript", r"javascript"), ("language_typescript", r"trolltech.linguist|typescript"),
    ("language_rust", r"rust"), ("language_cpp", r"c\+\+"), ("language_c", r"-x-csrc|-x-chdr|objc"), ("language_csharp", r"csharp"),
    ("language_java", r"java"), ("language_php", r"php"), ("language_ruby", r"ruby"), ("language_go", r"x-go$"),
    ("language_haskell", r"haskell"), ("language_lua", r"x-lua"), ("language_kotlin", r"kotlin"), ("language_r", r"text-x-r$"),
    ("docker", r"dockerfile"), ("code_json", r"json|toml"), ("compare", r"patch"),
    ("file_document_outline", r"plist|x-log|changelog|copying|authors|credits|install|nfo|apport|crash|troff"),
    ("book_open_variant", r"epub|fictionbook|fb2|audiobook|chm|mobi"),
    ("signature_image", r"signature"), ("certificate_outline", r"cert|pkix|pkcs|x509|pkpass"), ("key", r"key|pgp|encrypted|vpn"),
    ("email_outline", r"message|mail|outlook|rfc822"), ("account_box_outline", r"vcard|address-book|contact|ldif"),
    ("calendar", r"calendar"),
    ("subtitles_outline", r"subrip|srt|ssa|sami|microdvd|mpsub|subviewer|vtt"),
    ("text", r"pdf|postscript|viewps|dvi|xps|djvu"),
    ("table_large", r"spreadsheet|excel|calc|csv|siag|quattro|x-office.xl|wps-office.(xl|et)"),
    ("presentation", r"presentation|powerpoint|impress|slide|wps-office.(pp|po|dps)"),
    ("database_outline", r"sql|database|access|kexi|ms-access|dbase"), ("function_variant", r"formula|math|mathml"),
    ("shape_outline", r"drawing|draw|illustrator|visio|svg|graphics|xfig|dwg|dgn|cad|karbon|dia|wmf|emf"),
    ("format_letter_case", r"font"),
    ("magnet", r"torrent"), ("cube_outline", r"blender|model|qet|stl"),
    ("gamepad_variant_outline", r"-rom|gameboy|nintendo|genesis|n64|snes"),
    ("disc", r"iso|cd-image|cue|cda|raw-disk|diskimage|squashfs"), ("harddisk", r"virtualbox|qemu|vdi|vhd|vmdk"),
    ("package_variant_closed", r"deb|rpm|package|flatpak|snap|xpinstall|extension|pkg|addon|plugin"),
    ("archive_outline", r"zip|tar|rar|7z|compress|archive|gzip|bzip|xz|lz|zstd|cpio|ace|arj|arc|zoo|stuffit|binhex|ar$|pak"),
    ("image_outline", r"image|photo|krita|gimp|dicom"), ("music", r"audio|midi|audacity|playlist|podcast|lilypond|abc"),
    ("play", r"video|flash|realmedia|movie|anim|mlt|rtsp|mms"),
    ("web", r"rss|atom|uri|smb|opml"), ("palette_outline", r"iccprofile|palette|color"),
    ("file_document_outline", r"word|writer|officedocument|opendocument|office.document"),
    ("code_tags", r"xml|xsl|dtd|sgml|rdf|qml|qt.resource|designer|makefile|cmake|x-.*src|x-tcl|x-scala|x-pascal|x-nim|perl|translation|text-x-po|relaxng|xsd|x-hex|spec|tex$|bibtex|texinfo"),
    ("file_document_outline", r"text|word|writer|document|rtf|office|scribus|abiword|applix|onenote|wps|publisher|odf"),
    ("progress_clock", r"partial-download"), ("trash_can_outline", r"x-trash"),
    (None, r"zerosize|none"),
]

# ---- Buttons, menus and the sidebar ----
ACTIONS = {
    "chevron_left": "go-previous go-previous-view go-previous-symbolic draw-arrow-back", "chevron_right": "go-next go-next-view go-next-symbolic arrow-right",
    "arrow_up": "go-up go-parent-folder arrow-up", "arrow_down": "go-down arrow-down", "home": "go-home go-home-large",
    "page_first": "go-first", "page_last": "go-last go-jump",
    "view_grid_outline": "view-list-icons", "format_list_bulleted": "view-list-details view-list-text view-list-tree", "view_column": "view-column",
    "view_list": "view-list-compact", "tune_variant": "view-choose view-settings",
    "view_split_vertical": "view-split-left-right view-left-new view-right-new", "dock_left": "view-left-close view-sidetree sidebar-show-symbolic", "dock_right": "view-right-close",
    "tab_plus": "view-split-top-bottom", "magnify": "search edit-find system-search edit-find-symbolic file-search-symbolic", "folder_search_outline": "folder-search baloo",
    "menu": "application-menu open-menu-symbolic application-menu-symbolic", "dots_horizontal": "view-more-symbolic overflow-menu view-more-horizontal-symbolic", "dots_vertical": "overflow-menu-symbolic",
    "sort": "view-sort view-sort-symbolic", "sort_ascending": "view-sort-ascending view-sort-ascending-name sort-name", "sort_descending": "view-sort-descending view-sort-descending-name",
    "group": "view-group", "eye_outline": "view-visible visibility document-preview", "eye_off_outline": "view-hidden hint",
    "image_multiple_outline": "view-preview", "refresh": "view-refresh", "fullscreen": "view-fullscreen",
    "magnify_plus_outline": "zoom-in", "magnify_minus_outline": "zoom-out", "magnify_scan": "zoom-original zoom-fit-best page-zoom",
    "content_copy": "edit-copy", "content_cut": "edit-cut", "content_paste": "edit-paste", "content_duplicate": "edit-duplicate",
    "link_variant": "edit-copy-path insert-link emblem-symbolic-link-symbolic link",
    "pencil_outline": "edit-rename document-edit edit-entry", "trash_can_outline": "user-trash-symbolic edit-delete-shred",
    "undo": "edit-undo", "redo": "edit-redo", "select_all": "edit-select-all", "select_inverse": "edit-select-invert", "select_multiple": "edit-select edit-select-none",
    "folder_plus_outline": "folder-new", "file_plus_outline": "document-new", "plus": "list-add", "minus": "list-remove",
    "folder_open_outline": "document-open document-open-folder folder-open-symbolic", "open_in_app": "document-open-with system-run",
    "open_in_new": "window-new new-window document-import document-export", "information_outline": "document-properties help-about dialog-information documentinfo view-information",
    "tab": "tab-new tab-duplicate", "close": "tab-close window-close dialog-close view-close dialog-cancel", "tab_plus ": "tab-detach",
    "check": "dialog-ok dialog-ok-apply checkmark", "alert_circle": "dialog-error", "alert_outline": "dialog-warning", "help_circle_outline": "help-contents help-contextual dialog-question help-hint",
    "cog_outline": "configure settings-configure preferences-system applications-system", "tune": "configure-toolbars preferences-other", "keyboard_outline": "configure-shortcuts input-keyboard keyboard",
    "bug_outline": "tools-report-bug", "bookmark_outline": "bookmarks bookmark-edit favorite", "bookmark_plus_outline": "bookmark-new bookmark-add bookmarks-organize",
    "archive_arrow_down": "archive-insert archive-insert-directory", "archive_arrow_up": "archive-extract", "console": "utilities-terminal utilities-terminal-symbolic dialog-scripts akonadiconsole",
    "eject": "media-eject media-mount media-unmount", "play": "media-playback-start", "pause": "media-playback-pause", "stop": "media-playback-stop process-stop",
    "content_save_outline": "document-save document-save-as document-save-all", "filter_outline": "view-filter filter", "backspace_outline": "edit-clear edit-clear-locationbar-rtl edit-clear-locationbar-ltr",
    "history": "edit-clear-history edit-clear-all view-history document-revert edit-reset", "star": "rating", "star_outline": "rating-unrated", "tag_outline": "tag tag-new", "exit_to_app": "application-exit system-log-out",
    "lock_outline": "object-locked document-encrypt lock", "lock_open_outline": "object-unlocked unlock document-decrypt", "chart_donut": "view-statistics filelight",
    "sync": "folder-sync state-sync", "compare": "kompare vcs-diff", "layers_outline": "dialog-layers", "share_variant": "document-share emblem-shared-symbolic", "send": "document-send",
    "printer_outline": "document-print", "web": "internet-web-browser internet-services globe", "email_outline": "mail-message mail-send", "git": "git vcs-normal",
    "folder_multiple_outline": "folder-copy", "checkbox_marked_outline": "checkbox view-task", "account_group_outline": "preferences-system-users system-users", "wrench_outline": "tools",
    "rotate_left": "object-rotate-left", "rotate_right": "object-rotate-right", "image_outline": "viewimage image-x-generic-symbolic", "format_letter_case": "preferences-desktop-font",
    "calculator_variant_outline": "accessories-calculator", "palette_outline": "preferences-desktop-color color-management", "puzzle_outline": "preferences-plugin plugins",
}
COLOURS = {"red": "folder-red", "yellow": "folder-yellow folder-orange", "green": "folder-green", "cyan": "folder-cyan", "blue": "folder-blue", "magenta": "folder-magenta folder-violet"}
DELETE = {"trash_can_outline": "edit-delete trash-empty edit-delete-remove edit-delete-symbolic"}
PLACES = {
    "home": "user-home user-home-symbolic folder-home", "download": "folder-download folder-downloads folder-download-symbolic", "file_document": "folder-documents folder-documents-symbolic folder-text folder-txt",
    "image": "folder-pictures folder-pictures-symbolic folder-picture folder-image", "movie_open_outline": "folder-videos folder-videos-symbolic folder-video", "music": "folder-music folder-music-symbolic folder-sound",
    "monitor": "user-desktop user-desktop-symbolic folder-desktop", "trash_can_outline": "user-trash user-trash-full user-trash-full-symbolic", "folder": "folder inode-directory folder-open folder-symbolic folder-locked folder-publicshare folder-templates folder-development folder-git folder-script",
    "web": "folder-network folder-remote folder-cloud network-workgroup network-server folder-remote-symbolic", "history": "document-open-recent folder-open-recent document-open-recent-symbolic view-calendar-week view-calendar-month",
    "calendar_today": "view-calendar view-calendar-list go-jump-today view-calendar-day", "folder_search_outline": "folder-saved-search", "tag_outline": "folder-tag", "star_outline": "folder-favorites starred-symbolic",
}
DEVICES = {
    "harddisk": "drive-harddisk drive-harddisk-root drive-harddisk-symbolic drive-harddisk-encrypted drive-partition", "usb_flash_drive_outline": "drive-removable-media drive-removable-media-usb drive-removable-media-usb-pendrive",
    "disc": "media-optical media-optical-data drive-optical media-optical-video", "sd": "media-flash media-flash-sd-mmc", "cellphone": "phone smartphone multimedia-player",
    "monitor": "computer video-display", "laptop": "computer-laptop", "server_network": "network-wired network-connect network-server-database", "headphones": "audio-headphones", "folder_multiple_outline": "folder-root",
}


# ---- The small marks in the corner of an icon ----
def mark(inside, colour="Background"):
    return f'<circle class="ColorScheme-{colour}" fill="currentColor" cx="12" cy="12" r="10"/>{inside}'


MARKS = {
    "emblem-song": mark(glyph("music", "Background", 1, 14, 5, 5), "Accent"),
    "emblem-added": mark('<circle class="ColorScheme-Text" fill="none" stroke="currentColor" stroke-opacity=".6" stroke-width="1.6" cx="12" cy="12" r="8.6"/>'),      # choose
    "emblem-remove emblem-checked emblem-success": mark(glyph("check", "Background", 1, 15, 4.5, 4.5), "Accent"),      # chosen
    "emblem-symbolic-link": mark(glyph("link_variant", "Text", 0.85, 15, 4.5, 4.5)),
    "emblem-locked emblem-readonly emblem-unreadable emblem-encrypted-locked emblem-unavailable": mark(glyph("lock", "Text", 0.85, 13, 5.5, 5.5)),
}


def write(folder, names, svg):
    folder.mkdir(parents=True, exist_ok=True)
    for name in names.split() if isinstance(names, str) else names:
        (folder / f"{name}.svg").write_text(svg)


def main():
    fresh = OUT.with_name(OUT.name + ".new")
    shutil.rmtree(fresh, ignore_errors=True)
    sizes = {"places/64": ("Places", 64, 33, 512), "mimetypes/64": ("MimeTypes", 64, 33, 512), "mimetypes/22": ("MimeTypes", 22, 8, 32), "places/22": ("Places", 22, 8, 32),
             "actions/22": ("Actions", 22, 8, 128), "devices/22": ("Devices", 22, 8, 128), "emblems/22": ("Emblems", 22, 8, 128)}
    for symbol, names in FOLDERS.items():
        write(fresh / "places/64", names, HEAD.format(64, folder(symbol)))
    try:
        theme = json.loads((HERE.parent / "current.json").read_text())["colors"]
    except (OSError, ValueError, KeyError):
        theme = {}
    for colour, names in COLOURS.items():       # apps.py paints these again for every theme
        tint = f'fill="{theme.get(colour, "#8fd0e0")}"'
        paint = lambda svg: svg.replace('class="ColorScheme-Accent" fill="currentColor"', tint)
        write(fresh / "places/64", names, paint(HEAD.format(64, folder(None))))
        write(fresh / "places/22", names, paint(HEAD.format(24, glyph("folder", "Accent"))))
    types = {p.stem for size in ("64", "32", "22", "16") for p in (BREEZE / "mimetypes" / size).glob("*.svg")}
    types |= {"text-x-generic", "text-plain", "application-octet-stream", "unknown", "application-x-zerosize", "text-x-typescript", "application-x-ruby"}
    for name in sorted(types):
        if "directory" in name:
            continue
        symbol = next((s for s, fits in FILES if re.search(fits, name)), "file_question_outline" if name in ("unknown", "application-octet-stream") else "file_document_outline")
        write(fresh / "mimetypes/64", [name], HEAD.format(64, sheet(symbol)))
        write(fresh / "mimetypes/22", [name], HEAD.format(24, glyph(symbol or "file_outline_plain", "Accent") if symbol else glyph("file_document_outline", "Text", 0.7)))
    for table, folder_ in ((PLACES, "places/22"), (ACTIONS, "actions/22"), (DEVICES, "devices/22")):
        for symbol, names in table.items():
            for name in names.split():
                own = folder_ == "places/22" and name.startswith(("folder", "inode", "user"))       # in lists, as coloured as the big ones
                write(fresh / folder_, [name], HEAD.format(24, glyph(symbol.strip(), "Accent") if own else glyph(symbol.strip(), "Text", 0.85)))
    for names, drawing in MARKS.items():
        write(fresh / "emblems/22", names, HEAD.format(24, drawing))
    for symbol, names in DELETE.items():
        write(fresh / "actions/22", names, HEAD.format(24, glyph(symbol, "NegativeText")))
    text = ("[Icon Theme]\nName=Wallpaper files\nComment=Folders, files and symbols in the wallpaper's colours\nInherits=breeze-dark,hicolor\n"
            "FollowsColorScheme=true\nDirectories=" + ",".join(sizes) + "\n")
    for name, (context, size, small, large) in sizes.items():
        text += f"\n[{name}]\nSize={size}\nMinSize={small}\nMaxSize={large}\nType=Scalable\nContext={context}\n"
    (fresh / "index.theme").write_text(text)
    shutil.rmtree(OUT, ignore_errors=True)
    fresh.rename(OUT)


main()
