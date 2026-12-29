//@ pragma AppId desktop-photos
import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Effects
import Quickshell.Wayland
import qs.kit

// Photos: at home they hang in rows by month, in their own shapes; find them by word, album or colour. Opened, the picture lights the room. C lets its colours drop out, T makes it your theme, E is for small corrections.
ShellRoot {
    id: root
    property var all: []                                // every picture there is here
    property var list: []                               // the ones you are looking through: album, word, colour, order
    property string home: ""
    property string album: ""                           // "" all, "♥" favourites, or a folder in Pictures
    property int hue: -1
    property string order: "new"                        // new, name, big
    property int mark: 0                                // the one you are on
    property var rows: []                               // how they hang: { head, n } or { h, items: [{ i, x, w }] }
    property var chosen: ({})
    readonly property int many: Object.keys(chosen).length
    Store { id: mind; name: "photos"; first: ({ hearts: [], tall: 168 }) }
    readonly property var hearts: mind.value?.hearts ?? []
    readonly property real tall: mind.value?.tall ?? 168
    readonly property var months: "January February March April May June July August September October November December".split(" ")
    readonly property var colours: [["Red", "#d8504a"], ["Orange", "#e08b3a"], ["Yellow", "#e6c840"], ["Green", "#68a857"], ["Teal", "#3fa99c"], ["Blue", "#4584d0"], ["Purple", "#8d66c4"], ["Pink", "#dc7daa"], ["Dark", "#1c1c1e"], ["Light", "#f2f0ec"]]
    readonly property bool foreign: folder !== home     // opened from a folder that isn't Pictures
    function part(p) { let q = p.path.slice(home.length + 1).split("/"); return q.length > 1 ? q[0] : ""; }
    readonly property var albums: { if (foreign || !home) return []; let n = {}; for (let p of all) { let a = part(p); if (a) n[a] = (n[a] ?? 0) + 1; } return Object.keys(n).sort((a, b) => n[b] - n[a]).map(a => [a, n[a]]); }
    function day(t) { let d = new Date(t); return d.getDate() + " " + months[d.getMonth()] + (d.getFullYear() !== new Date().getFullYear() ? " " + d.getFullYear() : ""); }
    function sift(keep) {
        let l = all, q = search.text.trim().toLowerCase().split(/\s+/).filter(w => w);
        if (album === "♥") l = l.filter(p => hearts.includes(p.path)); else if (album) l = l.filter(p => part(p) === album);
        if (q.length) l = l.filter(p => { let d = new Date(p.time), t = (p.path.slice(home.length) + " " + months[d.getMonth()] + " " + d.getFullYear()).toLowerCase(); return q.every(w => t.includes(w)); });
        if (hue >= 0) l = l.filter(p => (p.hues?.[hue] ?? 0) >= (hue > 7 ? 45 : 14)).sort((a, b) => b.hues[hue] - a.hues[hue]);
        else if (order === "name") l = l.slice().sort((a, b) => a.name.localeCompare(b.name, undefined, { numeric: true })); else if (order === "big") l = l.slice().sort((a, b) => b.size - a.size); else l = l.slice().sort((a, b) => b.time - a.time);
        list = l; let at = keep ? l.findIndex(p => p.path === keep) : -1; mark = Math.max(0, at); lay();
        if (at < 0) hang.positionViewAtBeginning(); else bring(true);
    }
    // Rows that fill the width exactly, every picture in its own shape
    function lay() {
        let out = [], w = hang.width - 34, gap = 8, cur = [], sum = 0, x = 0, last = "";
        let shape = p => Math.max(0.55, Math.min(2.5, p.shape || 1.5));
        let close = full => { if (!cur.length) return; let h = full ? (w - gap * (cur.length - 1)) / sum : Math.min(tall, (w - gap * (cur.length - 1)) / sum), items = []; x = 0; for (let i of cur) { let k = shape(list[i]) * h; items.push({ i: i, x: x, w: k }); x += k + gap; } out.push({ h: h, items: items }); cur = []; sum = 0; };
        if (w < 100) return;
        // By month; by year when there are only a few in each; or just hung up
        let by = [d => months[d.getMonth()] + " " + d.getFullYear(), d => String(d.getFullYear()), null].find((f, n) => { if (!f) return true; let g = new Set(); for (let p of list) g.add(f(new Date(p.time))); return list.length / g.size >= (n ? 4 : 6) || g.size === 1; });
        for (let i = 0; i < list.length; i++) {
            if (order === "new" && hue < 0 && by) { let k = by(new Date(list[i].time)); if (k !== last) { close(false); last = k; out.push({ head: k, first: i, n: 0 }); } }
            cur.push(i); sum += shape(list[i]); if (sum * tall + gap * (cur.length - 1) >= w) close(true);
        }
        close(false);
        for (let k = 0; k < out.length; k++) if (out[k].head) { let next = out.slice(k + 1).find(o => o.head); out[k].n = (next ? next.first : list.length) - out[k].first; }
        rows = out;
    }
    function rowOf(i) { return rows.findIndex(o => o.items && i >= o.items[0].i && i <= o.items[o.items.length - 1].i); }
    function bring(mid) { let k = rowOf(mark); if (k >= 0) { hang.forceLayout(); if (k === 1 && rows[0].head) hang.positionViewAtBeginning(); else hang.positionViewAtIndex(k, mid ? ListView.Center : ListView.Contain); } }
    function step(to) { mark = Math.max(0, Math.min(list.length - 1, to)); bring(false); }
    function climb(dir) {                               // up or down: whatever hangs nearest above or below
        let k = rowOf(mark); if (k < 0) return; let me = rows[k].items.find(o => o.i === mark), mid = me.x + me.w / 2; k += dir; while (rows[k] && !rows[k].items) k += dir;
        if (!rows[k]) return; let best = rows[k].items[0]; for (let o of rows[k].items) if (Math.abs(o.x + o.w / 2 - mid) < Math.abs(best.x + best.w / 2 - mid)) best = o; step(best.i);
    }
    function heart(paths) { let l = hearts, on = !paths.every(p => l.includes(p)); mind.put(Object.assign({}, mind.value, { hearts: on ? l.concat(paths.filter(p => !l.includes(p))) : l.filter(p => !paths.includes(p)) })); if (paths.length > 1) Kit.say(paths.length + (on ? " are favourites now" : " are no favourites any more")); if (wall && album === "♥") sift(list[mark]?.path); }
    function choose(i, on) { let p = list[i]?.path, c = Object.assign({}, chosen); if (!p) return; if (on ?? !c[p]) c[p] = true; else delete c[p]; chosen = c; }
    function reach(i) { let a = Math.min(mark, i), b = Math.max(mark, i), c = Object.assign({}, chosen); for (let k = a; k <= b; k++) c[list[k].path] = true; chosen = c; mark = i; }
    function meant() { return many ? Object.keys(chosen) : list[mark] ? [list[mark].path] : []; }
    function copy(paths) { if (!paths.length) return; if (paths.length === 1) Kit.run(["sh", "-c", 'wl-copy < "$1"', "sh", paths[0]]); else Kit.run(["sh", "-c", 'printf "%s\\r\\n" "$@" | wl-copy -t text/uri-list', "sh", ...paths.map(url)]); Kit.say(paths.length > 1 ? paths.length + " pictures copied. Paste them in a folder or a chat" : "Picture copied"); }
    function toss(paths) {
        if (!paths.length) return; let was = all, list0 = list, at0 = at, mark0 = mark, stay = p => !paths.includes(p.path);
        gone = gone.concat(paths); all = all.filter(stay); list = list.filter(stay); if (!wall) at = list.length ? Math.min(at0, list.length - 1) : -1; dripping = false; chosen = ({}); mark = Math.max(0, Math.min(mark0, list.length - 1)); lay(); later.restart();
        Kit.say(paths.length > 1 ? paths.length + " pictures thrown away" : paths[0].split("/").pop() + " thrown away", () => { gone = gone.filter(p => !paths.includes(p)); all = was; list = list0; mark = mark0; lay(); if (!wall || at0 >= 0) at = at0; });
    }
    function wallNow() { mark = Math.max(0, at); let p = it?.path; at = -1; sift(p); learn(); win.focus(); }
    // Small previews and colours, made once and kept
    property int learned: 0
    property var news: ({})
    function learn() { if (teacher.running || !all.some(p => !p.known)) return; learned = 0; teacher.command = ["python3", Kit.here + "photos/photos.py", "index"].concat(foreign ? [folder] : []); teacher.running = true; }
    function hearNews() { let n = news, p = list[mark]?.path, y = hang.contentY > 60; news = ({}); all = all.map(i => n[i.path] ? Object.assign({}, i, n[i.path]) : i); if (wall) { let top = hang.indexAt(20, hang.contentY + 40), first = rows[top]?.items?.[0].i ?? rows[top]?.first ?? 0, path = list[first]?.path; sift(p); if (y) { let k = rowOf(list.findIndex(i => i.path === path)); if (k >= 0) hang.positionViewAtIndex(k, ListView.Beginning); } else hang.positionViewAtBeginning(); } }
    Process { id: teacher; stdout: SplitParser { onRead: l => { try { let i = JSON.parse(l); root.news[i.path] = i; if (++root.learned === 24) root.hearNews(); } catch (e) { } } } onExited: if (Object.keys(root.news).length) root.hearNews() }
    property int at: -1
    property string folder: ""
    property bool loaded: false
    readonly property var it: list[at] ?? null
    readonly property bool wall: at < 0                 // all pictures
    property bool mending: false
    property bool dripping: false
    property var gone: []                               // thrown away for real a little later, so Undo is easy
    property int fresh: 0

    Process {
        id: scan
        command: ["python3", Kit.here + "photos/photos.py", "list"]
        stdout: StdioCollector { onStreamFinished: { try { let d = JSON.parse(text); root.folder = d.folder; root.home = d.home; root.all = d.list; root.list = d.list; root.at = d.at; if (scan.then) { root.at = d.list.findIndex(i => i.path === scan.then); scan.then = ""; } if (root.wall) { root.sift(); root.learn(); } } catch (e) { } root.loaded = true; } }
        property string then: ""
    }
    function look(path) { scan.command = ["python3", Kit.here + "photos/photos.py", "list", path]; scan.running = true; }
    Component.onCompleted: if (!Quickshell.env("APP_OPEN")) scan.running = true
    function url(p) { return "file://" + p.split("/").map(encodeURIComponent).join("/"); }
    function go(n) { if (mending || !list.length) return; let to = at + n; if (to < 0 || to >= list.length) { bump.dir = n; bump.restart(); return; } dripping = false; turn.dir = n; at = to; }
    function open(i) { dripping = false; turn.dir = 0; at = i; }
    function size(f) { mind.put(Object.assign({}, mind.value, { tall: Math.max(90, Math.min(360, tall * f)) })); let p = list[mark]?.path; lay(); Qt.callLater(() => bring(true)); }
    function bin() {
        if (it && !mending) toss([it.path]);
    }
    Timer { id: later; interval: 7200; onTriggered: root.empty() }
    function empty() { if (gone.length) Kit.run(["gio", "trash", "--", ...gone]); gone = []; }
    // The same as T in Files: again puts the old one back
    property string before: ""
    property string worn: ""
    function theme() { if (!it || maker.running) return; let to = it.path; if (worn === to && before) { to = before; worn = ""; } else { if (!worn) before = wallpaper.path; worn = to; } maker.command = ["python3", Kit.home + "/.config/theme/files-look/make-theme.py", to]; maker.running = true; }
    Process { id: maker; onExited: code => { if (code) { root.worn = ""; Kit.say("This kind of picture can't be a theme"); } else Kit.say(root.worn ? "Your theme now. T again puts the old one back" : "The old one is back"); } }
    FileView { path: Kit.home + "/.config/theme/current.json"; watchChanges: true; printErrors: false; blockLoading: true; onFileChanged: reload(); JsonAdapter { id: wallpaper; property string path: "" } }

    Frame {
        id: win
        app: "photos"; name: root.wall ? "Photos" : ""
        wide: 1060; high: 690; least: Qt.size(560, 420)
        bare: true; pen: root.wall ? Kit.ink : "white"; lift: root.wall ? (root.many ? 58 : 0) : root.mending ? 132 : strip.up ? 66 : root.dripping ? 84 : 0
        closing: () => root.empty()
        onCalled: what => root.look(what)
        head: [
            Pill { visible: root.wall && root.list.length > 0 && win.window.width > 700; quiet: true; text: ({ new: "Newest", name: "By name", big: "Biggest" })[root.order]; icon: 0xf04ba; hint: "Another order"; onClicked: { root.hue = -1; root.order = ({ new: "name", name: "big", big: "new" })[root.order]; root.sift(); } },
            Pill { id: sieve; readonly property bool needed: root.wall && root.list.length + root.hue + 1 > 0 && win.window.width <= 760; visible: needed; quiet: !less.up && root.hue < 0; icon: 0xf0e0c; hint: less.up ? "" : "Colours and order"; onClicked: less.up = !less.up; onNeededChanged: if (!needed) less.up = false },
            Pill { visible: !root.mending && root.list.length > 0; ink: win.pen; quiet: true; icon: 0xf040a; hint: "Slideshow, P"; onClicked: show.begin() },
            Pill { readonly property bool on: root.hearts.includes(root.it?.path); visible: !root.wall && !root.mending; ink: win.pen; quiet: true; icon: on ? 0xf02d1 : 0xf02d5; hint: on ? "No favourite, H" : "Favourite, H"; onClicked: root.heart([root.it.path]) },
            Pill { visible: !root.wall && !root.mending; ink: win.pen; quiet: true; icon: 0xf03d8; hint: "Its colours, C"; onClicked: root.dripping = !root.dripping },
            Pill { visible: !root.wall && !root.mending; ink: win.pen; quiet: true; icon: 0xf0e09; hint: root.worn === root.it?.path ? "Old theme back, T" : "Make it my theme, T"; onClicked: root.theme() },
            Pill { visible: !root.wall && !root.mending && !stage.svg; ink: win.pen; quiet: true; icon: 0xf062e; hint: "Correct it, E"; onClicked: fix.begin() },
            Pill { visible: !root.wall && !root.mending; ink: win.pen; quiet: true; icon: 0xf01b4; hint: "Throw away, Delete"; onClicked: root.bin() }
        ]
        keys: root.mending ? [["R", "Turn"], ["Enter", "Keep as a copy"]]
            : root.wall ? [["Arrows", "Another picture"], ["Enter", "Open it"], ["X", "Choose several"], ["H", "Favourite"], ["P", "Slideshow"], ["Ctrl  F", "Search"], ["Ctrl  +  −", "Larger or smaller"], ["Ctrl  C", "Copy"], ["Delete", "Throw away"]]
            : [["Left  Right", "Another picture"], ["+  −  0", "Closer, further, all of it"], ["C", "Its colours"], ["T", "Make it my theme"], ["E", "Correct it"], ["H", "Favourite"], ["P", "Slideshow"], ["Ctrl  C", "Copy"], ["Delete", "Throw away"]]
        onKey: event => {
            let c = event.modifiers & Qt.ControlModifier, k = event.key;
            if (show.on) show.key(event);
            else if (root.mending) { if (k === Qt.Key_Escape) fix.end(); else if (k === Qt.Key_Return || c && k === Qt.Key_S) fix.keep(); else if (k === Qt.Key_R) fix.rotate(event.modifiers & Qt.ShiftModifier ? -1 : 1); else return; }
            else if (root.wall) {
                let shift = event.modifiers & Qt.ShiftModifier, n = root.list.length, go = f => { let was = root.mark; f(); if (shift) { let to = root.mark; root.mark = was; root.reach(to); } };
                if (k === Qt.Key_Escape) { if (root.many) root.chosen = ({}); else if (root.hue >= 0 || root.album || search.text) { root.hue = -1; root.album = ""; search.text = ""; root.sift(root.list[root.mark]?.path); } else return; }
                else if (c && k === Qt.Key_F || k === Qt.Key_Slash) search.forceActiveFocus();
                else if (c && k === Qt.Key_A) { let a = {}; for (let p of root.list) a[p.path] = true; root.chosen = a; }
                else if (c && k === Qt.Key_C) root.copy(root.meant());
                else if (c && (k === Qt.Key_Plus || k === Qt.Key_Equal)) root.size(1.18); else if (c && k === Qt.Key_Minus) root.size(1 / 1.18);
                else if (!n || c) return;
                else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) root.open(root.mark);
                else if (k === Qt.Key_Right) go(() => root.step(root.mark + 1)); else if (k === Qt.Key_Left) go(() => root.step(root.mark - 1)); else if (k === Qt.Key_Down) go(() => root.climb(1)); else if (k === Qt.Key_Up) go(() => root.climb(-1));
                else if (k === Qt.Key_PageDown) for (let i = 0; i < 3; i++) root.climb(1); else if (k === Qt.Key_PageUp) for (let i = 0; i < 3; i++) root.climb(-1);
                else if (k === Qt.Key_Home) root.step(0); else if (k === Qt.Key_End) root.step(n - 1);
                else if (k === Qt.Key_X) root.choose(root.mark); else if (k === Qt.Key_H) root.heart(root.meant()); else if (k === Qt.Key_Delete) root.toss(root.meant()); else if (k === Qt.Key_P) show.begin(); else return;
            }
            else if (k === Qt.Key_Escape) { if (root.dripping) root.dripping = false; else if (stage.zoomed) stage.fit(); else root.wallNow(); }
            else if (k === Qt.Key_H) root.heart([root.it.path]); else if (k === Qt.Key_P) show.begin();
            else if (k === Qt.Key_Right || k === Qt.Key_Space || k === Qt.Key_Left) root.go(k === Qt.Key_Left ? -1 : 1);
            else if (k === Qt.Key_Delete) root.bin();
            else if (k === Qt.Key_C && c) { root.copy([root.it.path]); }
            else if (k === Qt.Key_C) root.dripping = !root.dripping;
            else if (k === Qt.Key_T) root.theme();
            else if (k === Qt.Key_E && !stage.svg) fix.begin();
            else if (k === Qt.Key_Plus || k === Qt.Key_Equal) stage.zoom(1.35, stage.width / 2, stage.height / 2); else if (k === Qt.Key_Minus) stage.zoom(1 / 1.35, stage.width / 2, stage.height / 2);
            else if (k === Qt.Key_0) stage.fit(); else if (k === Qt.Key_1) stage.real();
            else if (k === Qt.Key_Home) root.open(0); else if (k === Qt.Key_End) root.open(root.list.length - 1);
            else return;
            event.accepted = true;
        }

        // ---------------- All pictures ----------------
        Rectangle {
            visible: root.wall; anchors.horizontalCenter: parent.horizontalCenter; y: 12; width: Math.min(300, parent.width - (parent.width > 700 ? 430 : 270)); height: 34; radius: 17
            color: Qt.alpha(Kit.ink, search.activeFocus ? 0.12 : 0.07); border { width: 1; color: search.activeFocus ? Qt.alpha(Kit.accent, 0.6) : "transparent" }
            Glyph { x: 13; anchors.verticalCenter: parent.verticalCenter; code: 0xf0349; color: Kit.muted; font.pixelSize: 15 }
            TextInput {
                id: search
                anchors { left: parent.left; leftMargin: 36; right: parent.right; rightMargin: 34; verticalCenter: parent.verticalCenter } color: Kit.strong; clip: true; selectByMouse: true; selectionColor: Qt.alpha(Kit.accent, 0.4); font { family: "Outfit"; pixelSize: 13 }
                onTextEdited: root.sift()
                Keys.onPressed: event => { if (event.key === Qt.Key_Escape) { text = ""; root.sift(); win.focus(); } else if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Down, Qt.Key_Tab].includes(event.key)) win.focus(); else return; event.accepted = true; }
                Label { visible: !search.text; text: "Name, folder or month"; color: Kit.muted }
            }
            Pill { visible: search.text !== ""; anchors { right: parent.right; rightMargin: 2; verticalCenter: parent.verticalCenter } height: 30; quiet: true; icon: 0xf0156; activeFocusOnTab: false; onClicked: { search.text = ""; root.sift(); win.focus(); } }
        }
        Item {
            id: bar
            visible: root.wall && root.loaded; x: 24; y: 58; width: parent.width - 48; height: 32
            ListView {
                id: shelf
                anchors { left: parent.left; right: dots.left; rightMargin: 16; top: parent.top; bottom: parent.bottom }
                orientation: ListView.Horizontal; spacing: 6; clip: true; boundsBehavior: Flickable.StopAtBounds
                WheelHandler { onWheel: event => shelf.contentX = Math.max(0, Math.min(Math.max(0, shelf.contentWidth - shelf.width), shelf.contentX - (event.angleDelta.y || event.angleDelta.x))) }
                model: [["", root.foreign ? root.folder.split("/").pop() : "All", root.all.length]].concat(root.hearts.length ? [["♥", "Favourites", root.all.filter(p => root.hearts.includes(p.path)).length]] : []).concat(root.albums.map(a => [a[0], a[0], a[1]])).concat(root.foreign ? [["/", "All pictures", ""]] : [])
                delegate: Rectangle {
                    id: chip
                    required property var modelData
                    readonly property bool on: root.album === modelData[0]
                    width: chipRow.implicitWidth + 24; height: 30; radius: 15; color: on ? Kit.accent : Qt.alpha(Kit.ink, chipOver.containsMouse ? 0.13 : 0.06); Behavior on color { ColorAnimation { duration: 140 } }
                    Row { id: chipRow; anchors.centerIn: parent; spacing: 7; Glyph { visible: chip.modelData[0] === "♥"; anchors.verticalCenter: parent.verticalCenter; code: 0xf02d1; color: chip.on ? Kit.bg : Kit.ink; font.pixelSize: 14 } Label { text: chip.modelData[1]; color: chip.on ? Kit.bg : Kit.ink; font { pixelSize: 13; weight: Font.DemiBold } } Label { text: chip.modelData[2]; color: chip.on ? Qt.alpha(Kit.bg, 0.75) : Kit.muted; font.pixelSize: 13 } }
                    Tap { id: chipOver; onClicked: { win.focus(); if (chip.modelData[0] === "/") { root.album = ""; scan.command = ["python3", Kit.here + "photos/photos.py", "list"]; scan.running = true; return; } root.album = chip.modelData[0]; root.sift(); } }
                }
            }
            // Find by colour
            Dots { id: dots; anchors { right: parent.right; verticalCenter: parent.verticalCenter } visible: win.window.width > 760; width: visible ? implicitWidth : 0 }
        }
        component Dots: Row {
            id: row
            // One stop for the Tab key; the arrows choose
            activeFocusOnTab: visible
            Keys.onPressed: event => {
                let n = root.colours.length, k = event.key;
                if (k === Qt.Key_Right) root.hue = (root.hue + 1) % n;
                else if (k === Qt.Key_Left) root.hue = root.hue < 1 ? n - 1 : root.hue - 1;
                else if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(k)) root.hue = -1;
                else return;
                root.sift(); event.accepted = true;
            }
            Repeater {
                model: root.colours
                Item {
                    id: dot
                    required property var modelData; required property int index
                    readonly property bool on: root.hue === index
                    width: 25; height: 30
                    Rectangle { anchors.centerIn: parent; width: 24; height: 24; radius: 12; color: "transparent"; border { width: 2; color: dot.on ? Kit.strong : "transparent" } }
                    Rectangle { anchors.centerIn: parent; width: dot.on ? 14 : dotOver.containsMouse ? 20 : 15; height: width; radius: width / 2; color: dot.modelData[1]; border { width: 1; color: Qt.alpha(Kit.ink, 0.28) } Behavior on width { NumberAnimation { duration: 180; easing { type: Easing.OutBack; overshoot: 2 } } } }
                    Rectangle { visible: row.activeFocus && dot.index === Math.max(0, root.hue); anchors.centerIn: parent; width: 28; height: 28; radius: 14; color: "transparent"; border { width: 1.5; color: Kit.accent } }
                    Tap { id: dotOver; onClicked: { root.hue = dot.on ? -1 : dot.index; root.sift(); win.focus(); } }
                    Timer { interval: 380; running: dotOver.containsMouse; onTriggered: Kit.point(dot, dot.modelData[0]) }
                    Connections { target: dotOver; function onContainsMouseChanged() { if (!dotOver.containsMouse) Kit.unpoint(dot); } }
                }
            }
        }
        // In a small window the colours and the order live here
        Rectangle {
            id: less
            property bool up: false
            z: 40; anchors { right: parent.right; rightMargin: 14 } y: up ? 56 : 48; width: 288; height: 132; radius: 18
            color: Qt.tint(Kit.bg, Qt.alpha(Kit.ink, 0.14)); border { width: 1; color: Qt.alpha(Kit.ink, 0.13) }
            opacity: up && root.wall ? 1 : 0; visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 140 } } Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: wheel => wheel.accepted = true }
            Label { x: 18; y: 13; text: "Colour"; color: Kit.muted }
            Dots { x: 14; y: 32 }
            Tabs { anchors.horizontalCenter: parent.horizontalCenter; y: 82; names: ["Newest", "By name", "Biggest"]; at: ["new", "name", "big"].indexOf(root.order); onPicked: i => { root.hue = -1; root.order = ["new", "name", "big"][i]; root.sift(); } }
        }
        MouseArea { z: 39; anchors { fill: parent; topMargin: 58 } visible: less.up; onPressed: { less.up = false; win.focus(); } }
        ListView {
            id: hang
            anchors { fill: parent; topMargin: 96; leftMargin: 14; rightMargin: 4 }
            visible: root.wall; clip: true; boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 500; header: Item { width: 1; height: 9 } bottomMargin: root.many ? 76 : 18
            onWidthChanged: if (root.wall && root.list.length) again.restart()
            Timer { id: again; interval: 30; onTriggered: root.lay() }
            WheelHandler { acceptedModifiers: Qt.ControlModifier; onWheel: event => root.size(event.angleDelta.y > 0 ? 1.12 : 1 / 1.12) }
            model: root.rows.length
            delegate: Item {
                id: line
                required property int index
                readonly property var r: root.rows[index] ?? ({ h: 0, items: [] })
                readonly property bool has: r.items !== undefined && r.items.length > 0 && root.mark >= r.items[0].i && root.mark <= r.items[r.items.length - 1].i
                width: hang.width; height: r.head ? (index ? 50 : 34) : r.h + 8; z: has ? 2 : 1
                Row {
                    visible: line.r.head !== undefined; anchors { left: parent.left; leftMargin: 12; bottom: parent.bottom; bottomMargin: 9 } spacing: 9
                    Label { id: title; text: line.r.head ?? ""; color: Kit.strong; font { pixelSize: 15; weight: Font.DemiBold } }
                    Label { anchors.baseline: title.baseline; text: line.r.n === 1 ? "1 picture" : (line.r.n ?? 0) + " pictures"; color: Kit.muted; font.pixelSize: 13 }
                }
                Repeater {
                    model: line.r.items?.length ?? 0
                    Item {
                        id: tile
                        required property int index
                        readonly property var o: line.r.items?.[index] ?? ({ i: -1, x: 0, w: 1 })
                        readonly property var p: root.list[o.i] ?? null
                        readonly property bool on: root.mark === o.i
                        readonly property bool picked: root.chosen[p?.path] === true
                        readonly property bool loved: root.hearts.includes(p?.path)
                        x: 10 + o.x; width: o.w; height: line.r.h ?? 0; z: on ? 2 : 1
                        scale: picked ? 0.95 : on ? 1.025 : 1; Behavior on scale { NumberAnimation { duration: 200; easing { type: Easing.OutBack; overshoot: 1.6 } } }
                        RectangularShadow { anchors.fill: parent; visible: tile.on; blur: 26; offset.y: 8; radius: 12; color: "#90000000" }
                        Rectangle { anchors.fill: parent; radius: 12; color: Kit.surface }
                        Image { id: small; anchors.fill: parent; source: tile.p ? root.url(tile.p.small || tile.p.path) : ""; sourceSize: tile.p?.small ? undefined : Qt.size(480, 480); fillMode: Image.PreserveAspectCrop; asynchronous: true; autoTransform: true; mipmap: true; visible: false }
                        Rectangle { id: round; anchors.fill: parent; radius: 12; visible: false; layer.enabled: true }
                        MultiEffect { anchors.fill: parent; source: small; maskEnabled: true; maskSource: round; maskThresholdMin: 0.5; maskSpreadAtMin: 1; opacity: small.status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 240 } } }
                        // You are here
                        Rectangle { anchors.fill: parent; radius: 12; opacity: tile.on ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 140 } } gradient: Gradient { GradientStop { position: 0; color: "#50000000" } GradientStop { position: 0.35; color: "transparent" } GradientStop { position: 0.55; color: "transparent" } GradientStop { position: 1; color: "#c8000000" } } }
                        Rectangle { anchors { fill: parent; margins: -5 } radius: 17; color: "transparent"; border { width: 3; color: Kit.accent } visible: tile.on || tile.picked; opacity: tile.on ? 1 : 0.75 }
                        Column {
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12; bottomMargin: 9 } visible: tile.on && parent.width > 90
                            Label { width: parent.width; text: tile.p?.name ?? ""; color: "white"; font { pixelSize: 13; weight: Font.DemiBold } }
                            Label { width: parent.width; text: tile.p ? root.day(tile.p.time) + ", " + (tile.p.size > 1048576 ? (tile.p.size / 1048576).toFixed(1) + " MB" : Math.max(1, Math.round(tile.p.size / 1024)) + " KB") : ""; color: "white"; opacity: 0.85; font.pixelSize: 12 }
                        }
                        Tap {
                            id: over
                            property point last: Qt.point(-1, -1)
                            // Only a mouse that really moves takes the mark along, not the pictures rolling past under it
                            onPositionChanged: mouse => { let q = mapToItem(win.stage, mouse.x, mouse.y); if (hang.seen.x !== q.x || hang.seen.y !== q.y) { hang.seen = q; root.mark = tile.o.i; } }
                            onClicked: mouse => { win.focus(); if (mouse.modifiers & Qt.ShiftModifier && hang.anchor >= 0) { root.mark = hang.anchor; root.reach(tile.o.i); } else if (mouse.modifiers & Qt.ControlModifier || root.many) { hang.anchor = tile.o.i; root.mark = tile.o.i; root.choose(tile.o.i); } else { root.mark = tile.o.i; root.open(tile.o.i); } }
                        }
                        component Dab: Rectangle { id: dab; property int code; property bool full; signal hit(); width: 26; height: 26; radius: 13; color: full ? Kit.accent : Qt.rgba(0, 0, 0, dabOver.containsMouse ? 0.62 : 0.4); border { width: full ? 0 : 1.5; color: "#c0ffffff" } Glyph { anchors.centerIn: parent; code: dab.code; color: dab.full ? Kit.bg : "white"; font.pixelSize: 15 } Tap { id: dabOver; anchors.margins: -4; onClicked: dab.hit() } }
                        Dab { x: 9; y: 9; visible: tile.on || tile.picked || root.many > 0; full: tile.picked; code: tile.picked ? 0xf012c : 0; onHit: { win.focus(); hang.anchor = tile.o.i; root.mark = tile.o.i; root.choose(tile.o.i); } }
                        Dab { anchors { right: parent.right; rightMargin: 9 } y: 9; visible: (tile.on || tile.loved) && parent.width > 76; border.width: 0; color: tile.on ? Qt.rgba(0, 0, 0, 0.4) : "transparent"; code: tile.loved ? 0xf02d1 : 0xf02d5; onHit: { win.focus(); root.heart([tile.p.path]); } }
                    }
                }
            }
            footer: Label { width: hang.width - 28; visible: root.hue >= 0 && teacher.running; height: visible ? 40 : 0; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: "Still learning the colours of your pictures, " + root.learned + " so far"; color: Kit.muted }
            property point seen: Qt.point(-1, -1)
            property int anchor: -1
        }
        Column {
            visible: root.wall && root.loaded && !root.list.length; anchors.centerIn: parent; spacing: 12
            Label { anchors.horizontalCenter: parent.horizontalCenter; text: !root.all.length ? "No pictures in " + root.folder.replace(Kit.home, "~") : root.hue >= 0 && teacher.running ? "Still learning the colours of your pictures, " + root.learned + " so far" : root.album === "♥" ? "No favourites yet. Press H on a picture" : "Nothing like that here"; color: Kit.muted; font.pixelSize: 15 }
            Pill { visible: root.all.length > 0; anchors.horizontalCenter: parent.horizontalCenter; text: "Show all"; onClicked: { root.hue = -1; root.album = ""; search.text = ""; root.sift(); win.focus(); } }
        }
        // ---- What to do with the chosen ones ----
        Rectangle {
            z: 5; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: root.wall && root.many ? 16 : -60 } visible: anchors.bottomMargin > -58; width: acts.width + 30; height: 48; radius: 24; color: Qt.tint(Kit.bg, Qt.alpha(Kit.ink, 0.15)); border { width: 1; color: Qt.alpha(Kit.ink, 0.14) }
            Behavior on anchors.bottomMargin { NumberAnimation { duration: 240; easing { type: Easing.OutBack; overshoot: 1.2 } } }
            MouseArea { anchors.fill: parent }
            Row {
                id: acts
                anchors.centerIn: parent; spacing: 6
                Label { height: 32; verticalAlignment: Text.AlignVCenter; leftPadding: 6; rightPadding: 8; text: root.many + " chosen"; color: Kit.strong; font.weight: Font.DemiBold }
                Pill { text: "Copy"; icon: 0xf018f; hint: "Ctrl + C"; onClicked: { root.copy(root.meant()); win.focus(); } }
                Pill { text: "Favourite"; icon: 0xf02d1; hint: "H"; onClicked: { root.heart(root.meant()); win.focus(); } }
                Pill { visible: win.window.width > 640; text: "Show in Files"; icon: 0xf024b; onClicked: { Kit.run(["dolphin", "--select", ...root.meant()]); win.focus(); } }
                Pill { text: "Throw away"; icon: 0xf01b4; hint: "Delete"; onClicked: { root.toss(root.meant()); win.focus(); } }
                Pill { quiet: true; icon: 0xf0156; hint: "Let go, Escape"; onClicked: { root.chosen = ({}); win.focus(); } }
            }
        }

        // ---------------- Slideshow ----------------
        Rectangle {
            id: show
            parent: win.stage; anchors.fill: parent; z: 80; color: "black"; visible: opacity > 0; opacity: on ? 1 : 0; clip: true
            Behavior on opacity { NumberAnimation { duration: 260 } }
            property bool on: false; property bool rest: false; property int i: 0; property bool flip: false
            function begin() { if (!root.list.length) return; i = root.wall ? root.mark : root.at; rest = false; on = true; win.window.fullscreen = true; one.source = two.source = ""; flip = false; put(); win.focus(); }
            function end() { on = false; win.window.fullscreen = false; if (root.wall) { root.mark = i; Qt.callLater(() => root.bring(true)); } else root.open(i); }
            function put() { let im = flip ? two : one; im.source = root.url(root.list[i].path); }
            function go(n) { i = (i + n + root.list.length) % root.list.length; flip = !flip; put(); next.restart(); }
            function key(event) { let k = event.key; event.accepted = true; if (k === Qt.Key_Right) go(1); else if (k === Qt.Key_Left) go(-1); else if (k === Qt.Key_Space) { rest = !rest; Kit.say(rest ? "Resting" : "Going on"); } else if (k === Qt.Key_H) root.heart([root.list[i].path]); else if (k === Qt.Key_Escape || k === Qt.Key_P || k === Qt.Key_Return) end(); }
            Timer { id: next; interval: 6000; repeat: true; running: show.on && !show.rest && root.list.length > 1; onTriggered: show.go(1) }
            IdleInhibitor { window: win.window; enabled: show.on }
            component Slide: Image {
                id: slide
                property bool mine
                readonly property bool here: mine && status === Image.Ready
                anchors.fill: parent; asynchronous: true; autoTransform: true; mipmap: true; sourceSize: Qt.size(show.width * 1.1, 0)
                fillMode: Math.abs(implicitWidth / Math.max(1, implicitHeight) / Math.max(0.1, show.width / Math.max(1, show.height)) - 1) < 0.28 ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                opacity: here ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 1100; easing.type: Easing.InOutSine } }
                onHereChanged: if (here) drift.restart()
                NumberAnimation { id: drift; target: slide; property: "scale"; from: 1; to: 1.07; duration: 8000; easing.type: Easing.OutSine; paused: running && show.rest }
            }
            Slide { id: one; mine: !show.flip } Slide { id: two; mine: show.flip }
            MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.BlankCursor; onClicked: show.end(); onWheel: wheel => show.go(wheel.angleDelta.y > 0 ? -1 : 1) }
        }

        // ---------------- One picture ----------------
        Item {
            id: view
            anchors.fill: parent
            visible: !root.wall
            // Its own light fills the room
            Rectangle { anchors.fill: parent; color: "#101010" }
            Image { id: dim; anchors.fill: parent; source: root.it ? root.url(root.it.small || root.it.path) : ""; sourceSize: Qt.size(20, 20); fillMode: Image.Stretch; asynchronous: !root.it?.small; smooth: true; visible: false; autoTransform: true; onStatusChanged: if (status === Image.Ready) { room.from = room.to; } }
            MultiEffect { id: room; property int from; property int to; anchors { fill: parent; margins: -60 } source: dim; blurEnabled: true; blur: 1; blurMax: 64; saturation: 0.15; opacity: dim.status === Image.Ready ? 0.62 : 0; Behavior on opacity { NumberAnimation { duration: 420 } } }

            Item {
                id: stage
                anchors { fill: parent; topMargin: 58; bottomMargin: root.mending ? 150 : strip.up ? 86 : 26; leftMargin: 24; rightMargin: 24 }
                Behavior on anchors.bottomMargin { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                readonly property bool svg: (root.it?.name ?? "").toLowerCase().endsWith(".svg")
                readonly property bool gif: (root.it?.name ?? "").toLowerCase().endsWith(".gif")
                property real k: 1; property real px: 0; property real py: 0
                readonly property bool zoomed: k > 1.01
                property bool glide: true
                readonly property real iw: photo.implicitWidth || 1
                readonly property real ih: photo.implicitHeight || 1
                readonly property bool side: root.mending && fix.turns % 2 !== 0
                readonly property real base: Math.min(width / (side ? ih : iw), height / (side ? iw : ih), svg ? 99 : 1.6)
                function fit() { glide = true; k = 1; px = py = 0; }
                function real() { glide = true; k = Math.max(1, 1 / base); px = py = 0; }
                function hold() { let mx = Math.max(0, (iw * base * k - width) / 2), my = Math.max(0, (ih * base * k - height) / 2); px = Math.max(-mx, Math.min(mx, px)); py = Math.max(-my, Math.min(my, py)); }
                function zoom(f, x, y) { let n = Math.max(1, Math.min(Math.max(8, 6 / base), k * f)); let cx = x - width / 2, cy = y - height / 2; px = cx - (cx - px) * n / k; py = cy - (cy - py) * n / k; k = n; hold(); }
                // The small preview stands in until the picture itself is read
                Image {
                    id: early
                    property bool stay: false
                    readonly property real s: Math.min(stage.width / (implicitWidth || 1), stage.height / (implicitHeight || 1), implicitHeight < 420 ? 1.6 : 99)
                    anchors.centerIn: parent; width: implicitWidth * s; height: implicitHeight * s; smooth: true
                    source: root.it?.small ? root.url(root.it.small) : ""
                    visible: stay && !root.fresh && !root.mending && !stage.gif
                }
                Item {
                    id: card
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: stage.px + turn.slip; anchors.verticalCenterOffset: stage.py
                    width: stage.iw * stage.base * stage.k; height: stage.ih * stage.base * stage.k
                    opacity: photo.status === Image.Ready ? 1 - Math.min(1, Math.abs(turn.slip) / 160) : 0
                    rotation: root.mending ? fix.angle : 0
                    Behavior on width { enabled: stage.glide; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    Behavior on height { enabled: stage.glide; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    RectangularShadow { anchors.fill: parent; blur: 46; spread: -4; offset.y: 16; color: "#88000000"; radius: 6; visible: !root.mending }
                    Image { id: photo; anchors.fill: parent; source: root.it && !stage.gif ? root.url(root.it.path) + (root.fresh ? "?" + root.fresh : "") : stage.gif && root.it ? root.url(root.it.path) : ""; asynchronous: true; autoTransform: true; mipmap: true; smooth: true; cache: false; visible: !root.mending && !stage.gif; onStatusChanged: { if (status === Image.Loading) { stage.glide = false; early.stay = turn.dir === 0; } else { if (status === Image.Ready) { stage.k = 1; stage.px = stage.py = 0; turn.come(); } settle.restart(); } } }
                    Timer { id: settle; interval: 120; onTriggered: { stage.glide = true; early.stay = false; } }
                    AnimatedImage { anchors.fill: parent; visible: stage.gif; source: stage.gif && root.it ? root.url(root.it.path) : ""; playing: visible }
                    ShaderEffect {
                        id: adjusted
                        anchors.fill: parent; visible: root.mending
                        property var source: photo
                        property real light: fix.hold ? 0 : fix.v.light; property real contrast: fix.hold ? 0 : fix.v.contrast; property real warmth: fix.hold ? 0 : fix.v.warmth; property real colour: fix.hold ? 0 : fix.v.colour; property real fade: fix.hold ? 0 : fix.v.fade; property real vignette: 0
                        property rect part: Qt.rect(0, 0, 1, 1)
                        fragmentShader: Qt.resolvedUrl("photos/adjust.frag.qsb")
                    }
                    // What stays of the picture
                    Item {
                        id: crop
                        anchors.fill: parent; visible: root.mending
                        property rect r: Qt.rect(0, 0, 1, 1)
                        readonly property real x1: r.x * width; readonly property real y1: r.y * height; readonly property real w1: r.width * width; readonly property real h1: r.height * height
                        Rectangle { width: parent.width; height: crop.y1; color: "#a0000000" } Rectangle { y: crop.y1 + crop.h1; width: parent.width; height: parent.height - y; color: "#a0000000" } Rectangle { y: crop.y1; width: crop.x1; height: crop.h1; color: "#a0000000" } Rectangle { x: crop.x1 + crop.w1; y: crop.y1; width: parent.width - x; height: crop.h1; color: "#a0000000" }
                        Rectangle { x: crop.x1; y: crop.y1; width: crop.w1; height: crop.h1; color: "transparent"; border { width: 1.5; color: "white" } opacity: 0.9
                            Repeater { model: 2; Rectangle { required property int index; x: parent.width * (index + 1) / 3; width: 1; height: parent.height; color: "white"; opacity: grab.pressed ? 0.45 : 0; Behavior on opacity { NumberAnimation { duration: 160 } } } }
                            Repeater { model: 2; Rectangle { required property int index; y: parent.height * (index + 1) / 3; height: 1; width: parent.width; color: "white"; opacity: grab.pressed ? 0.45 : 0; Behavior on opacity { NumberAnimation { duration: 160 } } } }
                        }
                        Repeater { model: 4; Rectangle { required property int index; x: crop.x1 + (index % 2) * crop.w1 - 7; y: crop.y1 + Math.floor(index / 2) * crop.h1 - 7; width: 14; height: 14; radius: 7; color: "white" } }
                        MouseArea {
                            id: grab
                            anchors { fill: parent; margins: -12 } hoverEnabled: true
                            property int ex: 0; property int ey: 0; property point from; property rect was
                            function edges(x, y) { let e = 16, a = Math.abs(x - crop.x1) < e ? -1 : Math.abs(x - crop.x1 - crop.w1) < e ? 1 : 0, b = Math.abs(y - crop.y1) < e ? -1 : Math.abs(y - crop.y1 - crop.h1) < e ? 1 : 0; let inn = x > crop.x1 - e && x < crop.x1 + crop.w1 + e && y > crop.y1 - e && y < crop.y1 + crop.h1 + e; return inn ? [a, b, true] : [0, 0, false]; }
                            cursorShape: ex && ey ? (ex * ey > 0 ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor) : ex ? Qt.SizeHorCursor : ey ? Qt.SizeVerCursor : Qt.SizeAllCursor
                            onPressed: mouse => { from = Qt.point(mouse.x, mouse.y); was = crop.r; }
                            onPositionChanged: mouse => {
                                if (!pressed) { let e = edges(mouse.x - 12, mouse.y - 12); ex = e[0]; ey = e[1]; return; }
                                let dx = (mouse.x - from.x) / crop.width, dy = (mouse.y - from.y) / crop.height, m = 0.06, x = was.x, y = was.y, r = x + was.width, b = y + was.height, lim = (v, a, z) => Math.max(a, Math.min(z, v));
                                if (!ex && !ey) { x = lim(x + dx, 0, 1 - was.width); y = lim(y + dy, 0, 1 - was.height); crop.r = Qt.rect(x, y, was.width, was.height); return; }
                                if (ex < 0) x = lim(x + dx, 0, r - m); if (ex > 0) r = lim(r + dx, x + m, 1); if (ey < 0) y = lim(y + dy, 0, b - m); if (ey > 0) b = lim(b + dy, y + m, 1);
                                crop.r = Qt.rect(x, y, r - x, b - y);
                            }
                        }
                    }
                }
                Label { anchors.centerIn: parent; visible: photo.status === Image.Error && !stage.gif; text: "This picture can't be shown"; color: "white" }
                NumberAnimation { id: turn; property int dir: 0; property real slip: 0; target: turn; property: "slip"; duration: 260; easing.type: Easing.OutCubic; function come() { if (!dir) { slip = 0; return; } from = 70 * dir; to = 0; restart(); } }
                SequentialAnimation { id: bump; property int dir: 1; NumberAnimation { target: turn; property: "slip"; to: -26 * bump.dir; duration: 110; easing.type: Easing.OutCubic } NumberAnimation { target: turn; property: "slip"; to: 0; duration: 340; easing { type: Easing.OutBack; overshoot: 2 } } }
                MouseArea {
                    id: hand
                    anchors { fill: parent; margins: -24 } enabled: !root.mending; hoverEnabled: true
                    cursorShape: pressed && stage.zoomed ? Qt.ClosedHandCursor : stage.zoomed ? Qt.OpenHandCursor : Qt.ArrowCursor
                    property point last; property real sum: 0; property real speed: 0
                    onPressed: mouse => { win.focus(); last = Qt.point(mouse.x, mouse.y); sum = 0; speed = 0; stage.glide = false; }
                    onPositionChanged: mouse => { strip.wake(); if (!pressed) return; let dx = mouse.x - last.x, dy = mouse.y - last.y; last = Qt.point(mouse.x, mouse.y); if (stage.zoomed) { stage.px += dx; stage.py += dy; stage.hold(); } else { sum += dx; speed = speed * 0.6 + dx * 0.4; turn.slip = sum; } }
                    onReleased: { stage.glide = true; if (!stage.zoomed && sum) { if ((Math.abs(sum) > 90 || Math.abs(speed) > 9) && root.list[root.at - Math.sign(sum)]) root.go(-Math.sign(sum)); else { bump.dir = 0; bump.restart(); } } }
                    onDoubleClicked: mouse => { if (stage.zoomed) stage.fit(); else { stage.glide = true; stage.zoom(Math.max(2, 1 / stage.base), mouse.x - 24, mouse.y - 24); } }
                    onWheel: wheel => { stage.glide = false; stage.zoom(Math.pow(1.0017, wheel.angleDelta.y), wheel.x - 24, wheel.y - 24); stage.glide = true; }
                }
            }
            Rectangle { width: parent.width; height: 96; opacity: stage.zoomed ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 200 } } gradient: Gradient { GradientStop { position: 0; color: "#a0000000" } GradientStop { position: 1; color: "transparent" } } }
            Pill { x: 14; y: 13; visible: !root.mending; ink: "white"; quiet: true; icon: 0xf0141; text: "All"; activeFocusOnTab: false; onClicked: root.wallNow() }
            Label { x: 88; y: 13; height: 32; verticalAlignment: Text.AlignVCenter; width: parent.width - 410; visible: !root.mending; color: "white"; font { pixelSize: 13; weight: Font.Medium } text: root.it?.name ?? "" }
            Label { x: 24; y: 13; height: 32; verticalAlignment: Text.AlignVCenter; visible: root.mending; color: "white"; font { pixelSize: 18; weight: Font.DemiBold } text: "Correct" }

            // ---- The others in the folder ----
            Item {
                id: strip
                property bool up: awake && root.list.length > 1 && !root.mending && !root.dripping
                property bool awake: true
                function wake() { awake = true; doze.restart(); }
                Timer { id: doze; interval: 2600; running: true; onTriggered: if (!film.moving && !filmHover.hovered) strip.awake = false }
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: up ? 14 : -80 } height: 58
                opacity: up ? 1 : 0; visible: opacity > 0
                Behavior on anchors.bottomMargin { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 200 } }
                HoverHandler { id: filmHover; onHoveredChanged: strip.wake() }
                ListView {
                    id: film
                    anchors.fill: parent; orientation: ListView.Horizontal; spacing: 6; clip: true
                    model: root.list.length; currentIndex: root.at; reuseItems: true
                    preferredHighlightBegin: width / 2 - 39; preferredHighlightEnd: width / 2 + 39; highlightRangeMode: ListView.StrictlyEnforceRange; interactive: false; highlightMoveDuration: 260
                    delegate: Item {
                        required property int index
                        readonly property bool on: root.at === index
                        width: on ? 78 : 52; height: 58; Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                        Rectangle { anchors { fill: parent; topMargin: parent.on ? 0 : 4; bottomMargin: anchors.topMargin } radius: 8; color: "#40ffffff"; clip: true
                            Image { anchors.fill: parent; source: root.list[parent.parent.index] ? root.url(root.list[parent.parent.index].small || root.list[parent.parent.index].path) : ""; sourceSize: Qt.size(128, 128); fillMode: Image.PreserveAspectCrop; asynchronous: true; autoTransform: true; opacity: parent.parent.on ? 1 : one.containsMouse ? 0.95 : 0.72 } }
                        Rectangle { anchors.fill: parent; visible: parent.on; color: "transparent"; radius: 8; border { width: 2; color: "white" } }
                        Tap { id: one; onClicked: { turn.dir = parent.index > root.at ? 1 : -1; root.at = parent.index; win.focus(); } }
                    }
                }
            }

            // ---- Its colours drop out ----
            Canvas {
                id: reader
                width: 64; height: 64; visible: true; opacity: 0
                property var drops: []
                property string wanted: ""
                function read() { drops = []; wanted = dim.source; if (isImageLoaded(tiny.source)) requestPaint(); else loadImage(tiny.source); }
                onImageLoaded: requestPaint()
                onPaint: {
                    if (!root.dripping || !isImageLoaded(tiny.source)) return;
                    let c = getContext("2d"), n = 64; c.clearRect(0, 0, n, n); c.drawImage(tiny.source, 0, 0, n, n);
                    let d = c.getImageData(0, 0, n, n).data, px = [];
                    for (let i = 0; i < n * n; i++) if (d[i * 4 + 3] > 128) px.push([d[i * 4], d[i * 4 + 1], d[i * 4 + 2], i % n / n, Math.floor(i / n) / n]);
                    if (!px.length) return;
                    // Colours that are far from each other and that there is enough of
                    let far = (a, b) => { let r = (a[0] + b[0]) / 2, x = a[0] - b[0], y = a[1] - b[1], z = a[2] - b[2]; return (2 + r / 256) * x * x + 4 * y * y + (3 - r / 256) * z * z; };
                    let mids = [px[Math.floor(px.length / 2)]];
                    while (mids.length < 6) { let best = null, m = -1; for (let i = 0; i < px.length; i += 3) { let p = px[i], q = Math.min(...mids.map(k => far(p, k))) * (0.4 + (Math.max(p[0], p[1], p[2]) - Math.min(p[0], p[1], p[2])) / 255); if (q > m) { m = q; best = p; } } mids.push(best); }
                    for (let round = 0; round < 7; round++) { let s = mids.map(() => [0, 0, 0, 0]); for (let p of px) { let b = 0, m = 1e12; for (let k = 0; k < 6; k++) { let q = far(p, mids[k]); if (q < m) { m = q; b = k; } } s[b][0] += p[0]; s[b][1] += p[1]; s[b][2] += p[2]; s[b][3]++; } mids = mids.map((k, i) => s[i][3] ? [s[i][0] / s[i][3], s[i][1] / s[i][3], s[i][2] / s[i][3], 0, 0, s[i][3]] : k); }
                    // Every drop starts where its colour is in the picture
                    let hex = v => Math.round(v).toString(16).padStart(2, "0");
                    drops = mids.map(k => { let b = px[0], m = 1e12; for (let p of px) { let q = far(p, k); if (q < m) { m = q; b = p; } } return { c: "#" + hex(k[0]) + hex(k[1]) + hex(k[2]), x: b[3], y: b[4], l: k[0] * 0.3 + k[1] * 0.59 + k[2] * 0.11 }; }).sort((a, b) => a.x - b.x);
                }
                Image { id: tiny; visible: false; source: root.dripping && root.it ? root.url(root.it.path) : ""; sourceSize: Qt.size(64, 64); onStatusChanged: if (status === Image.Ready) reader.read() }
            }
            Repeater {
                model: root.dripping ? reader.drops : []
                Item {
                    id: drop
                    required property var modelData
                    required property int index
                    readonly property real x0: stage.x + card.x + modelData.x * card.width
                    readonly property real y0: stage.y + card.y + modelData.y * card.height
                    readonly property real x1: view.width / 2 + (index - 2.5) * 96
                    readonly property real y1: view.height - 62
                    property real grow: 0; property real fall: 0; property real land: 0
                    x: x0 + (x1 - x0) * fall; y: y0 + (y1 - y0) * fall * fall
                    SequentialAnimation {
                        running: true
                        PauseAnimation { duration: 70 * drop.index }
                        NumberAnimation { target: drop; property: "grow"; to: 1; duration: 340; easing { type: Easing.OutBack; overshoot: 2 } }
                        NumberAnimation { target: drop; property: "fall"; to: 1; duration: 520 }
                        NumberAnimation { target: drop; property: "land"; from: 0; to: 1; duration: 620; easing { type: Easing.OutElastic; amplitude: 1; period: 0.45 } }
                    }
                    Rectangle {
                        id: blob
                        readonly property real flat: drop.fall < 1 ? 1 + drop.fall * 0.35 : 1
                        anchors.centerIn: parent; width: 56 * drop.grow; height: width; radius: width / 2; color: drop.modelData.c; border { width: 2.5; color: "white" }
                        transform: Scale { origin { x: blob.width / 2; y: blob.height / 2 } xScale: drop.fall < 1 ? 1 / blob.flat : 1.35 - 0.35 * drop.land; yScale: drop.fall < 1 ? blob.flat : 0.65 + 0.35 * drop.land }
                        scale: dab.containsMouse ? 1.12 : 1; Behavior on scale { NumberAnimation { duration: 180; easing { type: Easing.OutBack; overshoot: 2 } } }
                        Tap { id: dab; onClicked: { Kit.copy(drop.modelData.c); Kit.say(drop.modelData.c + " copied"); } }
                    }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; y: 34; text: drop.modelData.c; color: "white"; opacity: drop.fall === 1 ? 0.95 : 0; Behavior on opacity { NumberAnimation { duration: 200 } } font.pixelSize: 12 }
                }
            }

            // ---- Small corrections ----
            Item {
                id: fix
                readonly property var none: ({ light: 0, contrast: 0, warmth: 0, colour: 0, fade: 0 })
                property var v: none
                property int turns: 0
                property real angle: turns * 90
                property bool hold: false
                property bool busy: false
                readonly property bool changed: turns % 4 !== 0 || crop.r.width < 0.999 || crop.r.height < 0.999 || Object.keys(v).some(k => Math.abs(v[k]) > 0.001)
                Behavior on angle { enabled: root.mending; NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                function begin() { if (!root.it || stage.gif || photo.status !== Image.Ready) return; root.dripping = false; stage.fit(); v = none; turns = 0; crop.r = Qt.rect(0, 0, 1, 1); root.mending = true; }
                function end() { root.mending = false; busy = false; }
                function rotate(n) { turns += n; }
                function shape(a) { let w = stage.iw, h = stage.ih; if (turns % 2) a = 1 / a; let cw = Math.min(1, h * a / w), ch = Math.min(1, w / a / h); crop.r = Qt.rect((1 - cw) / 2, (1 - ch) / 2, cw, ch); }
                function keep() {
                    if (busy) return; if (!changed) return end();
                    busy = true;
                    let w = Math.round(stage.iw * crop.r.width), h = Math.round(stage.ih * crop.r.height), s = Math.min(1, 8000 / Math.max(w, h));
                    w = Math.max(1, Math.round(w * s)); h = Math.max(1, Math.round(h * s)); let side = Math.abs(turns) % 2, path = root.it.path, tmp = Quickshell.env("XDG_RUNTIME_DIR") + "/photo-" + Date.now() + ".png";
                    proof.w = w; proof.h = h; proof.width = side ? h : w; proof.height = side ? w : h;
                    proof.grabToImage(r => { if (!r.saveToFile(tmp)) { busy = false; return Kit.say("Couldn't keep it"); } keeper.command = ["python3", Kit.here + "photos/photos.py", "keep", tmp, path]; keeper.running = true; }, Qt.size(proof.width, proof.height));
                }
                Process { id: keeper; stdout: StdioCollector { onStreamFinished: { let p = text.trim(); fix.busy = false; if (!p) return Kit.say("Couldn't keep it"); fix.end(); scan.then = p; root.look(p); Kit.say("Kept as " + p.split("/").pop() + ". The first one is untouched"); } } }
                // The finished picture in its full size, drawn where nobody sees it
                Item { x: 20000; Item { id: proof; property real w: 1; property real h: 1; ShaderEffect { anchors.centerIn: parent; width: proof.w; height: proof.h; rotation: fix.turns * 90; visible: fix.busy; property var source: photo; property real light: fix.v.light; property real contrast: fix.v.contrast; property real warmth: fix.v.warmth; property real colour: fix.v.colour; property real fade: fix.v.fade; property real vignette: 0; property rect part: crop.r; fragmentShader: Qt.resolvedUrl("photos/adjust.frag.qsb") } } }
            }
            Rectangle {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: root.mending ? 16 : -150 } width: Math.min(parent.width - 32, 880); height: 118; radius: 20; color: Qt.alpha(Kit.bg, 0.86)
                visible: anchors.bottomMargin > -140
                Behavior on anchors.bottomMargin { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                MouseArea { anchors.fill: parent }
                Row {
                    x: 20; y: 14; spacing: 16
                    Repeater {
                        model: [["Light", "light", -1], ["Contrast", "contrast", -1], ["Warmth", "warmth", -1], ["Colour", "colour", -1], ["Fade", "fade", 0]]
                        Item {
                            id: knob
                            required property var modelData
                            readonly property real val: fix.v[modelData[1]]
                            width: (Math.min(view.width - 32, 880) - 40 - 64) / 5; height: 44
                            Label { text: knob.modelData[0]; font { pixelSize: 13; weight: Font.Medium } } Label { anchors.right: parent.right; text: Math.round(knob.val * 100); color: Kit.muted; font.pixelSize: 13 }
                            readonly property real zero: modelData[2] < 0 ? 0.5 : 0
                            readonly property real part: modelData[2] < 0 ? (val + 1) / 2 : val
                            Rectangle { y: 29; width: parent.width; height: 4; radius: 2; color: Qt.alpha(Kit.ink, 0.16) }
                            Rectangle { y: 29; x: Math.min(knob.zero, knob.part) * parent.width; width: Math.abs(knob.part - knob.zero) * parent.width; height: 4; radius: 2; color: Kit.accent }
                            Rectangle { x: knob.part * parent.width - 8; y: 23; width: 16; height: 16; radius: 8; color: Kit.strong; scale: slideArea.pressed ? 1.25 : 1; Behavior on scale { NumberAnimation { duration: 120 } } }
                            MouseArea { id: slideArea; anchors { fill: parent; topMargin: 14; leftMargin: -8; rightMargin: -8 } cursorShape: Qt.PointingHandCursor; function put(x) { let p = Math.max(0, Math.min(1, (x - 8) / knob.width)), n = knob.modelData[2] < 0 ? p * 2 - 1 : p; if (Math.abs(n) < 0.05) n = 0; fix.v = Object.assign({}, fix.v, { [knob.modelData[1]]: n }); } onPressed: mouse => put(mouse.x); onPositionChanged: mouse => put(mouse.x); onDoubleClicked: fix.v = Object.assign({}, fix.v, { [knob.modelData[1]]: 0 }); onWheel: wheel => { let lo = knob.modelData[2]; fix.v = Object.assign({}, fix.v, { [knob.modelData[1]]: Math.max(lo, Math.min(1, knob.val + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))) }); } }
                        }
                    }
                }
                Row {
                    x: 16; y: 72; spacing: 6
                    Pill { icon: 0xf0467; hint: "Turn, R"; onClicked: fix.rotate(1) }
                    Repeater { model: [["Free", 0], ["Square", 1], ["4:3", 4 / 3], ["16:9", 16 / 9]]; Pill { required property var modelData; text: modelData[0]; onClicked: modelData[1] ? fix.shape(modelData[1]) : crop.r = Qt.rect(0, 0, 1, 1) } }
                    Pill { text: "Hold to see before"; quiet: true; enabled: fix.changed; onHeldChanged: fix.hold = held }
                }
                Row { anchors { right: parent.right; rightMargin: 16 } y: 72; spacing: 6; Pill { quiet: true; text: "Cancel"; onClicked: { fix.end(); win.focus(); } } Pill { strong: fix.changed; enabled: fix.changed && !fix.busy; text: fix.busy ? "One moment" : "Keep as a copy"; onClicked: { fix.keep(); win.focus(); } } }
            }
        }
    }
}
