"""One function per app. Each writes that app's colour file and, where the app
allows it, tells running copies to reload. `c` is the palette dict."""
import json
import math
import os
import re
import shlex
import shutil
import signal
import struct
import subprocess
import zipfile
import zlib
from pathlib import Path

import app_icons
import calm_icons
import palette
from index import CACHE, write_atomic

HERE = Path(__file__).resolve().parent
HOME = Path.home()
CONFIG = HOME / ".config"
DATA = HOME / ".local/share"
ONLYOFFICE_PLUGIN = "data/sdkjs-plugins/{5B1D7C52-3E0A-4C86-9C1F-7A4E5D2B9F10}"
GTK_THEMES = ("Wallpaper-1", "Wallpaper-2")


def quiet(*cmd):
    subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10)


def signal_all(name, sig):
    """Signal this user's processes called `name`."""
    quiet("pkill", f"-{signal.Signals(sig).name[3:]}", "-u", str(os.getuid()), "-x", name)


def rgb(h):
    return ",".join(str(int(h[i:i + 2], 16)) for i in (1, 3, 5))


def hyprland(c):
    lua = (f'hl.config({{ general = {{ col = {{ '
           f'active_border = "rgba({c["accent"][1:]}e6)", '
           f'inactive_border = "rgba({c["line"][1:]}80)" }} }}, '
           f'group = {{ col = {{ border_active = "rgba({c["accent"][1:]}e6)", border_inactive = "rgba({c["line"][1:]}80)" }}, '
           f'groupbar = {{ text_color = "rgb({c["text"][1:]})", '
           f'col = {{ active = "rgb({c["accent"][1:]})", inactive = "rgb({c["line"][1:]})" }} }} }} }})')
    write_atomic(CONFIG / "hypr/theme-colors.lua", "-- Written by the theme switcher\n" + lua + "\n")
    quiet("hyprctl", "eval", lua)


def screen_size():
    """Of the screen in use, as the bar counts it (after scaling)."""
    try:
        screens = json.loads(subprocess.run(["hyprctl", "monitors", "-j"], capture_output=True, timeout=5).stdout)
        s = next((s for s in screens if s["focused"]), screens[0])
        w, h = round(s["width"] / s["scale"]), round(s["height"] / s["scale"])
        w, h = (h, w) if s["transform"] % 2 else (w, h)       # turned on its side
        if w >= 640 and h >= 480:
            return w, h
    except Exception:                          # not in Hyprland, such as while installing
        pass
    return 1920, 1080


def clear_colour(accent, thumb, x, w, screen):
    """Colour for something on the bare wallpaper, x to x + w along the bar. The accent if it is
    clear there, else the same hue made just light or dark enough to stand out."""
    y, h = 0, 22                               # the bar
    wide, high = screen
    raw = subprocess.run(
        ["ffmpeg", "-nostdin", "-loglevel", "error", "-i", thumb, "-vf",
         f"scale={wide}:{high}:force_original_aspect_ratio=increase,crop={wide}:{high},"
         f"crop={w}:{h}:{x}:{y},scale={w // 2}:{h // 2}:flags=area,format=rgb24",
         "-frames:v", "1", "-f", "rawvideo", "-"], capture_output=True, timeout=20).stdout
    if not raw:
        return accent

    def light(r, g, b):
        return 0.2126 * palette.LIN[r] + 0.7152 * palette.LIN[g] + 0.0722 * palette.LIN[b]

    behind = [light(*raw[i:i + 3]) for i in range(0, len(raw), 3)]

    def contrast(colour):                      # WCAG ratio, on the hardest fifth of the spot
        own = light(*bytes.fromhex(colour[1:]))
        ratios = sorted((max(own, o) + 0.05) / (min(own, o) + 0.05) for o in behind)
        return ratios[len(ratios) // 5]

    L, a, b = palette.rgb_to_oklab(*bytes.fromhex(accent[1:]))
    shades = [accent] + [palette.oklch_hex(l / 100, math.hypot(a, b), math.degrees(math.atan2(b, a)))
                         for l in sorted(range(14, 98, 2), key=lambda l: abs(l / 100 - L))]
    return next((s for s in shades if contrast(s) >= 4.5), None) or max(shades, key=contrast)


def waybar(c):
    c = {**c}
    screen = screen_size()
    for name, x, w in (("spark", screen[0] - 199, 50), ("tune", 50, 300)):    # the Claude icon, the music
        try:
            c[name] = clear_colour(
                c["accent"], json.loads((HERE / "current.json").read_text())["thumb"], x, w, screen)
        except Exception:                      # never lose the bar's colours over one of these
            c[name] = c["accent"]
    write_atomic(CONFIG / "waybar/colors.css",
                 "/* Written by the theme switcher */\n"
                 + "".join(f"@define-color {k} {v};\n" for k, v in c.items()))
    os.utime(CONFIG / "waybar/style.css")      # Waybar restyles in place when this changes


def rofi(c):
    names = {"bg": "bg", "fg": "text", "accent": "accent", "secondary": "accent2",
             "selected-bg": "hover", "muted": "muted", "border-color": "accent",
             "raised": "raised", "line": "line"}
    write_atomic(CONFIG / "rofi/colors.rasi",
                 "/* Written by the theme switcher */\n* {\n"
                 + "".join(f"    {k}: {c[v]};\n" for k, v in names.items())
                 + f'    panel: {mix(c["bg"], c["text"], .06)};\n    edge: {mix(c["bg"], c["text"], .2)};\n'
                 + f'    cover-image: url("{launcher_cover()}", both);\n}}\n')
    app_icons.build(c)
    calm_icons.build()
    refresh_launcher()


def refresh_launcher():
    """Rofi can't reload its colours, so an open launcher is swapped for a new one.
    Hyprland starts it, so apps opened from it get their usual environment."""
    pids = subprocess.run(["pgrep", "-u", str(os.getuid()), "-x", "rofi"], capture_output=True, text=True).stdout.split()
    for pid in pids:
        try:
            args = Path(f"/proc/{pid}/cmdline").read_text().split("\0")[:-1]
        except OSError:
            continue                    # closed in the meantime
        if "-show" in args:             # not the wallpaper picker or other menus
            command = shlex.join(args + ["-replace"] * ("-replace" not in args))
            quiet("hyprctl", "dispatch", f"hl.dsp.exec_cmd({json.dumps(command)})")
            return


def busiest(picture, shape):
    """Where a strip of this shape (width / height) shows the most of a picture: 0 is its left end, 1 its right."""
    try:
        # One row: how much there is to see in each of 100 columns
        row = subprocess.run(["ffmpeg", "-nostdin", "-loglevel", "error", "-i", picture, "-frames:v", "1", "-vf",
                              "scale=400:-2,format=gray,sobel,scale=100:1:flags=area", "-f", "rawvideo", "-"],
                             capture_output=True, timeout=10).stdout
        size = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height", "-of", "csv=p=0", picture],
                              capture_output=True, text=True, timeout=10).stdout.strip().split(",")
        wide = round(100 * shape * int(size[1]) / int(size[0]))
        if len(row) < 100 or not 0 < wide < 100:
            return 0.5
        # The middle wins when nothing stands out
        best = max(range(101 - wide), key=lambda x: sum(row[x:x + wide]) * (1 - 0.15 * abs(2 * x / (100 - wide) - 1)))
        return best / (100 - wide)
    except (OSError, ValueError, IndexError, subprocess.TimeoutExpired):
        return 0.5


