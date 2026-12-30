pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "catalog.js" as Catalog

// The heart of the app: the theme, every value, and what happens when one changes.
Singleton {
    id: app
    readonly property string home: Quickshell.env("HOME")
    readonly property string here: home + "/.config/quickshell/"
    readonly property string helper: here + "settings/helper.py"
    function glyph(code) { return String.fromCodePoint(code); }

    // ---- Theme (follows the theme switcher) ----
    property color bg: theme.colors?.bg ?? "#1a1b26"
    readonly property color panel: Qt.tint(bg, Qt.alpha(ink, 0.06))    // one step lighter than windows
    property color ink: theme.colors?.text ?? "#c6d0f5"
    property color muted: Qt.tint(theme.colors?.muted ?? "#8f93b3", Qt.alpha(ink, 0.15))     // reads on a selected row too
    property color accent: theme.colors?.accent ?? "#99d1db"
    property color accent2: theme.colors?.accent2 ?? "#babbf1"
    property color red: theme.colors?.red ?? "#e78284"
    property color yellow: theme.colors?.yellow ?? "#e6c85c"
    readonly property bool light: bg.hslLightness > 0.5
    readonly property color strong: light ? Qt.darker(ink, 1.25) : Qt.tint(ink, Qt.alpha("white", 0.35))
    readonly property color surface: Qt.alpha(ink, 0.05)
    readonly property color hairline: Qt.alpha(ink, 0.08)
    readonly property string wallpaper: theme.animated ? theme.thumb : theme.path
    readonly property string wallpaperName: theme.name
    readonly property var colors: theme.colors
    readonly property string kind: theme.category
    readonly property string blurred: (Quickshell.env("XDG_CACHE_HOME") || home + "/.cache") + "/theme-switcher/screen/blurred.jpg"
    property int looked: 0              // goes up with every new theme, so pictures with the same name load again
    property bool settled: false        // open in the right colours at once; only later changes fade
    Timer { interval: 300; running: true; onTriggered: app.settled = true }
    Behavior on bg { enabled: app.settled; ColorAnimation { duration: 320 } }
    Behavior on ink { enabled: app.settled; ColorAnimation { duration: 320 } }
    Behavior on muted { enabled: app.settled; ColorAnimation { duration: 320 } }
    Behavior on accent { enabled: app.settled; ColorAnimation { duration: 320 } }
    Behavior on accent2 { enabled: app.settled; ColorAnimation { duration: 320 } }
    FileView {
        path: app.home + "/.config/theme/current.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: app.looked++
        JsonAdapter {
            id: theme
            property var colors: null
            property string path: ""
            property string thumb: ""
            property string name: ""
            property string category: ""
            property bool animated: false
        }
    }

    // ---- Values ----
    property var chosen: ({})           // what you changed: key -> value
    property var firsts: ({})           // what it was before, from Hyprland itself
    FileView {
        id: file
        path: app.home + "/.config/hypr/settings.json"
        blockLoading: true
        blockWrites: true
        watchChanges: true
        printErrors: false
        property string wrote
        onFileChanged: reload()
        onLoaded: if (text() !== wrote) app.chosen = app.sound(app.mend(text()))      // changed by hand
        onSaveFailed: app.say("Couldn't save to ~/.config/hypr/settings.json")
    }
    FileView {
        id: original
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/hypr/" + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") + "/settings.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: app.firsts = app.parse(text())
    }
    // A slip in the file must not cost you the rest of it: take every line that is fine, like settings.lua does
    function mend(text) {
        try { return JSON.parse(text) ?? {}; } catch (e) { }
        let all = {};
        for (let l of text.split("\n")) {
            let p = l.match(/^\s*("(?:[^"\\]|\\.)*")\s*:\s*(.+?),?\s*$/);
            if (p) try { all[JSON.parse(p[1])] = JSON.parse(p[2]); } catch (e) { }
        }
        return all;
    }
    function parse(text) { try { return JSON.parse(text) ?? {}; } catch (e) { return {}; } }
    Timer { id: saving; interval: 250; onTriggered: app.save() }
    function save() {
        saving.stop();
        // One line each: settings.lua reads it that way
        file.wrote = JSON.stringify(chosen, Object.keys(chosen).sort(), 1) + "\n";
        file.setText(file.wrote);
    }

    function first(key) { return firsts[key] ?? extra[key] ?? Catalog.byKey[key]?.first; }
    // The file can be edited by hand: leave out what makes no sense
    function sound(all) {
        let fine = {};
        for (let k in all) {
            let it = Catalog.byKey[k], v = all[k];
            if (v === null || typeof v === "object") continue;
            if (it?.kind === "slider") { if (typeof v !== "number") continue; v = Math.max(it.min, Math.min(it.max, v)); }
            if (it?.kind === "switch" && !it.on && typeof v !== "boolean") continue;
            fine[k] = v;
        }
        return fine;
    }
    function value(key) { return chosen[key] ?? first(key); }
    function changed(key) { return chosen[key] !== undefined && !same(chosen[key], first(key)); }
    function same(a, b) { return typeof a === "number" && typeof b === "number" ? Math.abs(a - b) < 0.0005 : a === b; }
    property var extra: ({})            // firsts that are only known while running
    function known(key, v) { let e = Object.assign({}, extra); e[key] = v; extra = e; }
    readonly property var differ: Object.keys(chosen).filter(k => changed(k))

    // ---- Changing, and going back ----
    property var past: []               // [{ at, before: { key: value or undefined } }]
    property double lastChange: 0
    property string lastKey: ""
    function set(key, v) {
        let was = chosen[key];
        if (typeof v === "number") v = Math.round(v * 10000) / 10000;
        if (same(v, first(key))) v = undefined;
        if (same(was, v)) return;
        // One drag is one step back
        if (lastKey !== key || Date.now() - lastChange > 1200) past = past.concat({ before: { [key]: was } }).slice(-60);
        lastKey = key; lastChange = Date.now();
        write({ [key]: v });
    }
    // Several that belong together, as one step back
    function setAll(changes) {
        let before = {}, now = {};
        for (let k in changes) {
            let v = same(changes[k], first(k)) ? undefined : changes[k];
            if (!same(v, chosen[k])) { before[k] = chosen[k]; now[k] = v; }
        }
        if (!Object.keys(now).length) return;
        past = past.concat({ before: before }).slice(-60);
        lastKey = "";
        write(now);
    }
    function reset(keys) {
        let list = [].concat(keys).filter(k => chosen[k] !== undefined);
        if (!list.length) return;
        let before = {}, now = {};
        for (let k of list) { before[k] = chosen[k]; now[k] = undefined; }
        past = past.concat({ before: before }).slice(-60);
        lastKey = "";
        write(now);
    }
    function undo() {
        if (!past.length) return;
        let step = past[past.length - 1];
        past = past.slice(0, -1);
        lastKey = "";
        write(step.before);
        let keys = Object.keys(step.before), s = Catalog.byKey[keys[0]];
        say(keys.length > 1 ? keys.length + " changes undone" : (s ? s.title : "Change") + " undone");
        if (s) touched(keys[0]);
    }
    signal touched(string key)          // shows which one was undone
    function write(changes) {
        let c = Object.assign({}, chosen);
        for (let k in changes) { if (changes[k] === undefined) delete c[k]; else c[k] = changes[k]; }
        chosen = c;
        saving.restart();
        for (let k in changes) act(k, changes[k]);
    }

    // ---- Making it happen ----
    function act(key, v) {
        let s = Catalog.byKey[key];
        if (/^(general|decoration|animations|input|cursor|motion)\./.test(key)) hypr("require('settings').set(" + JSON.stringify(key) + "," + (v === undefined ? "nil" : JSON.stringify(v)) + ")", key);
        else if (key.startsWith("keys.") || key === "apps.terminal" || key === "apps.files") hypr("require('settings').set(" + JSON.stringify(key) + "," + (v === undefined ? "nil" : JSON.stringify(v)) + ")", key);
        else if (key.startsWith("screen ")) again.restart();
        if (s?.then) { later.what[s.then] = true; later.restart(); }
        if (key === "cursor.size" || key === "cursor.theme") { later.what.cursor = true; later.restart(); }
    }
    Timer { id: again; interval: 300; onTriggered: { app.save(); app.run(["hyprctl", "reload"]); } }
    property string holding: ""         // the slider under your finger
    function soon(what) { later.what[what] = true; later.restart(); }
    Timer {
        id: later
        property var what: ({})
        interval: 450
        onTriggered: {
            if (app.holding) { restart(); return; }
            app.save();
            let w = what;
            what = {};
            if (w.idle) app.run(["systemctl", "--user", "restart", "hypridle.service"]);
            if (w.night) app.hypr("hl.exec_cmd('~/.config/quickshell/settings/helper.py night')", "night");       // by Hyprland, so it stays when this app closes
            if (w.text) app.run(["gsettings", "set", "org.gnome.desktop.interface", "text-scaling-factor", String(app.value("text.scale"))]);
            if (w.cursor) {
                app.run(["gsettings", "set", "org.gnome.desktop.interface", "cursor-size", String(app.value("cursor.size"))]);
                app.run(["gsettings", "set", "org.gnome.desktop.interface", "cursor-theme", String(app.value("cursor.theme"))]);
            }
        }
    }
    function run(args) { Quickshell.execDetached(args); }

    // Straight to Hyprland, without starting a program each time: a slider can move the real gaps as you drag.
    // Only the newest value of each waits in line.
    property var line: []
    property string error: ""
    function hypr(code, name) {
        line = line.filter(l => !name || l.name !== name).concat({ name: name ?? "", code: code });
        if (!socket.busy) next();
    }
    function next() {
        if (!line.length) return;
        let l = line[0];
        line = line.slice(1);
        socket.code = l.code;
        socket.busy = true;
        socket.connected = true;
        stuck.restart();
    }
    Socket {
        id: socket
        property bool busy: false
        property string code
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/hypr/" + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") + "/.socket.sock"
        onConnectedChanged: {
            if (connected) { write("/eval " + code); flush(); }
            else if (busy) { busy = false; stuck.stop(); Qt.callLater(app.next); }
        }
        parser: SplitParser { onRead: text => { if (text && text !== "ok") { app.error = text; console.warn("Hyprland:", text); } } }
    }
    Timer { id: stuck; interval: 500; onTriggered: { socket.connected = false; socket.busy = false; app.next(); } }

    // ---- Facts, asked for once ----
    property var facts: ({})
    function ask(what, again) {
        if (facts[what] !== undefined && !again) return;
        let f = Object.assign({}, facts); if (!again) f[what] = null; facts = f;
        asker.createObject(app, { what: what });
    }
    Component {
        id: asker
        Process {
            id: one
            property string what
            running: true
            command: [app.helper, what]
            stdout: StdioCollector { onStreamFinished: { let f = Object.assign({}, app.facts); f[one.what] = app.parse(text); app.facts = f; one.destroy(); } }
        }
    }
    readonly property var computer: facts.computer ?? null

    // ---- The rest of the window ----
    property string page: "windows"
    property string message: ""
    function say(text) { message = text; quiet.restart(); }
    Timer { id: quiet; interval: 2200; onTriggered: app.message = "" }
    property var menu: null             // the open list: { from, options: [[value, text, icon?]], now, pick }
    property string wanted: ""          // a row to scroll to and light up
    property bool compare: false        // "Before" is held down
    function hold(on) {
        if (compare === on) return;
        compare = on;
        for (let s of Catalog.all) if (s.page === "windows" && changed(s.key))
            hypr("require('settings').set(" + JSON.stringify(s.key) + "," + (on ? "nil" : JSON.stringify(chosen[s.key])) + ")", s.key);
    }
    function shows(s) { return s.kind !== "hidden" && (!s.needs || (computer && (s.needs === "touchpad" ? computer.touchpad : s.needs === "light" ? computer.light : !!computer.battery))); }
    function open(door) {
        if (door === "bluetooth") run(["sh", "-c", '"$1" & sleep 0.7; qs -p "$2" ipc call control open bluetooth', "sh", here + "control/toggle.sh", here + "control/shell.qml"]);
        else if (door === "test-alert") run(["notify-send", "-a", "Settings", "-i", "preferences-desktop", "-t", String(value("alerts.stay") * 1000), "This is how they look", "It stays for " + value("alerts.stay") + " seconds"]);
        else if (door === "lock-now") run([here + "lock/lock.sh"]);
        else run([here + door + "/toggle.sh"]);
    }
    signal wantedItem(Item item)         // bring this row into view
    property real scrolled: 0           // how far the page is scrolled
    property real covered: 0            // how much of its top stays put, over the rows
    function icon(name) { return !name ? "" : name.startsWith("/") ? "file://" + name : Quickshell.iconPath(name, true) || Quickshell.iconPath("application-x-executable", true); }
    function chooseApp(kind, id) {
        let f = Object.assign({}, facts), a = Object.assign({}, f.apps);
        let picked = a[kind].all.find(x => x.id === id);
        a[kind] = Object.assign({}, a[kind], { now: id });
        f.apps = a;
        facts = f;
        if (kind === "terminal") return set("apps.terminal", picked.command);
        if (kind === "files") set("apps.files", "gtk-launch " + id.replace(/\.desktop$/, ""));
        run([helper, "choose", kind, id]);
    }
    function pretty(name) { let t = name.replace(/[-_]+/g, " "); return t.charAt(0).toUpperCase() + t.slice(1); }
}
