import Quickshell
import Quickshell.Io
import QtQuick
import qs
// Talks to the counter (screentime.py). One question at a time; the newest of each kind waits in line.
Item {
    id: count
    property bool there: true           // the counter answers
    property bool asked: false          // it had its first chance to
    property var line: []
    property var now: null
    function ask(what, then) {
        let kind = what.do + (what.app ?? "");
        line = line.filter(l => l.kind !== kind).concat({ kind: kind, what: what, then: then });
        next();
    }
    function next() {
        if (now || !line.length) return;
        now = line[0];
        line = line.slice(1);
        late.restart();
        if (door.connected) { door.write(JSON.stringify(now.what) + "\n"); door.flush(); }
        else door.connected = true;
    }
    function lost() {
        there = false; asked = true;
        door.connected = false;
        now = null; line = [];
    }
    function broken() { late.stop(); if (now) lost(); else door.connected = false; }
    Timer { id: late; interval: 4000; onTriggered: count.lost() }
    Socket {
        id: door
        path: Quickshell.env("SCREENTIME_DOOR") || Quickshell.env("XDG_RUNTIME_DIR") + "/screen-time.sock"
        onConnectedChanged: {
            if (connected && count.now) { write(JSON.stringify(count.now.what) + "\n"); flush(); }
            else if (!connected && count.now && late.running) Qt.callLater(count.broken);
        }
        // Not right here: closing it inside its own message crashes Quickshell. The next question opens it again
        onError: Qt.callLater(count.broken)
        parser: SplitParser {
            onRead: text => {
                late.stop();
                let done = count.now;
                count.now = null;
                count.there = true; count.asked = true;
                let found = App.parse(text);
                if (found.error) console.warn("Screen time:", found.error);
                else done?.then?.(found);
                Qt.callLater(count.next);
            }
        }
    }

    // ---- Names and icons ----
    readonly property var special: ({ "desktop": ["Desktop", "user-desktop"], "desktop-settings": ["Settings", "preferences-system"] })
    readonly property var pictures: ({ "X": "twitter", "Gmail": "gmail", "YouTube": "youtube", "YouTube Music": "youtube-music", "Google Search": "google", "ChatGPT": "chatgpt", "Teams": "teams" })
    property var known: ({})
    // The list of apps is read a moment after the start: look everything up again then
    Connections { target: DesktopEntries; function onApplicationsChanged() { count.known = {}; } }
    function about(app) {               // [name, picture]
        if (known[app]) return known[app];
        let found;
        if (special[app]) found = [special[app][0], App.icon(special[app][1])];
        else if (app.startsWith("site:")) {
            let name = app.slice(5), icon = "";
            for (let i of [pictures[name], name.toLowerCase().replace(/ /g, "-"), "web-" + name.toLowerCase().replace(/ /g, "-")]) if (i && !icon) icon = Quickshell.iconPath(i, true);
            found = [name, icon || App.icon("internet-web-browser")];
        } else {
            let e = DesktopEntries.heuristicLookup(app) ?? DesktopEntries.heuristicLookup(app.replace(/-(stable|bin|browser)$/, ""));
            let parts = app.split("."), last = parts.length > 2 && /^(desktop|app|application|client)$/i.test(parts[parts.length - 1]) ? parts[parts.length - 2] : parts[parts.length - 1];
            let icon = (e?.icon ? App.icon(e.icon) : "") || App.icon(app.toLowerCase());
            let name = e?.name ?? App.pretty(last);
            found = [name.length > 28 ? App.pretty(last) : name, icon];
        }
        known[app] = found;
        return found;
    }
    // ---- Words for time ----
    function spoken(s) {                // 3 h 42 min
        let m = Math.round(s / 60);
        if (s < 60) return s > 0 ? "Under a minute" : "0 min";
        return m < 60 ? m + " min" : Math.floor(m / 60) + " h" + (m % 60 ? " " + m % 60 + " min" : "");
    }
    function brief(s) { let m = Math.round(s / 60); return s > 0 && s < 60 ? "< 1 min" : m < 60 ? m + " min" : Math.floor(m / 60) + " h" + (m % 60 ? " " + String(m % 60).padStart(2, "0") : ""); }
    readonly property bool half: App.value("clock.hours") === 12
    function clock(seconds) { return Qt.formatTime(new Date(seconds * 1000), half ? "h:mm AP" : "HH:mm"); }
    function hour(h) { h = h % 24; return half ? (h % 12 || 12) + (h < 12 ? " AM" : " PM") : String(h).padStart(2, "0"); }
}