def launcher_cover():
    """The wallpaper cropped to the picture panel in rofi/themes/launcher.rasi."""
    cover = CACHE / "launcher.png"
    tmp = cover.with_name(".launcher.png")
    thumb = json.loads((HERE / "current.json").read_text())["thumb"]
    done = subprocess.run(["ffmpeg", "-nostdin", "-loglevel", "error", "-y", "-i", thumb, "-frames:v", "1", "-vf",
                           "scale=220:458:force_original_aspect_ratio=increase:flags=lanczos,"
                           f"crop=220:458:(iw-ow)*{busiest(thumb, 220 / 458):.3f}", tmp], timeout=10)
    if done.returncode == 0:
        tmp.replace(cover)
    return cover


def dunst(c):
    """Colours only; the shape is in dunstrc.d/50-look.conf."""
    soft = f'    background = "{c["bg"]}f2"\n    foreground = "{c["text"]}"\n    highlight = "{c["accent"]}"\n'
    edge = mix(c["bg"], c["text"], .16)
    write_atomic(CONFIG / "dunst/dunstrc.d/90-theme.conf",
                 "# Written by the theme switcher\n"
                 f'[global]\n    frame_color = "{edge}"\n'
                 f'[urgency_low]\n{soft}    frame_color = "{edge}"\n'
                 f'[urgency_normal]\n{soft}    frame_color = "{edge}"\n'
                 f'[urgency_critical]\n{soft}    frame_color = "{c["red"]}"\n')
    if subprocess.run(["pgrep", "-u", str(os.getuid()), "-x", "dunst"], stdout=subprocess.DEVNULL).returncode == 0:
        quiet("dunstctl", "reload")            # asking would start it, which fails without a desktop


def kitty(c):
    ansi = [c["hover"], c["red"], c["green"], c["yellow"], c["blue"], c["magenta"], c["cyan"], c["text"],
            c["muted"], c["red"], c["green"], c["yellow"], c["blue"], c["magenta"], c["cyan"], c["text"]]
    keys = {"background": "bg", "foreground": "text", "selection_background": "accent",
            "selection_foreground": "bg", "cursor": "accent", "cursor_text_color": "bg",
            "url_color": "accent2", "active_border_color": "accent", "inactive_border_color": "line",
            "active_tab_background": "bg", "active_tab_foreground": "accent",
            "inactive_tab_background": "bg", "inactive_tab_foreground": "muted",
            "tab_bar_background": "bg"}
    write_atomic(CONFIG / "kitty/theme.conf",
                 "# Written by the theme switcher\n"
                 + "".join(f"{k} {c[v]}\n" for k, v in keys.items())
                 + "".join(f"color{n} {v}\n" for n, v in enumerate(ansi)))
    welcome_picture()
    welcome_colours(c)
    signal_all("kitty", signal.SIGUSR1)


