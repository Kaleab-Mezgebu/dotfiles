#!/usr/bin/env python3
"""What the Settings app can't do by itself. Your choices are in ~/.config/hypr/settings.json.

  helper.py idle       starts hypridle with your times (hypridle.service runs this)
  helper.py sleep      sleeps, unless away mode or your settings say no
  helper.py night      starts the night light with your times
  helper.py morning    a new theme once a day, if you chose that
  helper.py sun | computer | keyboards | cursors | apps      facts for the app, as JSON
"""
import glob, json, math, os, re, shutil, subprocess, sys, time
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

HOME = Path.home()
HYPR = HOME / ".config/hypr"
RUNTIME = Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp")
NEVER = 2_000_000       # seconds; 23 days, the longest hypridle can count


def choices():
    try:
        return json.loads((HYPR / "settings.json").read_text())
    except (OSError, ValueError):
        return {}


def read(path, otherwise=""):
    try:
        return Path(path).read_text().strip()
    except (OSError, UnicodeDecodeError):
        return otherwise


def says(*command):
    try:
        return subprocess.run(command, capture_output=True, text=True, timeout=5).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return ""


# ---- Idle ----
def idle():
    mine, text = choices(), read(HYPR / "hypridle.conf")
    for key, name in (("idle.saver", "screensaver_after"), ("idle.lock", "lock_after"),
                      ("idle.off", "screen_off_after"), ("idle.sleep", "sleep_after")):
        minutes = mine.get(key)
        if isinstance(minutes, (int, float)):
            seconds = int(minutes * 60) or NEVER            # 0 is never
            text = re.sub(rf"(?m)^\${name}\s*=.*$", f"${name} = {seconds}", text)
    made = RUNTIME / "hypridle.conf"
    made.write_text(text + "\n")
    os.execvp("hypridle", ["hypridle", "-c", str(made)])


def plugged_in():
    kinds = [(read(p + "/type"), read(p + "/online")) for p in glob.glob("/sys/class/power_supply/*")]
    return any(kind != "Battery" and online == "1" for kind, online in kinds)


def sleep():
    if subprocess.run(["systemctl", "--user", "is-active", "-q", "away-awake.service"]).returncode == 0:
        return
    if choices().get("idle.awake") and plugged_in():
        return
    subprocess.run(["systemctl", "suspend"])


# ---- The sun where you are: worked out here, from the time zone's city. Nothing is looked up online ----
def place():
    zone = os.path.realpath("/etc/localtime").split("/zoneinfo/")[-1]
    zone = re.sub(r"^(posix|right)/", "", zone)
    for table in ("zone.tab", "zone1970.tab"):
        for line in read("/usr/share/zoneinfo/" + table).splitlines():
            part = line.split("\t")
            if len(part) > 2 and part[2] == zone:
                numbers = re.match(r"([+-]\d+)([+-]\d+)$", part[1])
                def degrees(text, size):
                    sign, digits = -1 if text[0] == "-" else 1, text[1:]
                    d, rest = digits[:size], digits[size:]
                    return sign * (int(d) + int(rest[:2] or 0) / 60 + int(rest[2:] or 0) / 3600)
                return degrees(numbers[1], 2), degrees(numbers[2], 3), zone.split("/")[-1].replace("_", " ")
    return None


def sun(day=None):
    """Minutes after midnight, local time: (rise, set), or None where there is no night or no day."""
    where = place()
    if not where:
        return None
    lat, lon, _ = where
    day = day or date.today()
    turn = 2 * math.pi / 365 * (day.timetuple().tm_yday - 1)
    # The usual short formulas (NOAA), right to about a minute or two
    late = 229.18 * (0.000075 + 0.001868 * math.cos(turn) - 0.032077 * math.sin(turn)
                     - 0.014615 * math.cos(2 * turn) - 0.040849 * math.sin(2 * turn))
    tilt = (0.006918 - 0.399912 * math.cos(turn) + 0.070257 * math.sin(turn) - 0.006758 * math.cos(2 * turn)
            + 0.000907 * math.sin(2 * turn) - 0.002697 * math.cos(3 * turn) + 0.00148 * math.sin(3 * turn))
    height = math.cos(math.radians(90.833)) / (math.cos(math.radians(lat)) * math.cos(tilt)) - math.tan(math.radians(lat)) * math.tan(tilt)
    if abs(height) >= 1:
        return None
    half = math.degrees(math.acos(height))
    ahead = datetime(day.year, day.month, day.day, 12).astimezone().utcoffset().total_seconds() / 60
    return tuple(round(720 - 4 * (lon + side * half) - late + ahead) % 1440 for side in (1, -1))


