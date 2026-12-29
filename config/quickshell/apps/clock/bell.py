#!/usr/bin/env python3
"""Alarms and calendar reminders. The computer does the waiting (one systemd timer), nothing runs in between.
bell.py plan   writes the next times down      bell.py ring   what is due now      bell.py snooze MINUTES NAME"""
import datetime as dt, fcntl, json, math, os, random, struct, subprocess, sys, time, wave
from pathlib import Path
home = Path.home()
store = Path(os.environ.get("XDG_DATA_HOME") or home / ".local/share") / "desktop-apps"
extra = home / ".config/systemd/user/desktop-bell.timer.d"
state = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp")) / "desktop-bell.json"
def read(p, other):
    try: return json.loads(p.read_text()) or other
    except (OSError, ValueError): return other
def user(*a): return subprocess.run(["systemctl", "--user", "-q", *a], stderr=subprocess.DEVNULL).returncode == 0

def times(now, days=8):
    """Everything that will ring in the next days: (moment, kind, what)"""
    out = []
    today = now.replace(hour=0, minute=0, second=0, microsecond=0)
    for a in read(store / "alarms.json", {}).get("list", []):
        if not a.get("on"): continue
        h, m = divmod(int(a["at"]), 60)
        if a.get("days"):
            for d in range(days):
                t = today + dt.timedelta(days=d)
                if (t.weekday() + 1) % 7 in a["days"]: out.append((t.replace(hour=h, minute=m), "alarm", a))
        elif a.get("once"): out.append((dt.datetime.fromtimestamp(a["once"] / 1000).replace(second=0, microsecond=0), "alarm", a))
    for e in read(store / "calendar.json", {}).get("events", []):
        if e.get("start") is None or (e.get("early") or 0) < 0: continue             # a whole day needs no bell
        try: first = dt.datetime.fromisoformat(e["day"])
        except (KeyError, ValueError): continue
        for d in range(days):
            t = today + dt.timedelta(days=d); n = (t - first).days
            if n < 0 or str(t.date()) in (e.get("not") or []): continue
            again = e.get("again")
            if n == 0 or again == "day" or again == "week" and n % 7 == 0 or again == "month" and t.day == first.day or again == "year" and (t.month, t.day) == (first.month, first.day):
                at = t + dt.timedelta(minutes=e["start"]); out.append((at - dt.timedelta(minutes=e.get("early", 10)), "event", {**e, "when": at.strftime("%H:%M")}))
    for s in read(state, {}).get("snoozed", []): out.append((dt.datetime.fromtimestamp(s["at"]).replace(second=0, microsecond=0), "alarm", s))
    return out

def plan():
    # One at a time: after many quick changes the last one counts
    with open(state.with_suffix(".lock"), "w") as lock: fcntl.flock(lock, fcntl.LOCK_EX); write()

def write():
    now = dt.datetime.now()
    later = sorted({t for t, *_ in times(now) if t > now})[:60]
    if not later:
        user("disable", "--now", "desktop-bell.timer"); (extra / "times.conf").unlink(missing_ok=True); return
    # Once a day it looks further ahead by itself
    lines = [f"OnCalendar={t:%Y-%m-%d %H:%M}:00" for t in later] + ["OnCalendar=*-*-* 04:00:30"]
    text = "[Timer]\n" + "\n".join(lines) + "\n"
    extra.mkdir(parents=True, exist_ok=True); f = extra / "times.conf"
    if f.exists() and f.read_text() == text and user("is-active", "desktop-bell.timer"): return
    f.write_text(text); user("daemon-reload"); user("is-enabled", "desktop-bell.timer") or user("enable", "desktop-bell.timer")
    # A timer that was restarted too often stays off until it is reset
    user("reset-failed", "desktop-bell.timer"); user("restart", "desktop-bell.timer")

def bell_sound():
    """A soft bell, made here: no sound file to carry around"""
    f = Path(os.environ.get("XDG_CACHE_HOME") or home / ".cache") / "desktop-bell.wav"
    if f.exists(): return f
    rate, notes, n = 32000, [(0, 523.25), (0.55, 659.25), (1.1, 783.99), (1.65, 1046.5), (3.1, 783.99), (3.65, 659.25)], int(32000 * 7.5)
    buf = [0.0] * n
    for start, hz in notes:
        s = int(start * rate)
        for i in range(min(n - s, int(rate * 3.6))):
            t = i / rate; a = min(1, t / 0.012)
            buf[s + i] += a * (math.sin(2 * math.pi * hz * t) * math.exp(-t * 1.5) + 0.32 * math.sin(2 * math.pi * hz * 2.005 * t) * math.exp(-t * 2.8) + 0.14 * math.sin(2 * math.pi * hz * 3.01 * t) * math.exp(-t * 5))
    top = max(map(abs, buf)); f.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(f), "wb") as w: w.setparams((1, 2, rate, n, "NONE", "")); w.writeframes(b"".join(struct.pack("<h", int(v / top * 23000)) for v in buf))
    return f

def ring():
    now = dt.datetime.now(); old = read(state, {}); rung = set(old.get("rung", []))
    # A little late is fine (the computer just woke up), a lot is not
    due = [(t, k, w) for t, k, w in times(now, 2) + times(now - dt.timedelta(days=1), 1) if 0 <= (now - t).total_seconds() < 150 and f"{t} {w.get('id')}" not in rung]
    seen, fresh = set(), []
    for t, k, w in due:
        key = f"{t} {w.get('id')}"
        if key not in seen: seen.add(key); fresh.append((k, w))
    save = {"rung": (list(rung) + list(seen))[-50:], "snoozed": [s for s in old.get("snoozed", []) if s["at"] > now.timestamp()]}
    state.write_text(json.dumps(save))
    alarms = [w for k, w in fresh if k == "alarm"]
    if alarms:
        f = store / "alarms.json"; d = read(f, {})
        for a in d.get("list", []):
            if a.get("on") and not a.get("days") and a.get("once") and a["once"] / 1000 <= now.timestamp() + 1: a["on"] = False
        if d: f.write_text(json.dumps(d, indent=1) + "\n")
    plan()
    for k, w in fresh:
        if k == "event": subprocess.run(["notify-send", "-a", "Calendar", "-i", "desktop-calendar", "-t", "30000", "-h", "string:desktop-entry:desktop-calendar", w.get("name") or "Reminder", ("Now" if not w.get("early", 10) else "At " + w["when"]) + ("\n" + w["note"][:200] if w.get("note") else "")])
    if alarms:
        subprocess.run(["hyprctl", "dispatch", 'hl.dsp.dpms({ action = "on" })'], stdout=subprocess.DEVNULL)
        env = dict(os.environ, ALARM_NAME=alarms[0].get("name") or "", ALARM_SOUND=str(bell_sound()), QS_DISABLE_CRASH_HANDLER="1")
        subprocess.run(["qs", "-n", "-p", str(home / ".config/quickshell/apps/ring.qml")], env=env)

def snooze(minutes, name):
    d = read(state, {}); d.setdefault("snoozed", []).append({"at": time.time() // 60 * 60 + minutes * 60, "name": name, "id": f"again{random.randrange(10**6)}"})
    state.write_text(json.dumps(d)); plan()

if __name__ == "__main__":
    what = sys.argv[1] if len(sys.argv) > 1 else ""
    if what == "plan": plan(); bell_sound()
    elif what == "ring": ring()
    elif what == "snooze": snooze(int(sys.argv[2]), sys.argv[3] if len(sys.argv) > 3 else "")
    else: print(__doc__)