def welcome_colours(c):
    """The welcome text in new terminals, in the theme's own colours."""
    path = CONFIG / "fastfetch/config.jsonc"
    if not path.exists():
        return
    old = path.read_text()
    code = lambda colour: "38;2;" + rgb(colour).replace(",", ";")
    new = re.sub(r'"color": \{ "keys": "[^"]*", "title": "[^"]*" \}', f'"color": {{ "keys": "{code(c["accent"])}", "title": "{code(c["accent"])}" }}', old)
    new = re.sub(r'\{#1;[\d;]*\}Welcome', f'{{#1;{code(c["accent"])}}}Welcome', new)
    if new != old:
        write_atomic(path, new)


def welcome_picture():
    """The wallpaper with rounded corners, shown by fastfetch in new terminals."""
    w, h, r = 468, 418, 22
    out, mask = CACHE / "terminal.png", CACHE / f"corners-{w}x{h}-{r}.png"
    tmp = out.with_name(".terminal.png")
    ffmpeg = ["ffmpeg", "-nostdin", "-loglevel", "error", "-y"]
    if not mask.exists():               # slow to draw, so only once
        corner = f"hypot(max(0,abs(X+0.5-{w}/2)-{w}/2+{r}),max(0,abs(Y+0.5-{h}/2)-{h}/2+{r}))"
        subprocess.run([*ffmpeg, "-f", "lavfi", "-i", f"color=black:s={w}x{h},format=gray,geq=lum='255*clip({r}+0.5-{corner},0,1)'",
                        "-frames:v", "1", mask], timeout=10)
    thumb = json.loads((HERE / "current.json").read_text())["thumb"]
    done = subprocess.run([*ffmpeg, "-i", thumb, "-i", mask, "-filter_complex",
                           f"[0]scale={w}:{h}:force_original_aspect_ratio=increase:flags=lanczos,crop={w}:{h},format=gbrp[p];"
                           "[1]format=gray[m];[p][m]alphamerge", "-frames:v", "1", tmp], timeout=10)
    if done.returncode == 0:
        tmp.replace(out)


def btop(c):
    t = {"main_bg": "bg", "main_fg": "text", "title": "text", "hi_fg": "accent", "selected_bg": "hover",
         "selected_fg": "accent", "inactive_fg": "line", "graph_text": "muted", "meter_bg": "line",
         "proc_misc": "accent2", "cpu_box": "line", "mem_box": "line", "net_box": "line",
         "proc_box": "line", "div_line": "line"}
    for g in ("temp", "cpu", "used", "process"):
        t.update({f"{g}_start": "accent", f"{g}_mid": "accent2", f"{g}_end": "red"})
    for g in ("free", "cached", "available", "download", "upload"):
        t.update({f"{g}_start": "line", f"{g}_mid": "accent2", f"{g}_end": "accent"})
    write_atomic(CONFIG / "btop/themes/wallpaper.theme",
                 "".join(f'theme[{k}]="{c[v]}"\n' for k, v in t.items()))
    signal_all("btop", signal.SIGUSR2)


def vscode(c):
    path = CONFIG / "Code - OSS/User/settings.json"
    if not path.exists():
        return
    settings = json.loads(path.read_text() or "{}")   # comments in the file -> error, file untouched
    groups = {
        "bg": "editor.background sideBar.background activityBar.background titleBar.activeBackground "
              "titleBar.inactiveBackground statusBar.background statusBar.noFolderBackground panel.background "
              "terminal.background editorGroupHeader.tabsBackground tab.inactiveBackground "
              "editorGutter.background sideBarSectionHeader.background breadcrumb.background button.foreground "
              "badge.foreground activityBarBadge.foreground",
        "raised": "tab.activeBackground input.background dropdown.background editorWidget.background "
                  "quickInput.background menu.background notifications.background editor.lineHighlightBackground "
                  "editorHoverWidget.background editorSuggestWidget.background",
        "hover": "list.activeSelectionBackground list.inactiveSelectionBackground list.hoverBackground "
                 "menu.selectionBackground editorSuggestWidget.selectedBackground",
        "line": "sideBar.border activityBar.border panel.border titleBar.border statusBar.border "
                "editorGroup.border tab.border input.border editorWidget.border editorIndentGuide.background1 "
                "editorGroupHeader.tabsBorder menu.border",
        "muted": "tab.inactiveForeground activityBar.inactiveForeground editorLineNumber.foreground "
                 "titleBar.inactiveForeground statusBar.foreground descriptionForeground",
        "text": "foreground editor.foreground sideBar.foreground titleBar.activeForeground tab.activeForeground "
                "terminal.foreground list.activeSelectionForeground menu.foreground terminal.ansiWhite "
                "terminal.ansiBrightWhite",
        "accent": "focusBorder button.background badge.background activityBar.foreground tab.activeBorderTop "
                  "editorCursor.foreground editorLineNumber.activeForeground progressBar.background "
                  "activityBarBadge.background activityBar.activeBorder panelTitle.activeBorder "
                  "list.highlightForeground textLink.foreground terminalCursor.foreground",
    }
    colours = {name: c[k] for k, names in groups.items() for name in names.split()}
    colours["editor.selectionBackground"] = c["accent"] + "40"
    for n in ("red", "green", "yellow", "blue", "magenta", "cyan"):
        colours[f"terminal.ansi{n.title()}"] = colours[f"terminal.ansiBright{n.title()}"] = c[n]
    settings.setdefault("workbench.colorCustomizations", {}).update(colours)
    write_atomic(path, json.dumps(settings, indent=4, ensure_ascii=False) + "\n")