# ---- Night light ----
FADE = 40               # minutes from normal to warm, so you never see it change
DAY = 6500


def first_night():
    """The times in hyprsunset.conf: (from, to, warmth)."""
    begin, end, warm = 20 * 60, 7 * 60, 4500
    for block in re.findall(r"profile\s*\{(.*?)\}", read(HYPR / "hyprsunset.conf"), re.S):
        at = re.search(r"time\s*=\s*(\d+):(\d+)", block)
        heat = re.search(r"temperature\s*=\s*(\d+)", block)
        if at and heat:
            begin, warm = int(at[1]) * 60 + int(at[2]), int(heat[1])
        elif at:
            end = int(at[1]) * 60 + int(at[2])
    return begin, end, warm


def night_plan(mine):
    begin, end, warm = first_night()
    mode = mine.get("night.mode", "times")
    if mode == "off":
        return None
    begin, end, warm = mine.get("night.from", begin), mine.get("night.to", end), mine.get("night.warmth", warm)
    if mode == "sun" and sun():
        end, begin = sun()
    return int(begin) % 1440, int(end) % 1440, int(warm)


def night():
    if not shutil.which("hyprsunset"):
        return
    for _ in range(20):                                     # only one can run
        if subprocess.run(["pkill", "-u", str(os.getuid()), "-x", "hyprsunset"]).returncode:
            break
        time.sleep(0.05)
    plan = night_plan(choices())
    steps = {0: None}
    if plan and plan[0] != plan[1]:
        begin, end, warm = plan
        fade = min(FADE, (end - begin) % 1440 // 2, (begin - end) % 1440 // 2)
        steps = {}
        for n in range(0, 11):
            part = n / 10
            heat = round(DAY + (warm - DAY) * part)
            steps[(begin - fade + round(fade * part)) % 1440] = heat if n else None     # fully warm at the start
            steps[(end + fade - round(fade * part)) % 1440] = heat if n else None       # and normal soon after the end
    text = "".join("profile {\n    time = %d:%02d\n    %s\n}\n" % (at // 60, at % 60, f"temperature = {heat}" if heat else "identity = true")
                   for at, heat in sorted(steps.items()))
    made = RUNTIME / "night-light/hypr/hyprsunset.conf"     # its --config doesn't work (0.4.0), so give it a folder
    made.parent.mkdir(parents=True, exist_ok=True)
    made.write_text(text)
    os.execvpe("hyprsunset", ["hyprsunset"], {**os.environ, "XDG_CONFIG_HOME": str(RUNTIME / "night-light")})


# ---- A new theme every day ----
def morning():
    mine = choices()
    if not mine.get("theme.daily"):
        return
    note = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state") / "dotfiles/theme-day"
    if read(note) == str(date.today()):
        return
    time.sleep(8)                                           # let the desktop appear first
    kind = mine.get("theme.kind") or ""
    done = subprocess.run([sys.executable, str(HOME / ".config/theme/theme.py"), "random"] + ([kind] if kind else []))
    if done.returncode == 0:
        note.parent.mkdir(parents=True, exist_ok=True)
        note.write_text(str(date.today()))


# ---- Facts for the app ----
def computer():
    maker, model = read("/sys/class/dmi/id/sys_vendor"), read("/sys/class/dmi/id/product_name")
    version = read("/sys/class/dmi/id/product_version")
    if maker.upper() == "LENOVO" and version:               # their "name" is a number
        model = version
    chip = re.search(r"model name\s*:\s*(.*)", read("/proc/cpuinfo"))
    chip = re.sub(r"\((R|TM|tm|r)\)|CPU|Processor|\d+-Core|\d+(st|nd|rd|th) Gen|@.*|with Radeon.*", "", chip[1]) if chip else ""
    memory = int(re.search(r"MemTotal:\s*(\d+)", read("/proc/meminfo") or "MemTotal: 0")[1]) / 1048576
    system = re.search(r'PRETTY_NAME="?([^"\n]*)', read("/etc/os-release"))
    graphics = []
    for line in says("lspci").splitlines():
        if re.search(r"VGA|3D controller|Display controller", line):
            name = line.split(": ", 1)[-1]
            inside = re.findall(r"\[([^\]]*)\]", name)
            brand = next((b for b in ("Intel", "NVIDIA", "AMD") if b.lower() in name.lower()), "")
            graphics.append((brand + " " + (inside[-1] if inside and inside[-1] not in ("AMD/ATI",) else re.sub(r"^.*Corporation\s*|\(rev.*", "", name))).strip())
    disks, seen = [], set()
    for line in read("/proc/mounts").splitlines():
        device, where = line.split()[:2]
        where = where.replace("\\040", " ")
        if not device.startswith("/dev/") or device in seen or where.startswith(("/boot", "/efi", "/snap", "/var/lib/docker")):
            continue
        seen.add(device)
        try:
            room = shutil.disk_usage(where)
        except OSError:
            continue
        if room.total > 2e9:
            disks.append({"name": {"/": "System", "/home": "Your files", "/usr": "Programs"}.get(where, os.path.basename(where) or where), "used": room.used, "free": room.free, "total": room.used + room.free})
    battery = None
    for b in sorted(glob.glob("/sys/class/power_supply/BAT*")):
        for kind in ("energy", "charge"):
            now, new = read(f"{b}/{kind}_full"), read(f"{b}/{kind}_full_design")
            if now and new and int(new):
                battery = {"health": min(100, round(100 * int(now) / int(new))), "cycles": int(read(b + "/cycle_count") or 0)}
                break
    hyprland = re.search(r"Hyprland (\S+)", says("hyprctl", "version"))
    return {"name": " ".join(f"{'' if model.lower().startswith(maker.lower()[:4]) else maker.title() if maker.isupper() and len(maker) > 3 else maker} {model}".split()) or os.uname().nodename,
            "chip": " ".join(chip.split()), "graphics": graphics, "memory": round(memory), "system": system[1] if system else "Linux",
            "kernel": os.uname().release.split("-")[0], "hyprland": hyprland[1] if hyprland else "", "disks": disks, "battery": battery,
            "since": time.time() - float(read("/proc/uptime", "0").split()[0]), "light": bool(glob.glob("/sys/class/backlight/*")),
            "touchpad": "touchpad" in says("hyprctl", "devices").lower()}


def keyboards():
    """Layouts and their variants: [{id: "us", name}, {id: "us:intl", name}]"""
    found, part, names = [], "", {}
    for line in read("/usr/share/X11/xkb/rules/evdev.lst").splitlines():
        if line.startswith("!"):
            part = line[1:].strip()
        elif part == "layout" and line.strip():
            code, name = line.split(None, 1)
            if code != "custom":
                names[code] = name
                found.append({"id": code, "name": name})
        elif part == "variant" and line.strip():
            code, rest = line.split(None, 1)
            layout, name = rest.split(":", 1)
            if layout.strip() in names:
                found.append({"id": f"{layout.strip()}:{code}", "name": name.strip()})
    return sorted(found, key=lambda k: k["name"].lower())


def cursors():
    found = {}
    for folder in (HOME / ".local/share/icons", HOME / ".icons", Path("/usr/share/icons")):
        for theme in sorted(folder.glob("*/cursors")):
            found.setdefault(theme.parent.name, True)
    return [name for name in found if name != "default"]


KINDS = {       # what counts as opening something in each app; the first is asked for the one in use
    "browser": ["x-scheme-handler/https", "x-scheme-handler/http", "text/html", "application/xhtml+xml"],
    "files": ["inode/directory"],
    "mail": ["x-scheme-handler/mailto"],
    "pictures": ["image/jpeg", "image/png", "image/webp", "image/gif", "image/bmp", "image/tiff", "image/avif", "image/heif", "image/svg+xml"],
    "films": ["video/mp4", "video/x-matroska", "video/webm", "video/quicktime", "video/x-msvideo", "video/mpeg"],
    "music": ["audio/mpeg", "audio/flac", "audio/ogg", "audio/x-wav", "audio/mp4", "audio/aac", "audio/x-opus+ogg"],
    "pdf": ["application/pdf"],
    "text": ["text/plain", "text/markdown", "application/json", "application/x-shellscript"],
}


def programs():
    found = {}
    folders = [os.environ.get("XDG_DATA_HOME") or str(HOME / ".local/share")] + (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")
    for folder in folders:
        for path in glob.glob(folder + "/applications/**/*.desktop", recursive=True):
            name = os.path.relpath(path, folder + "/applications").replace("/", "-")
            if name in found:
                continue
            entry = {}
            for line in read(path).splitlines():
                if line.startswith("[") and line != "[Desktop Entry]" and entry:
                    break
                key, _, value = line.partition("=")
                entry.setdefault(key.strip(), value.strip())
            found[name] = entry
    return {name: e for name, e in found.items() if e.get("Hidden") != "true" and e.get("Exec")}


def apps():
    every, result = programs(), {}
    def card(name):
        return {"id": name, "name": every[name].get("Name", name), "icon": every[name].get("Icon", "")}
    for kind, types in KINDS.items():
        fit = [n for n, e in every.items() if types[0] in e.get("MimeType", "").split(";")
               and (e.get("NoDisplay") != "true" or kind == "browser")]
        now = says("xdg-settings", "get", "default-web-browser") if kind == "browser" else says("xdg-mime", "query", "default", types[0])
        if now in every and now not in fit:
            fit.append(now)
        result[kind] = {"now": now, "all": sorted(map(card, fit), key=lambda a: a["name"].lower())}
    terminals = [n for n, e in every.items() if "TerminalEmulator" in e.get("Categories", "") and e.get("NoDisplay") != "true"]
    command = lambda n: re.sub(r"\s+%[a-zA-Z]|\s+--?$", "", every[n]["Exec"]).strip()
    wanted = choices().get("apps.terminal", "kitty")
    result["terminal"] = {"now": next((n for n in terminals if command(n).split()[0].split("/")[-1] == wanted.split()[0].split("/")[-1]), ""),
                          "all": sorted(({**card(n), "command": command(n)} for n in terminals), key=lambda a: a["name"].lower())}
    return result


def choose(kind, name):
    """helper.py choose pictures org.gnome.Loupe.desktop"""
    if kind == "browser":
        subprocess.run(["xdg-settings", "set", "default-web-browser", name], stderr=subprocess.DEVNULL)
    offered = programs().get(name, {}).get("MimeType", "").split(";")
    for one in KINDS[kind]:
        if one in offered or one == KINDS[kind][0]:
            subprocess.run(["xdg-mime", "default", name, one])


if __name__ == "__main__":
    what = sys.argv[1] if len(sys.argv) > 1 else ""
    if what in ("idle", "sleep", "night", "morning"):
        globals()[what]()
    elif what == "choose":
        choose(sys.argv[2], sys.argv[3])
    elif what == "sun":
        times, where = sun(), place()
        begin, end, warm = first_night()
        print(json.dumps({"rise": times and times[0], "set": times and times[1], "place": where and where[2], "from": begin, "to": end, "warmth": warm}))
    elif what in ("computer", "keyboards", "cursors", "apps"):
        print(json.dumps(globals()[what]()))
    else:
        print(__doc__.strip())
        sys.exit(2)
