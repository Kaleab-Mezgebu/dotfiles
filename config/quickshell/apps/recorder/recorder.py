#!/usr/bin/env python3
"""recorder.py list             the recordings in Music/Recordings, each with its shape
recorder.py record [computer]  records until the input closes; "pause" holds it, "drop" throws it away; prints how loud it is, 25 times a second
recorder.py name FILE NEW    gives it another name
recorder.py cut FILE A B     keeps the part from A to B milliseconds as a copy
recorder.py clean FILE       a copy without hum and hiss, and evenly loud
All of them print "kept PATH"."""
import array, datetime, json, math, os, re, select, subprocess, sys, wave
from pathlib import Path
def music():
    try:
        for l in (Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "user-dirs.dirs").read_text().splitlines():
            if m := re.match(r'XDG_MUSIC_DIR="(.+)"', l):
                d = Path(m[1].replace("$HOME", str(Path.home())))
                if d != Path.home(): return d
    except OSError: pass
    return Path.home() / "Music"
folder, RATE, N = music() / "Recordings", 48000, 180
cache = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "desktop-recorder.json"
def loud(a): return min(1, math.sqrt(sum(v * v for v in a[::6]) / max(1, len(a[::6]))) / 32768 * 4.2) ** 0.62 if a else 0
def shape(f):
    raw = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", str(f), "-ac", "1", "-ar", "4000", "-f", "s16le", "-"], capture_output=True).stdout
    a = array.array("h", raw[:len(raw) // 2 * 2]); n = max(1, len(a) / N)
    out = [math.sqrt(sum(v * v for v in p) / len(p)) if (p := a[int(i * n):max(int(i * n) + 1, int((i + 1) * n))]) else 0 for i in range(N)]
    top = max(max(out), 300); return [round((v / top) ** 0.7, 3) for v in out], round(len(a) / 4)
def tidy(f):
    # How loud are its quiet moments, and how loud is the talking? The hiss goes, the talking comes to a good strength
    raw = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", str(f), "-ac", "1", "-ar", "16000", "-af", "highpass=f=75", "-f", "s16le", "-"], capture_output=True).stdout
    a = array.array("h", raw[:len(raw) // 2 * 2]); l = sorted(20 * math.log10(max(1, math.sqrt(sum(v * v for v in p) / len(p))) / 32768) for i in range(0, len(a) - 799, 800) if (p := a[i:i + 800:3]))
    if not l: return "anull"
    quiet, talk = l[int(len(l) * 0.12)], l[int(len(l) * 0.88)]; near = min(quiet, talk - 14)
    gate = f",agate=threshold={10 ** ((near + 9) / 20):.6f}:ratio=3:range=0.12:attack=6:release=240" if near > -75 else ""
    return f"highpass=f=75,afftdn=nr=22:nf={max(-80, min(-20, near + 7)):.1f}{gate},acompressor=threshold={10 ** ((talk - 3) / 20):.5f}:ratio=2.5:attack=12:release=220,volume={max(-6, min(26, -18 - talk)):.1f}dB,alimiter=limit=0.89:level=0"
what, *args = sys.argv[1:] or [""]
if what == "list":
    try: known = json.loads(cache.read_text())
    except (OSError, ValueError): known = {}
    out, keep = [], {}
    for f in folder.glob("*"):
        if f.suffix.lower() not in (".m4a", ".ogg", ".opus", ".mp3", ".wav", ".flac") or f.name.startswith("."): continue
        t = int(f.stat().st_mtime * 1000); k = f"{f}|{t}"
        if k not in known: known[k] = shape(f)
        keep[k] = known[k]; out.append({"path": str(f), "name": f.stem, "time": t, "shape": known[k][0], "ms": known[k][1]})
    if out: cache.parent.mkdir(exist_ok=True, parents=True); cache.write_text(json.dumps(keep))
    print(json.dumps(sorted(out, key=lambda r: -r["time"])))
elif what == "record":
    folder.mkdir(parents=True, exist_ok=True)
    now = datetime.datetime.now(); base = f"{now.day} {now:%B %H.%M}"; to, n = folder / f"{base}.m4a", 2
    while to.exists(): to = folder / f"{base} ({n}).m4a"; n += 1
    part = folder / f".{os.getpid()}.wav"
    mic = subprocess.Popen(["pw-record", *(["-P", "{ stream.capture.sink = true }"] if args[:1] == ["computer"] else []), "--raw", "--channels", "1", "--rate", str(RATE), "--format", "s16", "--latency", "40ms", "-"], stdout=subprocess.PIPE)
    held = drop = False; size = RATE // 25 * 2; left = b""; frames = 0; skip = 4        # the click of a microphone waking up
    with wave.open(str(part), "wb") as w:
        w.setparams((1, 2, RATE, 0, "NONE", ""))
        while True:
            ready, *_ = select.select([mic.stdout, sys.stdin], [], [], 2)
            if sys.stdin in ready:
                l = sys.stdin.readline()
                if l.strip() == "pause": held = not held
                elif l.strip() == "drop": drop = True; break
                elif not l or l.strip() == "stop": break
            if mic.stdout in ready:
                b = os.read(mic.stdout.fileno(), size)
                if not b: break
                left += b
                while len(left) >= size:
                    c, left = left[:size], left[size:]
                    if skip: skip -= 1; continue
                    if held: continue
                    w.writeframes(c); frames += size // 2; print(round(loud(array.array("h", c)), 3), flush=True)
    mic.terminate(); mic.wait()
    if drop or frames < RATE // 4: part.unlink()
    else:
        r = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-n", "-i", str(part), "-c:a", "aac", "-b:a", "128k", str(to)])
        if r.returncode: to = to.with_suffix(".wav"); part.rename(to)       # never lose it
        else: part.unlink()
        print("kept " + str(to), flush=True)
elif what == "name":
    f = Path(args[0]); new = re.sub(r'[/\\\0:*?"<>|\n]+', " ", args[1]).strip(" .")[:80]
    if new:
        to, n = f.with_name(new + f.suffix), 2
        while to.exists() and to != f: to = f.with_name(f"{new} ({n}){f.suffix}"); n += 1
        if to != f: f.rename(to)
        print("kept " + str(to))
elif what in ("cut", "clean"):
    f = Path(args[0]); base = re.sub(r" \((cut|clean)( \d+)?\)$", "", f.stem); to, n = f.with_name(f"{base} ({what}).m4a"), 2
    while to.exists(): to = f.with_name(f"{base} ({what} {n}).m4a"); n += 1
    how = ["-ss", str(float(args[1]) / 1000), "-to", str(float(args[2]) / 1000), "-i", str(f)] if what == "cut" else ["-i", str(f), "-af", tidy(f), "-ar", str(RATE)]
    if subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-n", *how, "-vn", "-c:a", "aac", "-b:a", "128k", str(to)]).returncode: to.unlink(missing_ok=True); sys.exit(1)
    print("kept " + str(to))
else: print(__doc__)