def gtk(c):
    names = {"window_bg_color": "bg", "window_fg_color": "text", "view_bg_color": "raised", "view_fg_color": "text",
             "headerbar_bg_color": "bg", "headerbar_fg_color": "text", "headerbar_backdrop_color": "bg",
             "sidebar_bg_color": "bg", "sidebar_fg_color": "text", "sidebar_backdrop_color": "bg",
             "card_bg_color": "raised", "card_fg_color": "text", "popover_bg_color": "raised",
             "popover_fg_color": "text", "dialog_bg_color": "raised", "dialog_fg_color": "text",
             "accent_bg_color": "accent", "accent_fg_color": "bg", "accent_color": "accent",
             "destructive_color": "red", "success_color": "green", "warning_color": "yellow", "error_color": "red"}
    # libadwaita apps only read named colours, once, when they start.
    write_atomic(CONFIG / "gtk-4.0/gtk.css", "/* Written by the theme switcher */\n" + "".join(
        f"@define-color {k} {c[v]};\n" for k, v in names.items()))
    # Every other GTK app reloads when the theme's *name* changes, so alternate between two.
    # The stock theme has its colours baked in, hence real rules on top of it.
    rules = """
window.background, dialog.background { background-color: %(bg)s; color: %(text)s; }
headerbar, .titlebar, menubar { background: %(bg)s; color: %(text)s; border-color: transparent; box-shadow: none; }
toolbar, .inline-toolbar, actionbar, actionbar > revealer > box, statusbar { background: %(bg)s; border-color: transparent; box-shadow: none; }
textview text, treeview.view, list, iconview { background-color: %(bg)s; color: %(text)s; }
.background treeview.view header button:not(.titlebutton), .background treeview.view header button:not(.titlebutton):hover { background: %(bg)s; color: %(muted)s; border-color: transparent; border-radius: 0; }
frame > border, scrolledwindow, viewport { border-color: alpha(%(text)s, .07); }
separator { background: alpha(%(text)s, .08); }
.background entry, .background spinbutton { background: alpha(%(text)s, .06); color: %(text)s; border: 1px solid alpha(%(text)s, .08); border-radius: 10px; box-shadow: none; }
.background spinbutton entry { background: none; border-color: transparent; }
.background entry:focus, .background spinbutton:focus { border-color: %(accent)s; }
.background button:not(.titlebutton) { background: alpha(%(text)s, .07); color: %(text)s; border: 1px solid alpha(%(text)s, .06); border-radius: 10px; box-shadow: none; text-shadow: none; }
.background button:not(.titlebutton):hover { background: alpha(%(text)s, .13); }
.background button:not(.titlebutton):active { background: alpha(%(text)s, .18); }
.background .linked > button, .background .linked > combobox button { border-radius: 0; }
.background .linked > button:first-child { border-radius: 10px 0 0 10px; }
.background .linked > button:last-child { border-radius: 0 10px 10px 0; }
.background .linked > button:only-child { border-radius: 10px; }
.background spinbutton button, .background button.flat { background: transparent; border-color: transparent; }
.background button.flat:hover { background: alpha(%(text)s, .09); }
menu, popover.background, popover > contents { background: %(raised)s; color: %(text)s; border: 1px solid alpha(%(text)s, .12); border-radius: 13px; }
menu { padding: 5px; }
menu menuitem, popover modelbutton { border-radius: 8px; padding: 6px 10px; }
menu menuitem:hover, popover modelbutton:hover { background: alpha(%(accent)s, .22); color: %(text)s; }
tooltip, tooltip.background { background: %(raised)s; color: %(text)s; border: 1px solid alpha(%(text)s, .12); border-radius: 9px; }
notebook > header { background: %(bg)s; border-color: transparent; padding: 6px; }
notebook > stack { background: %(bg)s; }
notebook > header tab { border: none; box-shadow: none; border-radius: 10px; padding: 5px 13px; margin: 0 2px; min-height: 22px; color: %(muted)s; background: transparent; }
notebook > header tab:hover { background: alpha(%(text)s, .08); box-shadow: none; }
notebook > header tab:checked { background: alpha(%(accent)s, .22); box-shadow: none; color: %(text)s; }
.background button:checked { background: alpha(%(accent)s, .26); color: %(accent)s; border-color: transparent; }
.background button.suggested-action, .background button.default { background: %(accent)s; color: %(bg)s; border-color: transparent; }
scale trough, progressbar trough, levelbar trough { background: alpha(%(text)s, .12); border: none; border-radius: 6px; min-height: 6px; min-width: 6px; }
scale highlight, progressbar progress { background: %(accent)s; border: none; border-radius: 6px; min-height: 6px; min-width: 6px; }
scale slider { background: %(text)s; border: none; border-radius: 9px; min-width: 16px; min-height: 16px; margin: -5px; box-shadow: 0 1px 4px alpha(black, .4); }
scale marks { color: %(muted)s; }
switch { background: alpha(%(text)s, .16); border: none; border-radius: 14px; }
switch:checked { background: %(accent)s; }
switch slider { background: %(text)s; border: none; border-radius: 14px; box-shadow: none; }
switch:checked slider { background: %(bg)s; }
check, radio { background: alpha(%(text)s, .07); border: 1px solid alpha(%(text)s, .28); box-shadow: none; color: %(bg)s; }
check { border-radius: 5px; }
check:checked, radio:checked { background: %(accent)s; border-color: %(accent)s; color: %(bg)s; }
scrollbar { background: transparent; border: none; }
scrollbar slider { background: alpha(%(text)s, .24); border-radius: 8px; }
scrollbar slider:hover { background: %(accent)s; }
treeview.view:selected, row:selected { background-color: alpha(%(accent)s, .24); color: %(text)s; }
row { border-radius: 10px; }
filechooser #pathbarbox { background: %(bg)s; border-color: transparent; }
filechooser treeview.view { outline-color: transparent; }
textview text selection, entry selection { background-color: %(accent)s; color: %(bg)s; }
""" % c
    # Outrank the stock theme's more specific selectors
    rules = re.sub(r"(?m)^([^{\n]+) \{", lambda m: ", ".join(
        sel + ":not(.a):not(.b):not(.c):not(.d)" for sel in m[1].split(", ")) + " {", rules)
    key = ("org.gnome.desktop.interface", "gtk-theme")
    now = subprocess.run(["gsettings", "get", *key], capture_output=True, text=True, timeout=10).stdout.strip(" '\n")
    name = GTK_THEMES[now == GTK_THEMES[0]]
    for version, stock in (("3.0", "Adwaita/gtk-contained-dark.css"), ("4.0", "Default/gtk-dark.css")):
        for file in ("gtk.css", "gtk-dark.css"):       # the second is for apps that ask for dark
            write_atomic(DATA / f"themes/{name}/gtk-{version}/{file}",
                         f'@import url("resource:///org/gtk/libgtk/theme/{stock}");\n{rules}')
    quiet("gsettings", "set", *key, name)


