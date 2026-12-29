#!/usr/bin/env python3
"""Counts the time in front of the screen, for the Screen time page in Settings.

  screentime.py run            the counter (screen-time.service runs this)
  screentime.py colour         gives the screen its colour back, should the counter ever stop halfway
  screentime.py ask '{...}'    what the page asks, for trying things out

Everything stays in ~/.local/state/screen-time, one small file per day, readable only by you:
when you started, when you stopped, and the name of the app. Window titles are never kept and nothing is sent anywhere.
"""
import json, math, os, re, selectors, shlex, signal, socket, struct, subprocess, sys, time
from datetime import date, datetime, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from helper import sun      # where the sun is, worked out from the time zone

HOME = Path.home()
STATE = Path(os.environ.get("SCREENTIME_DATA") or Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state") / "screen-time")
RUNTIME = Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp")
DOOR = Path(os.environ.get("SCREENTIME_DOOR") or RUNTIME / "screen-time.sock")
CHOICES = Path(os.environ.get("SCREENTIME_CHOICES") or HOME / ".config/hypr/settings.json")
MORNING = 4                 # a day starts at 4, so a late evening belongs to the day it started on
AWAY = int(os.environ.get("SCREENTIME_AWAY") or 180)      # seconds without touching anything
STEPS = 144                 # a day in pieces of ten minutes
KEEP = 400                  # days
FEW = 5                     # apps with a range of their own; the rest share one
SELF = "desktop-settings"

# ---- Names of websites. Only these are ever noted, never the rest of a title ----
BROWSERS = re.compile(r"vivaldi|firefox|librewolf|zen|chrom|brave|opera|edge|floorp|waterfox|epiphany|falkon|qutebrowser|helium|thorium", re.I)
SUFFIX = re.compile(r"\s+[-—–]\s+(Vivaldi|Mozilla Firefox|Firefox( Developer Edition| Nightly)?|LibreWolf|Zen( Browser)?|Google Chrome|Chrome|Chromium|Brave|Opera|Microsoft\W* Edge|Floorp|Waterfox|Falkon|qutebrowser|Helium|Thorium)\s*$")
PRIVATE = re.compile(r"private browsing|private window|incognito|inprivate|\(private\)", re.I)
SITES = {s.lower(): s for s in """YouTube|YouTube Music|YouTube Studio|WhatsApp|WhatsApp Web|Telegram|Telegram Web|Facebook|Messenger|Instagram|TikTok|Reddit|Twitch|Netflix|
Prime Video|Disney+|Spotify|SoundCloud|Discord|Slack|Gmail|Google Docs|Google Sheets|Google Slides|Google Drive|Google Calendar|Google Meet|Google Maps|Google Photos|
Google Search|Google Classroom|Google Translate|GitHub|GitLab|Stack Overflow|Wikipedia|LinkedIn|Pinterest|Medium|Quora|ChatGPT|Claude|Gemini|Perplexity|Notion|Figma|Canva|Trello|
Outlook|Proton Mail|Coursera|Udemy|Duolingo|Khan Academy|Amazon|eBay|AliExpress|IMDb|Crunchyroll|Letterboxd|Hacker News|DuckDuckGo|Chess.com|lichess.org|Zoom|Jira|Bluesky|Mastodon""".replace("\n", "").split("|")}
SITES |= {"x": "X", "youtube.com": "YouTube", "google suche": "Google Search", "wikipedia, the free encyclopedia": "Wikipedia", "telegram web": "Telegram",
          "whatsapp web": "WhatsApp", "whatsapp business": "WhatsApp", "messenger | facebook": "Messenger", "microsoft teams": "Teams", "amazon.com": "Amazon", "imdb.com": "IMDb"}


def site(app, title):
    """The website a browser shows, if it is a well known one: "Some song - YouTube - Vivaldi" is YouTube."""
    if not title or not BROWSERS.search(app) or PRIVATE.search(title):
        return None
    title = SUFFIX.sub("", title).strip()
    title = re.sub(r"^[\(\[]\d+\+?[\)\]]\s*", "", title)                # "(3) " new messages
    if title.lower() in SITES:
        return SITES[title.lower()]
    if re.search(r"Instagram photos and videos|on Instagram:", title):
        return "Instagram"
    if re.search(r"(?:^|\s):?\s*r/\w+$", title):
        return "Reddit"
    if re.match(r"GitHub - |.*· GitHub$|.*· [\w.-]+/[\w.-]+$|[\w-]+/[\w.-]+: .+", title):
        return "GitHub"
    last = re.split(r"\s+[-—–|·•/:]\s+|\s*\|\s*", title)[-1].strip().lower()
    return SITES.get(last)


# ---- Days ----
def begins(day):
    return datetime(day.year, day.month, day.day, MORNING).timestamp()


def day_of(when):
    return (datetime.fromtimestamp(when) - timedelta(hours=MORNING)).date()


def choices():
    try:
        text = CHOICES.read_text()
    except OSError:
        return {}
    try:
        return json.loads(text) or {}
    except ValueError:                                                      # a slip in the file: take the lines that are fine
        found = {}
        for line in text.splitlines():
            part = re.match(r'\s*("(?:[^"\\]|\\.)*")\s*:\s*(.+?),?\s*$', line)
            try:
                found[json.loads(part[1])] = json.loads(part[2])
            except (TypeError, ValueError):
                pass
        return found


class Book:
    """What was used when. One file a day with lines of: from, to, app."""

    def __init__(self):
        STATE.mkdir(parents=True, exist_ok=True)
        os.chmod(STATE, 0o700)
        self.sums, self.open_day, self.rows = None, None, []

    def file(self, day):
        return STATE / f"{day}.tsv"

    def read(self, day):
        rows = []
        try:
            for line in self.file(day).read_text().splitlines():
                part = line.split("\t")
                try:
                    begin, end = int(part[0]), int(part[1])
                    if end > begin and part[2]:
                        rows.append([begin, end, part[2]])
                except (ValueError, IndexError):
                    pass                                                    # a line cut off by a power cut
        except (OSError, UnicodeDecodeError):
            pass
        rows.sort()
        joined = []
        for row in rows:                                                    # the same app, straight on
            if joined and row[0] < joined[-1][1]:
                row[0] = joined[-1][1]
                if row[1] <= row[0]:
                    continue
            if joined and joined[-1][2] == row[2] and row[0] - joined[-1][1] <= 2:
                joined[-1][1] = row[1]
            else:
                joined.append(row)
        return joined

    def today(self, day):
        if self.open_day != day:
            self.open_day, self.rows = day, self.read(day)
        return self.rows

    def add(self, begin, end, app):
        """Notes a piece of time; over the edge of a day it becomes two."""
        begin, end = int(begin), int(end)
        rows = self.today(day_of(begin))
        if rows:                                                            # the clock was set back: nothing counts twice
            begin = max(begin, rows[-1][1])
        while end > begin:
            day = day_of(begin)
            edge = min(end, int(begins(day + timedelta(days=1))))
            rows = self.today(day)
            if rows and rows[-1][2] == app and 0 <= begin - rows[-1][1] <= 2:
                rows[-1][1] = edge
            else:
                rows.append([begin, edge, app])
            new = not self.file(day).exists()
            with open(self.file(day), "a", opener=lambda p, f: os.open(p, f, 0o600)) as out:
                out.write(f"{begin}\t{edge}\t{app}\n")
            if new:
                self.sums = None                                            # a new day: count the one before
                self.tidy(day)
            begin = edge

    def tidy(self, today):
        for path in STATE.glob("*.tsv"):
            try:
                if (today - date.fromisoformat(path.stem)).days > KEEP:
                    path.unlink()
            except (ValueError, OSError):
                pass

    def write(self, day, rows):
        if rows:
            part = self.file(day).with_suffix(".part")
            with open(part, "w", opener=lambda p, f: os.open(p, f, 0o600)) as out:
                out.writelines(f"{b}\t{e}\t{a}\n" for b, e, a in rows)
            part.replace(self.file(day))
        else:
            self.file(day).unlink(missing_ok=True)
        self.sums = self.open_day = None

    def past(self, today):
        """Every day before today: {"2026-12-27": {"apps": {app: seconds}, "steps": [...]}}; added up once and kept."""
        if self.sums is not None:
            return self.sums
        kept = STATE / "days.json"
        try:
            old = json.loads(kept.read_text())
        except (OSError, ValueError):
            old = {}
        found, changed = {}, False
        for path in STATE.glob("*.tsv"):
            try:
                day = date.fromisoformat(path.stem)
                size = path.stat().st_size
            except (ValueError, OSError):
                continue
            if day >= today:
                continue
            entry = old.get(path.stem)
            if not isinstance(entry, dict) or entry.get("size") != size or "steps" not in entry:
                rows, apps = self.read(day), {}
                for begin, end, app in rows:
                    apps[app] = apps.get(app, 0) + end - begin
                entry = {"size": size, "apps": apps, "steps": steps(rows, day), "last": rows[-1][1] if rows else 0}
                changed = True
            found[path.stem] = entry
        if changed or set(old) != set(found):
            part = kept.with_suffix(".part")
            with open(part, "w", opener=lambda p, f: os.open(p, f, 0o600)) as out:
                json.dump(found, out, separators=(",", ":"))
            part.replace(kept)
        self.sums = found
        return found


def steps(rows, day, only=None):
    """Seconds in each ten minutes of the day."""
    zero, size = begins(day), 600
    found = [0] * STEPS
    for begin, end, app in rows:
        if only is not None and app not in only:
            continue
        at = begin
        while at < end:
            n = int((at - zero) // size)
            edge = min(end, zero + (n + 1) * size)
            if 0 <= n < STEPS:
                found[n] += round(edge - at)
            at = edge
    return found


# ---- Hyprland ----
def hypr_folder():
    return RUNTIME / "hypr" / os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")


def hypr(command):
    try:
        with socket.socket(socket.AF_UNIX) as s:
            s.settimeout(1.5)
            s.connect(str(hypr_folder() / ".socket.sock"))
            s.sendall(command.encode())
            data = b""
            while piece := s.recv(65536):
                data += piece
        return data.decode(errors="replace")
    except OSError:
        return ""


def hypr_json(what):
    try:
        found = json.loads(hypr("j/" + what))
        return found if isinstance(found, dict) else {}
    except ValueError:
        return {}


SHADE = """#version 300 es
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
layout(location = 0) out vec4 fragColor;
void main() {
    vec4 c = texture(tex, v_texcoord);
    float grey = dot(c.rgb, vec3(0.2126, 0.7152, 0.0722));
    fragColor = vec4(mix(c.rgb, vec3(grey), %.3f), c.a);
}
"""


class Colour:
    """Takes the colour out of the screen, a little at a time."""
    LEVELS = 40

    def __init__(self):
        self.now = self.goal = 0.0
        self.speed = 1.0                                                    # per second
        self.shown, self.at = 0, time.monotonic()
        self.folder = RUNTIME / "screen-time"
        found = hypr_json("getoption decoration:screen_shader").get("str", "")
        self.own = "" if found in ("", "[[EMPTY]]") or str(self.folder) in found else found      # somebody's own shader comes back afterwards
        if str(self.folder) in found:                                       # left behind by a counter that was stopped halfway
            self.show(0)

    def aim(self, goal, seconds):
        self.step()
        self.goal, self.speed = goal, 1 / max(0.05, seconds)

    def step(self):
        """Moves on; returns how long until the next step, or None when there."""
        now = time.monotonic()
        way = (now - self.at) * self.speed
        self.at = now
        self.now = min(self.goal, self.now + way) if self.goal > self.now else max(self.goal, self.now - way)
        level = round(self.now * self.LEVELS)
        if level != self.shown:
            self.show(level)
        if abs(self.now - self.goal) < 1e-4:
            return None
        return max(0.04, 1 / self.LEVELS / self.speed)

    def show(self, level):
        path = self.own
        if level:
            self.folder.mkdir(mode=0o700, exist_ok=True)
            file = self.folder / f"grey-{level}.frag"
            if not file.exists():
                file.write_text(SHADE % (level / self.LEVELS))
            path = str(file)
        hypr("/eval hl.config({ decoration = { screen_shader = " + json.dumps(path) + " } })")
        self.shown = level

    def again(self):                                                        # Hyprland read its files again and forgot ours
        if self.shown:
            self.show(self.shown)


# ---- Is anybody there? Asked straight from the compositor, a few bytes at a time ----
class Presence:
    def __init__(self):
        name = os.environ.get("WAYLAND_DISPLAY") or "wayland-0"
        self.s = socket.socket(socket.AF_UNIX)
        self.s.connect(name if name.startswith("/") else str(RUNTIME / name))
        self.data, self.seat, self.idle = b"", None, None
        self.send(1, 1, struct.pack("=I", 2))                               # what is there?
        self.send(1, 0, struct.pack("=I", 3))                               # and say when that is all
        self.s.settimeout(5)
        done = False
        while not done:
            for thing, what, body in self.events(self.s.recv(65536)):
                if thing == 2 and what == 0:
                    number, size = struct.unpack_from("=II", body)
                    kind = body[8:8 + size - 1].decode()
                    version = struct.unpack_from("=I", body, len(body) - 4)[0]
                    if kind == "wl_seat" and self.seat is None:
                        self.seat = number
                    elif kind == "ext_idle_notifier_v1":
                        self.idle = (number, version)
                elif thing == 3:
                    done = True
        if self.seat is None or self.idle is None:
            raise OSError("the compositor can't tell when nobody is there")
        self.bind(self.seat, b"wl_seat", 1, 4)
        self.bind(self.idle[0], b"ext_idle_notifier_v1", min(2, self.idle[1]), 5)
        # Version 2 can ask about your hands alone; whether a film is playing is looked at separately
        self.send(5, 2 if self.idle[1] >= 2 else 1, struct.pack("=III", 6, AWAY * 1000, 4))
        self.s.setblocking(False)

    def send(self, thing, what, body=b""):
        self.s.sendall(struct.pack("=IHH", thing, what, len(body) + 8) + body)

    def bind(self, number, kind, version, new):
        text = kind + b"\0"
        self.send(2, 0, struct.pack("=II", number, len(text)) + text + b"\0" * (-len(text) % 4) + struct.pack("=II", version, new))

    def events(self, more):
        if not more:
            raise OSError("the compositor is gone")
        self.data += more
        while len(self.data) >= 8:
            thing, what, size = struct.unpack_from("=IHH", self.data)
            if len(self.data) < size:
                break
            body, self.data = self.data[8:size], self.data[size:]
            if thing == 1 and what == 0:
                raise OSError("the compositor said no: " + repr(body[12:]))
            yield thing, what, body

    def news(self):
        """True: left. False: back again."""
        try:
            more = self.s.recv(65536)
        except BlockingIOError:
            return
        for thing, what, _ in self.events(more):
            if thing == 6:
                yield what == 0


# ---- The counter ----
class Counter:
    def __init__(self):
        self.book = Book()
        self.mine, self.seen = {}, None
        self.look_at_choices()
        self.idle = self.playing = self.locked = self.filming = False
        self.window = ("", "", False)                                       # class, title, full screen
        self.app = None                                                     # what counts now, and since when
        self.since = self.alive = time.time()
        self.slept = self.sleeping()
        self.rested = time.time()                                           # the last time you looked away
        self.notes = RUNTIME / "screen-time" / "today.json"
        self.stay, self.more, self.told = None, {}, {}
        self.remember()
        self.colour = Colour()

    # A session, and minutes given on top, outlive a restart of the counter
    def remember(self):
        try:
            kept = json.loads(self.notes.read_text())
        except (OSError, ValueError):
            return
        if kept.get("day") == str(day_of(time.time())):
            self.more, self.told = kept.get("more", {}), kept.get("told", {})
        if kept.get("stay") and kept["stay"].get("to", 0) > time.time():
            self.stay = kept["stay"]

    def note(self):
        self.notes.parent.mkdir(mode=0o700, exist_ok=True)
        self.notes.write_text(json.dumps({"day": str(day_of(time.time())), "more": self.more, "told": self.told, "stay": self.stay}))

    def look_at_choices(self):
        try:
            stamp = CHOICES.stat().st_mtime_ns
        except OSError:
            stamp = 0
        if stamp != self.seen:
            self.seen, self.mine = stamp, choices()
            return True
        return False

    def sleeping(self):
        return time.clock_gettime(time.CLOCK_BOOTTIME) - time.clock_gettime(time.CLOCK_MONOTONIC)

    def skipped(self, app):
        return self.mine.get("skip " + app) is True

    def look(self):
        """The window you use now."""
        w = hypr_json("activewindow")
        self.window = (w.get("class") or w.get("initialClass") or "", w.get("title") or "", bool(w.get("fullscreen")))
        return bool(w.get("inhibitingIdle"))

    def name(self):
        """What counts now: an app, "site:YouTube", "desktop", or None when nothing does."""
        if self.mine.get("time.on") is False or self.locked or (self.idle and not self.playing):
            return None
        app, title, _ = self.window
        if not app:
            return "desktop"
        app = re.sub(r"[\t\n\r]", " ", app)
        if self.mine.get("time.sites") is not False:
            found = site(app, title)
            if found:
                return "site:" + found
        return app

    def turn(self, when=None):
        """Something changed: close the piece that was running, and start the next."""
        now = time.time()
        when = min(when or now, now)
        name = self.name()
        if name == self.app:
            return
        # Hopping over a window for a moment isn't using it
        if self.app is not None and when > self.since:
            if name is not None and when - self.since < 2 and self.app != name:
                self.app = name                                             # the moment goes to the next one
                return
            self.keep(when)
        self.app, self.since = name, when

    def keep(self, until):
        if self.app is not None and until - self.since >= 1:
            if not self.skipped(self.app):
                self.book.add(self.since, until, self.app)
            self.since = int(until)

    def tick(self):
        """Every half minute at most: was the computer asleep? Is it locked? Is a film still playing?"""
        now, slept = time.time(), self.sleeping()
        if slept - self.slept > 2 or now < self.alive - 5 or now - self.alive > 600:        # slept, or somebody set the clock
            if self.app is not None and self.alive > self.since:
                self.keep(self.alive)
            self.app, self.since, self.rested = None, now, now
        self.slept, self.alive = slept, now
        self.look_at_choices()
        locked = bool(hypr_json("locked").get("locked"))
        if locked != self.locked:
            self.locked = locked
            if not locked:
                self.rested = now
        if self.idle:
            playing = self.look() or self.window[2]
            if self.playing and not playing:
                self.rested = now
            self.playing = playing
        self.turn()
        if self.app is not None and now - self.since > 300:                 # a power cut costs five minutes at most
            self.keep(now)

    def hands(self, gone):
        now = time.time()
        if gone:
            playing = self.look() or self.window[2]
            self.idle, self.playing = True, playing
            self.turn(None if playing else max(self.since, now - AWAY))
        else:
            if not self.playing:
                self.rested = now
            self.idle = self.playing = False
            self.look()
            self.tick()

    def event(self, line):
        what, _, rest = line.partition(">>")
        if what == "activewindow":
            app, _, title = rest.partition(",")
            self.window = (app, title, self.window[2])
            if self.locked:
                return self.tick()                                          # just unlocked
            self.look()                                                     # titles with commas, and whether it fills the screen
        elif what == "windowtitlev2" or what == "fullscreen":
            if what == "windowtitlev2" and not BROWSERS.search(self.window[0]):
                return
            self.look()
        elif what == "configreloaded":
            self.colour.again()
            return
        elif what == "screencast":
            self.filming = rest.startswith("1")
            return
        else:
            return
        self.turn()

    # ---- Limits, staying with one thing, resting your eyes ----
    def rows(self, day):
        rows = [r for r in self.book.today(day)] if day == day_of(time.time()) else self.book.read(day)
        now = time.time()
        if self.app is not None and now - self.since >= 1 and day_of(now) == day and not self.skipped(self.app):
            begin = max(int(self.since), int(begins(day)), rows[-1][1] if rows else 0)
            if now <= begin:
                pass
            elif rows and rows[-1][2] == self.app and begin - rows[-1][1] <= 2:
                rows = rows[:-1] + [[rows[-1][0], int(now), self.app]]
            else:
                rows = rows + [[begin, int(now), self.app]]
        return [r for r in rows if not self.skipped(r[2])]

    def limit(self, app):
        """Seconds for today, or None."""
        minutes = self.mine.get("limit " + app)
        if not isinstance(minutes, (int, float)) or isinstance(minutes, bool) or minutes <= 0:
            return None
        return minutes * 60 + self.more.get(app, 0)

    def used(self, app):
        return sum(e - b for b, e, a in self.rows(day_of(time.time())) if a == app)

    def care(self):
        """How much colour the screen should have now. Returns the seconds until something changes."""
        now, app = time.time(), self.app
        if self.stay and now >= self.stay["to"]:
            done, self.stay = self.stay, None
            self.note()
            self.tell("You stayed with it", f"{spoken(done['to'] - done['from'])} with {done['name']}.", "stay")
        goal, seconds, wait = 0.0, 0.5, 30.0
        if app is None or app in (SELF, "desktop"):
            pass
        elif self.stay and app != self.stay["app"]:
            goal, seconds = 1.0, 15.0                                       # a quick look something up costs little
        else:
            limit = self.limit(app)
            if limit is not None:
                left = limit - self.used(app)
                if left <= 0:
                    goal, seconds = 1.0, 4.0
                    if not self.told.get(app):
                        self.told[app] = True
                        self.note()
                        self.tell(f"That was {label(app)} for today", "The colour is gone, the app still works.", "limit", app)
                elif left < 300:                                            # the last five minutes: a slow sunset
                    goal, seconds = 0.8 * (1 - left / 300), 3.0
                    wait = 5.0
                else:
                    wait = min(wait, left - 300 + 0.5)
        if goal != self.colour.goal:
            self.colour.aim(goal, seconds)
        # Eyes
        every = self.mine.get("time.eyes")
        if isinstance(every, (int, float)) and not isinstance(every, bool) and every > 0:
            if app is None:
                self.rested = now
            elif now - self.rested >= every * 60:
                if not (self.window[2] or self.playing or self.filming):    # never in a film, a game or a shared screen
                    self.rested = now
                    self.start("rest.qml")
            else:
                wait = min(wait, every * 60 - (now - self.rested) + 0.2)
        if self.stay:
            wait = min(wait, max(0.2, self.stay["to"] - now))
        moving = self.colour.step()
        return wait if moving is None else min(wait, moving)

    def start(self, page):
        file = Path(__file__).resolve().parent / "time" / page
        launch(["qs", "-n", "-p", str(file)])

    def tell(self, title, text, kind, app=""):
        launch([sys.executable, str(Path(__file__).resolve()), "tell", title, text, kind, app])

    # ---- What the page asks ----
    def answer(self, ask):
        what = ask.get("do")
        now = time.time()
        today = day_of(now)
        if what in ("day", "week", "days"):
            self.look_at_choices()
        if what == "day":
            return self.day(date.fromisoformat(ask["day"]) if ask.get("day") else today, today)
        if what == "week":
            return self.week(date.fromisoformat(ask["day"]) if ask.get("day") else today, today)
        if what == "days":
            found = {d: sum(s for a, s in e["apps"].items() if not self.skipped(a)) for d, e in self.book.past(today).items()}
            found[str(today)] = sum(e - b for b, e, _ in self.rows(today))
            return {"days": found, "today": str(today), "skipped": [k[5:] for k, v in self.mine.items() if k.startswith("skip ") and v is True]}
        if what == "stay":
            minutes = max(1, min(600, float(ask["minutes"])))
            self.stay = {"app": str(ask["app"]), "name": label(str(ask["app"])) if not ask.get("name") else str(ask["name"])[:60], "from": now, "to": now + minutes * 60}
            self.note()
        elif what == "leave":
            self.stay = None
            self.note()
        elif what == "more":
            app = str(ask["app"])
            self.more[app] = max(self.more.get(app, 0), self.used(app) - (self.limit(app) or 0) + self.more.get(app, 0), 0) + 60 * float(ask.get("minutes", 15))
            self.told.pop(app, None)
            self.note()
        elif what == "forget":
            self.forget(ask.get("since"), now, today)
        elif what == "go":
            return {"ok": self.go(str(ask["app"]))}
        elif what == "rest":
            self.start("rest.qml")
        else:
            return {"error": "?"}
        self.look_at_choices()
        return {"ok": True, "stay": self.stay}

    def forget(self, since, now, today):
        self.app, self.since = None, now
        if since == "all":
            for path in list(STATE.glob("*.tsv")) + [STATE / "days.json"]:
                path.unlink(missing_ok=True)
            self.book = Book()
        else:
            edge = begins(today) if since == "today" else now - 3600
            for day in {today, day_of(edge)}:
                self.book.write(day, [[b, min(e, int(edge)), a] for b, e, a in self.book.read(day) if b < edge])
        self.app = self.name()

    def go(self, app):
        """Brings its window forward: the one used last."""
        try:
            windows = json.loads(hypr("j/clients"))
        except ValueError:
            return False
        fits = [w for w in windows if (("site:" + (site(w["class"], w["title"]) or "")) if app.startswith("site:") else w["class"]) == app]
        if not fits:
            return False
        address = min(fits, key=lambda w: w["focusHistoryID"])["address"]
        hypr(f'/dispatch hl.dsp.focus({{ window = "address:{address}" }})')
        return True

    def order(self, today):
        """The apps with a range of their own, always in the same place: the most used of the last two weeks first."""
        sums = {}
        for name, entry in self.book.past(today).items():
            if (today - date.fromisoformat(name)).days <= 14:
                for app, s in entry["apps"].items():
                    if not self.skipped(app):
                        sums[app] = sums.get(app, 0) + s
        for begin, end, app in self.rows(today):
            sums[app] = sums.get(app, 0) + end - begin
        return sorted(sums, key=lambda a: (-sums[a], a))

    def day(self, day, today):
        now, rows = time.time(), self.rows(day)
        zero = begins(day)
        past = self.book.past(today)
        apps, pieces, best, stretch = self.look_at(rows)
        order = [a for a in self.order(today) if a in apps]
        rest = sorted((a for a in apps if a not in order), key=lambda a: -apps[a]["time"])
        order += rest
        own = order[:FEW] if len(order) > FEW + 1 else order[:FEW + 1]
        for n, app in enumerate(order):
            apps[app]["range"] = n if app in own else FEW
            limit = self.limit(app)
            if limit is not None:
                apps[app]["limit"] = limit
        ranges = [steps(rows, day, {a}) for a in own]
        if len(own) < len(order):
            ranges.append(steps(rows, day, set(order) - set(own)))
        # How the day usually goes
        usual, before = None, []
        for name, entry in past.items():
            d = date.fromisoformat(name)
            total = sum(s for a, s in entry["apps"].items() if not self.skipped(a))
            if d < day and (day - d).days <= 35 and total > 600:
                before.append((d, total, entry["steps"]))
        same = [b for b in before if b[0].weekday() == day.weekday()]
        close = [b for b in before if (day - b[0]).days <= 14]
        pick, kind = (same, "weekday") if len(same) >= 3 else (close, "day") if len(close) >= 3 else ([], "")
        if pick:
            line = [round(sum(b[2][n] for b in pick) / len(pick)) for n in range(STEPS)]
            part = (now - zero) / 600 if day == today else STEPS
            usual = {"kind": kind, "days": len(pick), "total": round(sum(b[1] for b in pick) / len(pick)), "steps": line,
                     "by": round(sum(line[n] * max(0, min(1, part - n)) for n in range(STEPS)))}
        # The last two weeks of each app
        ago = [past.get(str(day - timedelta(days=n)), {}).get("apps", {}) for n in range(13, 0, -1)]
        for a in apps.values():
            a["recent"] = [round(d.get(a["app"], 0)) for d in ago] + [a["time"]]
        # The night before this day
        night, eve = None, past.get(str(day - timedelta(days=1)))
        if eve and eve.get("last") and rows and 3 * 3600 < rows[0][0] - eve["last"] < 20 * 3600:
            night = {"from": eve["last"], "to": rows[0][0]}
        return {"day": str(day), "today": str(today), "now": now, "zero": zero, "on": self.mine.get("time.on") is not False,
                "total": sum(e - b for b, e, _ in rows), "apps": sorted(apps.values(), key=lambda a: (-a["time"], a["app"])),
                "own": own, "order": self.order(today)[:FEW], "ranges": ranges, "pieces": [p[:3] for p in pieces if p[1] - p[0] >= 45],
                "longest": best and best[:3], "stretch": stretch, "switches": max(0, len(rows) - 1), "usual": usual, "night": night,
                "sun": sun(day), "stay": self.stay, "current": self.app, "history": len(past), "more": self.more,
                "colour": round(self.colour.goal, 3)}

    @staticmethod
    def look_at(rows):
        """Each app, the pieces with one thing, the longest of those, and the longest time without a rest."""
        apps = {}
        for begin, end, app in rows:
            a = apps.setdefault(app, {"app": app, "time": 0, "times": 0, "longest": 0})
            a["time"] += end - begin
            a["times"] += 1
        # Long pieces with one thing: a look elsewhere of less than a minute doesn't end them
        pieces = []
        for begin, end, app in rows:
            for p in reversed(pieces[-4:]):
                if p[2] == app and begin - p[1] < 60:
                    p[1] = end
                    p[3] += end - begin
                    break
            else:
                pieces.append([begin, end, app, end - begin])
        for begin, end, app, real in pieces:
            apps[app]["longest"] = max(apps[app]["longest"], end - begin)
        best = max(pieces, key=lambda p: p[1] - p[0], default=None)
        # Without a rest: away for three minutes is one
        stretches = []
        for begin, end, _ in rows:
            if stretches and begin - stretches[-1][1] < 180:
                stretches[-1][1] = end
            else:
                stretches.append([begin, end])
        stretch = max(stretches, key=lambda s: s[1] - s[0], default=None)
        return apps, pieces, best, stretch

    @staticmethod
    def share(rows):
        apps = {}
        for begin, end, app in rows:
            apps[app] = apps.get(app, 0) + end - begin
        return apps

    def week(self, day, today):
        first = day - timedelta(days=6)
        past, days = self.book.past(today), []
        apps, longest, stretch, night = {}, None, None, None
        for n in range(7):
            d = first + timedelta(days=n)
            entry = past.get(str(d))
            if d == today:
                rows = self.rows(d)
                days.append({"day": str(d), "total": sum(e - b for b, e, _ in rows), "apps": self.share(rows)})
            elif entry:
                days.append({"day": str(d), "total": sum(s for a, s in entry["apps"].items() if not self.skipped(a)),
                             "apps": {a: round(s) for a, s in entry["apps"].items() if not self.skipped(a)}})
            else:
                days.append({"day": str(d), "total": 0, "apps": {}})
            rows = self.rows(d)
            if not rows:
                continue
            found, _, best, awake = self.look_at(rows)
            for app, one in found.items():
                a = apps.setdefault(app, {"app": app, "time": 0, "times": 0, "longest": 0})
                a["time"] += one["time"]
                a["times"] += one["times"]
                a["longest"] = max(a["longest"], one["longest"])
            if not longest or best[1] - best[0] > longest[1] - longest[0]:
                longest = [*best[:3], str(d)]
            if not stretch or awake[1] - awake[0] > stretch[1] - stretch[0]:
                stretch = [*awake, str(d)]
            eve = past.get(str(d - timedelta(days=1)))
            if eve and eve.get("last") and 3 * 3600 < rows[0][0] - eve["last"] < 20 * 3600:
                if not night or rows[0][0] - eve["last"] > night["to"] - night["from"]:
                    night = {"from": eve["last"], "to": rows[0][0], "day": str(d)}
        ago = [past.get(str(day - timedelta(days=n)), {}).get("apps", {}) for n in range(13, 0, -1)]
        for a in apps.values():
            a["recent"] = [round(d.get(a["app"], 0)) for d in ago] + [round(days[-1]["apps"].get(a["app"], 0))]
        return {"apps": sorted(apps.values(), key=lambda a: (-a["time"], a["app"])), "longest": longest, "stretch": stretch, "night": night, "week": days, "today": str(today), "order": self.order(today)[:FEW]}


def label(app):
    if app.startswith("site:"):
        return app[5:]
    return {"desktop": "the desktop", SELF: "Settings"}.get(app) or re.sub(r"[-_]?(stable|bin)$", "", app.split(".")[-1]).replace("-", " ").capitalize()


def spoken(seconds):
    minutes = round(seconds / 60)
    return f"{minutes} min" if minutes < 60 else f"{minutes // 60} h" + (f" {minutes % 60} min" if minutes % 60 else "")


def launch(command):
    """Hyprland starts it, so it has nothing to do with the counter."""
    line = re.sub(r"[\x00-\x1f\x7f]", " ", shlex.join(["env", "QS_DISABLE_CRASH_HANDLER=1", *command]))
    hypr("/eval hl.exec_cmd(" + json.dumps(line, ensure_ascii=False) + ")")


def tell(title, text, kind, app=""):
    """A message; a click opens the page, and after a limit there is a button for more time."""
    more = ["-A", "more=15 more minutes"] if kind == "limit" else []
    picked = subprocess.run(["notify-send", "-a", "Screen time", "-i", "preferences-desktop-screensaver", "-A", "default=Open", *more,
                             "-h", "string:x-canonical-private-synchronous:screen-time-" + kind, title, text], capture_output=True, text=True).stdout.strip()
    if picked == "more":
        ask(json.dumps({"do": "more", "app": app, "minutes": 15}))
    elif picked == "default":
        launch([str(Path(__file__).resolve().parent / "toggle.sh"), "time"])


def ask(text):
    with socket.socket(socket.AF_UNIX) as s:
        s.connect(str(DOOR))
        s.sendall(text.encode() + b"\n")
        return s.makefile().readline().strip()


def run():
    os.umask(0o077)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    presence = Presence()
    news = socket.socket(socket.AF_UNIX)
    news.connect(str(hypr_folder() / ".socket2.sock"))
    news.setblocking(False)
    DOOR.unlink(missing_ok=True)
    door = socket.socket(socket.AF_UNIX)
    door.bind(str(DOOR))
    door.listen(8)
    door.setblocking(False)
    look = selectors.DefaultSelector()
    look.register(presence.s, selectors.EVENT_READ, "presence")
    look.register(news, selectors.EVENT_READ, "news")
    look.register(door, selectors.EVENT_READ, "door")
    counter, heard, guests = Counter(), b"", {}
    counter.look()
    counter.tick()
    checked = time.monotonic()
    try:
        while True:
            wait = counter.care()
            if counter.app is None and not counter.stay and counter.colour.now == counter.colour.goal:
                wait = 30
            for key, _ in look.select(min(30, wait)):
                if key.data == "presence":
                    for gone in presence.news():
                        counter.hands(gone)
                elif key.data == "news":
                    more = news.recv(65536)
                    if not more:
                        return
                    *lines, heard = (heard + more).split(b"\n")
                    for line in lines:
                        counter.event(line.decode(errors="replace"))
                elif key.data == "door":
                    guest, _ = door.accept()
                    guest.settimeout(2)
                    guests[guest] = b""
                    look.register(guest, selectors.EVENT_READ, "guest")
                else:
                    guest = key.fileobj
                    try:
                        more = guest.recv(65536)
                        guests[guest] += more
                        *lines, guests[guest] = guests[guest].split(b"\n")
                        for line in lines:
                            try:
                                found = counter.answer(json.loads(line))
                            except (ValueError, KeyError, TypeError, AttributeError) as e:
                                found = {"error": str(e)}
                            guest.sendall(json.dumps(found, separators=(",", ":")).encode() + b"\n")
                    except OSError:
                        more = b""
                    if not more:
                        look.unregister(guest)
                        del guests[guest]
                        guest.close()
            if time.monotonic() - checked >= 30 or counter.sleeping() - counter.slept > 2:
                checked = time.monotonic()
                counter.tick()
    finally:
        if counter.app is not None:
            counter.keep(time.time())
        if counter.colour.shown:
            counter.colour.show(0)
        DOOR.unlink(missing_ok=True)


if __name__ == "__main__":
    what = sys.argv[1] if len(sys.argv) > 1 else ""
    if what == "run":
        try:
            run()
        except (OSError, KeyboardInterrupt) as e:
            print(e or "stopped", file=sys.stderr)
            sys.exit(1 if hypr_folder().exists() else 0)
    elif what == "colour":
        if str(RUNTIME / "screen-time") in hypr("j/getoption decoration:screen_shader"):
            hypr('/eval hl.config({ decoration = { screen_shader = "" } })')
    elif what == "ask":
        print(ask(sys.argv[2]))
    elif what == "tell":
        tell(*sys.argv[2:6])
    else:
        print(__doc__.strip())
        sys.exit(2)