def kde(c):
    """Dolphin and other KDE apps read a named colour scheme."""
    base = {"DecorationFocus": "accent", "DecorationHover": "accent", "ForegroundActive": "accent",
            "ForegroundInactive": "muted", "ForegroundLink": "accent2", "ForegroundNegative": "red",
            "ForegroundNeutral": "yellow", "ForegroundNormal": "text", "ForegroundPositive": "green",
            "ForegroundVisited": "magenta"}
    sets = {"Window": ("bg", "raised"), "View": ("raised", "bg"), "Button": ("hover", "raised"),
            "Tooltip": ("raised", "bg"), "Complementary": ("bg", "raised"), "Header": ("bg", "raised"),
            "Selection": ("accent", "accent2")}
    out = "[General]\nName=Wallpaper\nColorScheme=Wallpaper\n"
    for name, (bg, alt) in sets.items():
        out += f"\n[Colors:{name}]\nBackgroundNormal={rgb(c[bg])}\nBackgroundAlternate={rgb(c[alt])}\n"
        for k, v in base.items():
            on_accent = name == "Selection" and k.startswith("Foreground")
            out += f"{k}={rgb(c['bg' if on_accent else v])}\n"
    out += (f"\n[WM]\nactiveBackground={rgb(c['bg'])}\nactiveForeground={rgb(c['text'])}\n"
            f"inactiveBackground={rgb(c['bg'])}\ninactiveForeground={rgb(c['muted'])}\n")
    for name in ("red", "yellow", "green", "cyan", "blue", "magenta"):      # folders you gave a colour
        for icon in (DATA / "icons/wallpaper-files").glob(f"places/*/folder-{name}.svg"):
            write_atomic(icon, re.sub(r'fill="#\w{6}"', f'fill="{c[name]}"', icon.read_text()))
    write_atomic(DATA / "color-schemes/Wallpaper.colors", out)   # running apps: see qt-plugin/


def firefox(c):
    """Toolbar and tabs. Firefox only reads this when it starts."""
    css = f"""/* Written by the theme switcher */
:root {{
  --lwt-accent-color: {c['bg']} !important; --lwt-text-color: {c['text']} !important;
  --toolbar-bgcolor: {c['raised']} !important; --toolbar-color: {c['text']} !important;
  --tab-selected-bgcolor: {c['hover']} !important; --tab-selected-textcolor: {c['accent']} !important;
  --toolbar-field-background-color: {c['hover']} !important; --toolbar-field-color: {c['text']} !important;
  --toolbar-field-focus-background-color: {c['hover']} !important; --toolbar-field-focus-color: {c['text']} !important;
  --arrowpanel-background: {c['raised']} !important; --arrowpanel-color: {c['text']} !important;
  --sidebar-background-color: {c['bg']} !important; --sidebar-text-color: {c['text']} !important;
}}
#navigator-toolbox {{ background-color: {c['bg']} !important; color: {c['text']} !important; border-color: {c['line']} !important; }}
"""
    pref = 'user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);'
    for prefs in (CONFIG / "mozilla/firefox").glob("*/prefs.js"):
        chrome, user = prefs.parent / "chrome/userChrome.css", prefs.parent / "user.js"
        if chrome.exists() and "theme switcher" not in chrome.read_text():
            continue                           # never replace a userChrome you wrote yourself
        write_atomic(chrome, css)
        old = user.read_text() if user.exists() else ""
        if pref not in old:
            write_atomic(user, old + pref + "\n")


def mix(a, b, part):
    """`part` of colour b mixed into colour a."""
    return "#" + "".join(f"{round(int(a[i:i + 2], 16) * (1 - part) + int(b[i:i + 2], 16) * part):02x}" for i in (1, 3, 5))


def vivaldi(c):
    """Loaded at startup by Vivaldi's custom CSS folder, and live by system/vivaldi.js."""
    folder = CONFIG / "vivaldi/custom-css"
    if not folder.is_dir():
        return
    bg, text, accent, black = c["bg"], c["text"], c["accent"], "#000000"
    v = {"Bg": bg, "BgAlphaBlur": bg + "cc", "BgDark": mix(bg, black, .15), "BgDarker": mix(bg, black, .3),
         "BgLight": c["raised"], "BgLighter": c["hover"], "BgLightIntense": c["raised"],
         "BgIntense": mix(bg, black, .25), "BgIntenser": mix(bg, black, .4), "BgInverse": c["raised"],
         "BgInverser": c["hover"], "BgFaded": c["raised"],
         "Fg": text, "FgIntense": text, "FgFaded": mix(text, bg, .15), "FgFadedMore": mix(text, bg, .3),
         "FgFadedMost": c["muted"], "HighlightBg": accent, "HighlightBgFaded": mix(accent, text, .3),
         "HighlightBgDark": mix(accent, black, .15), "HighlightFg": bg,
         "AccentBg": c["raised"], "AccentBgAlphaBlur": c["raised"] + "cc", "AccentBgDark": bg,
         "AccentBgDarker": mix(bg, black, .15), "AccentBgFaded": c["hover"], "AccentBgFadedMore": c["hover"],
         "AccentBgFadedMost": c["line"], "AccentBorder": c["line"], "AccentBorderDark": c["line"],
         "AccentFg": text, "AccentFgFaded": c["muted"],
         "Border": c["line"], "BorderDisabled": c["hover"], "BorderSubtle": c["hover"], "BorderIntense": c["line"],
         "SuccessBg": c["green"], "SuccessFg": bg, "WarningBg": c["yellow"], "WarningFg": bg,
         "ErrorBg": c["red"], "ErrorFg": bg}
    for side in ("Top", "Right", "Bottom", "Left", "Center"):     # text and tint over the frame
        v.update({f"Image{side}Bg": bg, f"Image{side}BgAlpha": bg + "8c", f"Image{side}BgAlphaHeavy": bg + "59",
                  f"Image{side}Fg": text, f"Image{side}FgAlpha": text + "99", f"Image{side}FgAlphaHeavy": text + "0d"})
    write_atomic(folder / "theme-colors.css", "/* Written by the theme switcher */\n#browser {\n"
                 + "".join(f"  --color{k}: {x} !important;\n" for k, x in v.items())
                 # Vivaldi's own themes put a picture behind the frame
                 + f"  background-image: none !important;\n  background-color: {bg} !important;\n}}\n")


def spotify(c):
    """Read every second by system/spotify.js."""
    colours = {k: c[k] for k in ("bg", "raised", "hover", "line", "text", "muted", "accent")}
    write_atomic(CONFIG / "theme/spotify.json", json.dumps(colours) + "\n")


def interpolate(anchors, light):
    """Grey of this lightness on the theme's own scale; anchors are (lightness, colour)."""
    for (l0, c0), (l1, c1) in zip(anchors, anchors[1:]):
        if light <= l1:
            return mix(c0, c1, (light - l0) / (l1 - l0))
    return anchors[-1][1]


def retint(colour, accent, anchors, hues):
    """Move one colour of an app's stock dark theme onto the palette. Greys follow the
    anchors; accents (hue within `hues`) keep their lightness, so text on them stays
    readable; the rest (red errors, contact colours) stays."""
    L, a, b = palette.rgb_to_oklab(*(int(colour[i:i + 2], 16) for i in (1, 3, 5)))
    chroma, hue, alpha = math.hypot(a, b), math.degrees(math.atan2(b, a)) % 360, colour[7:]
    if chroma < 0.045:
        return interpolate(anchors, L) + alpha
    if not hues[0] <= hue <= hues[1]:
        return colour
    _, a, b = palette.rgb_to_oklab(*(int(accent[i:i + 2], 16) for i in (1, 3, 5)))
    return palette.oklch_hex(L, min(chroma, math.hypot(a, b) * 1.3), math.degrees(math.atan2(b, a)) % 360) + alpha


def solid_png(colour, size=64):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    row = b"\0" + bytes(int(colour[i:i + 2], 16) for i in (1, 3, 5)) * size
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(row * size)) + chunk(b"IEND", b""))


def telegram(c):
    """Telegram watches its theme file, once this one has been chosen in its settings."""
    black, bg = "#000000", c["bg"]
    greys = [(0, black), (.21, mix(bg, black, .25)), (.30, bg), (.345, c["raised"]), (.40, c["hover"]),
             (.46, c["line"]), (.64, c["muted"]), (.97, c["text"])]
    out = []
    for line in (HERE / "bases/telegram.txt").read_text().splitlines():
        key, value = line.rstrip(";").split(": ")
        out.append(f"{key}: {retint(value, c['accent'], greys, (160, 200)) if value[0] == '#' else value};")
    path = CONFIG / "theme/wallpaper.tdesktop-theme"
    tmp = path.with_name(".telegram.tmp")
    with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("colors.tdesktop-theme", "\n".join(out) + "\n")
        z.writestr("tiled.png", solid_png(mix(bg, black, .2)))       # behind the messages
    tmp.replace(path)


def onlyoffice(c):
    """The frame reads this when OnlyOffice starts; onlyoffice-plugin/ keeps open editors
    in step. The page itself stays white, as it will print."""
    if not (CONFIG / "onlyoffice").is_dir():
        return
    greys = [(0, "#000000"), (.25, c["bg"]), (.37, c["raised"]), (.46, c["hover"]), (.52, c["line"]),
             (.66, c["muted"]), (.96, c["text"])]
    base = json.loads((HERE / "bases/onlyoffice.json").read_text())
    colours = {k: retint(v, c["accent"], greys, (245, 275))
               if v[0] == "#" and k != "canvas-content-background" else v for k, v in base.items()}
    theme = json.dumps({"id": "theme-wallpaper", "name": "Wallpaper", "type": "dark", "colors": colours})
    app = DATA / "onlyoffice/desktopeditors"
    write_atomic(app / "uithemes/wallpaper.json", theme)
    if (app / ONLYOFFICE_PLUGIN).is_dir():
        write_atomic(app / ONLYOFFICE_PLUGIN / "colors.js", f"theme({theme});\n")


def gedit(c):
    """Also used by other editors built on GtkSourceView. Read when they start."""
    styles = {
        "text": ("text", "bg"), "selection": ("bg", "accent"), "cursor": ("accent", None),
        "current-line": (None, "raised"), "line-numbers": ("muted", "bg"), "current-line-number": ("accent", "raised"),
        "bracket-match": ("accent", "hover"), "bracket-mismatch": ("bg", "red"), "search-match": ("bg", "yellow"),
        "right-margin": ("line", "line"), "draw-spaces": ("line", None), "background-pattern": (None, "raised"),
        "def:comment": ("muted", None), "def:string": ("green", None), "def:constant": ("yellow", None),
        "def:number": ("yellow", None), "def:special-char": ("cyan", None), "def:keyword": ("magenta", None),
        "def:statement": ("magenta", None), "def:type": ("cyan", None), "def:function": ("blue", None),
        "def:identifier": ("text", None), "def:preprocessor": ("accent2", None), "def:builtin": ("blue", None),
        "def:heading": ("accent", None), "def:link-text": ("accent2", None), "def:error": ("red", None),
        "def:warning": ("yellow", None), "diff:added-line": ("green", None), "diff:removed-line": ("red", None)}
    rows = ""
    for name, (fg, bg) in styles.items():
        rows += f'  <style name="{name}"' + (f' foreground="{c[fg]}"' if fg else "")
        rows += (f' background="{c[bg]}"' if bg else "") + (' italic="true"' if name == "def:comment" else "") + "/>\n"
    write_atomic(DATA / "libgedit-gtksourceview-300/styles/wallpaper.xml",
                 '<?xml version="1.0" encoding="UTF-8"?>\n<!-- Written by the theme switcher -->\n'
                 '<style-scheme id="wallpaper" name="Wallpaper" kind="dark">\n' + rows + "</style-scheme>\n")


def kate(c):
    """Text colours for Kate and KWrite. Read when they start."""
    code = {"Normal": "text", "Variable": "text", "Keyword": "magenta", "ControlFlow": "magenta", "Import": "magenta",
            "Preprocessor": "accent2", "Function": "blue", "BuiltIn": "blue", "Extension": "blue", "Attribute": "blue",
            "DataType": "cyan", "Constant": "yellow", "DecVal": "yellow", "BaseN": "yellow", "Float": "yellow",
            "Char": "green", "String": "green", "VerbatimString": "green", "SpecialString": "green",
            "SpecialChar": "cyan", "Operator": "accent2", "Comment": "muted", "Documentation": "muted",
            "Annotation": "accent2", "CommentVar": "accent2", "Information": "accent2", "RegionMarker": "accent2",
            "Warning": "yellow", "Alert": "red", "Error": "red", "Others": "green"}
    styles = {k: {"text-color": c[v], "selected-text-color": c[v]} for k, v in code.items()}
    styles["Comment"]["italic"] = True
    tint = lambda name, part: mix(c["bg"], c[name], part)
    editor = {
        "BackgroundColor": c["bg"], "BracketMatching": tint("accent", .3), "CodeFolding": c["raised"],
        "CurrentLine": c["raised"], "CurrentLineNumber": c["accent"], "IconBorder": c["bg"], "IndentationLine": c["hover"],
        "LineNumbers": c["line"], "MarkBookmark": c["blue"], "MarkBreakpointActive": c["red"],
        "MarkBreakpointDisabled": c["magenta"], "MarkBreakpointReached": c["yellow"], "MarkError": c["red"],
        "MarkExecution": c["muted"], "MarkWarning": c["yellow"], "ModifiedLines": c["yellow"],
        "ReplaceHighlight": tint("green", .4), "SavedLines": c["green"], "SearchHighlight": tint("yellow", .4),
        "Separator": c["bg"], "SpellChecking": c["red"], "TabMarker": c["line"], "TemplateBackground": c["raised"],
        "TemplateFocusedPlaceholder": tint("accent", .25), "TemplatePlaceholder": tint("accent", .15),
        "TemplateReadOnlyPlaceholder": tint("red", .15), "TextSelection": tint("accent", .32), "WordWrapMarker": c["hover"]}
    write_atomic(DATA / "org.kde.syntax-highlighting/themes/wallpaper.theme", json.dumps(
        {"metadata": {"name": "Wallpaper", "revision": 1}, "text-styles": styles, "editor-colors": editor}, indent=1) + "\n")


# The Wi-Fi popup and Neovim watch current.json themselves, so they need no entry here.
def login(c):
    """The wallpaper, sharp and blurred, for the lock and login screens. The login
    screen runs before you sign in and can't read your home, so it gets a copy."""
    here, shared = CACHE / "screen", Path("/var/lib/login-theme")
    here.mkdir(parents=True, exist_ok=True)
    picture = json.loads((HERE / "current.json").read_text())["path"]
    sharp, blurred = here / ".sharp.jpg", here / ".blurred.jpg"
    # Bright pictures are dimmed so the clock stays easy to read; dark ones are left alone
    behind = subprocess.run(["ffmpeg", "-nostdin", "-loglevel", "error", "-i", picture, "-frames:v", "1", "-vf",
                             "crop=iw*.4:ih*.25:iw*.3:ih*.12,scale=1:1:flags=area,format=gray",
                             "-f", "rawvideo", "-"], capture_output=True, timeout=60).stdout
    dim = max(.5, min(1, 116 / max(1, behind[0]))) if behind else 1
    subprocess.run(["ffmpeg", "-nostdin", "-loglevel", "error", "-y", "-i", picture, "-filter_complex",
                    "[0:v]scale=1920:1080:force_original_aspect_ratio=increase:flags=area,crop=1920:1080,"
                    f"colorchannelmixer=rr={dim:.2f}:gg={dim:.2f}:bb={dim:.2f},split[a][b];"
                    "[b]scale=640:360:flags=area,gblur=sigma=14:steps=3[c]",
                    "-map", "[a]", "-frames:v", "1", "-q:v", "2", sharp,
                    "-map", "[c]", "-frames:v", "1", "-q:v", "1", blurred], check=True, timeout=60)
    sharp.replace(here / "sharp.jpg")
    blurred.replace(here / "blurred.jpg")
    if os.access(shared, os.W_OK):
        for name in ("sharp.jpg", "blurred.jpg"):
            shutil.copyfile(here / name, shared / f".{name}")
            (shared / f".{name}").replace(shared / name)
        write_atomic(shared / "colors.json", json.dumps(c))


ALL = {"Hyprland": hyprland, "Waybar": waybar, "Rofi": rofi, "Dunst": dunst, "Kitty": kitty,
       "btop": btop, "VS Code": vscode, "GTK": gtk, "KDE": kde, "Firefox": firefox, "Vivaldi": vivaldi,
       "Spotify": spotify, "Telegram": telegram, "OnlyOffice": onlyoffice, "gedit": gedit, "Kate": kate,
       "Login": login}
