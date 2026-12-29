//@ pragma AppId desktop-recorder
import Quickshell
import Quickshell.Io
import QtQuick
import QtMultimedia
import qs.kit
import "recorder"

// Recorder: every recording gets a face of its own, drawn by its sound. Turn it like a record to find a place.
ShellRoot {
    id: root
    property var list: []
    property int at: -1                         // -1: ready to record
    readonly property var it: list[at] ?? null
    property bool loaded: false
    readonly property bool taping: tape.running && !tape.ending
    property bool held: false
    property var levels: []
    property var gone: []
    // What it remembers beside the sounds: places you marked, and what you record
    Store { id: mind; name: "recorder"; first: ({ marks: {}, from: "mic" }) }
    readonly property var marks: it ? mind.value?.marks?.[it.path] ?? [] : taping || tape.ending ? fresh : []
    property var fresh: []
    readonly property bool computer: mind.value?.from === "computer"
    function keepMarks(path, l) { let m = Object.assign({}, mind.value?.marks); if (l.length) m[path] = l; else delete m[path]; mind.put(Object.assign({}, mind.value, { marks: m })); }
    function mark() {                           // a place to find again; the same place twice takes it away
        if (taping) { fresh = fresh.concat([levels.length * 40]); return Kit.say("Marked at " + clock(levels.length * 40)); }
        if (!it) return; let t = Math.round(player.place), near = marks.find(m => Math.abs(m - t) < 700); keepMarks(it.path, near !== undefined ? marks.filter(m => m !== near) : marks.concat([t]).sort((a, b) => a - b));
    }
    function jump(dir) { let t = player.place, l = dir > 0 ? marks.find(m => m > t + 300) : marks.slice().reverse().find(m => m < t - 1200); player.position = l ?? (dir > 0 ? t : 0); }
    property real speed: 1
    property bool round: false                  // again and again
    // Cutting: it starts at the first word and ends after the last one
    property bool cutting: false
    property real ca: 0
    property real cb: 1
    function cut() { if (!it) return; let l = it.shape, a = l.findIndex(v => v > 0.14), b = l.length - 1; while (b > 0 && l[b] <= 0.14) b--; ca = a < 0 ? 0 : Math.max(0, (a - 1) / l.length); cb = a < 0 ? 1 : Math.min(1, (b + 2) / l.length); if (cb - ca < 0.03) { ca = 0; cb = 1; } player.pause(); player.position = ca * player.duration; cutting = true; }
    Process { id: maker; property string then; property var also: []; stdout: SplitParser { onRead: l => { if (l.startsWith("kept ")) maker.then = l.slice(5); } } onExited: code => { if (code || !then) return Kit.say("That didn't work"); if (also.length) root.keepMarks(then, also); let what = command[2]; root.cutting = false; scan.then = then; scan.running = true; if (what !== "name") Kit.say(what === "cut" ? "Kept as a copy. The first one is untouched" : "Cleaned, as a copy. Listen to both"); } }
    function make(what, more, also) { if (maker.running || !it) return; maker.then = ""; maker.also = also ?? []; maker.command = ["python3", Kit.here + "recorder/recorder.py", what, it.path].concat(more ?? []); maker.running = true; }
    Process { id: scan; running: true; property string then: ""; command: ["python3", Kit.here + "recorder/recorder.py", "list"]; stdout: StdioCollector { onStreamFinished: { try { root.list = JSON.parse(text).filter(r => !root.gone.includes(r.path)); } catch (e) { } root.loaded = true; if (scan.then) { root.at = root.list.findIndex(r => r.path === scan.then); scan.then = ""; } } } }
    Process {
        id: tape
        property bool ending: false
        property string kept: ""
        stdinEnabled: true
        command: ["python3", Kit.here + "recorder/recorder.py", "record"].concat(root.computer ? ["computer"] : [])
        stdout: SplitParser { onRead: l => { if (l.startsWith("kept ")) tape.kept = l.slice(5); else { root.levels.push(+l); root.beat++; } } }
        onExited: { ending = false; stdinEnabled = true; if (kept) { if (root.fresh.length) root.keepMarks(kept, root.fresh); scan.then = kept; scan.running = true; } else if (!root.dropped) Kit.say(root.computer ? "Nothing recorded" : "Nothing recorded. Is there a microphone?"); root.dropped = false; }
    }
    property bool dropped: false
    property int beat: 0
    function start() { if (tape.running) return; player.stop(); at = -1; levels = []; fresh = []; beat = 0; held = false; tape.kept = ""; tape.running = true; }
    function stop() { if (!taping) return; tape.ending = true; tape.write("stop\n"); }
    function drop() { if (!taping) return; dropped = true; tape.ending = true; tape.write("drop\n"); Kit.say("Thrown away"); }
    function hold() { if (taping) { tape.write("pause\n"); held = !held; } }
    // Twenty seconds go around once; after that everything moves closer together
    readonly property var live: { beat; let n = 180, all = levels, total = Math.max(500, all.length), out = []; for (let i = 0; i < n; i++) { let a = Math.floor(i / n * total), b = Math.max(a + 1, Math.floor((i + 1) / n * total)), m = -1; for (let k = a; k < b && k < all.length; k++) m = Math.max(m, all[k]); out.push(m); } return out; }
    function clock(ms) { let s = Math.floor(ms / 1000), h = Math.floor(s / 3600), two = x => String(x).padStart(2, "0"); return (h ? h + ":" + two(Math.floor(s / 60) % 60) : Math.floor(s / 60)) + ":" + two(s % 60); }
    function when(t) { let d = new Date(t), n = new Date(), k = Math.round((new Date(n.getFullYear(), n.getMonth(), n.getDate()) - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 864e5); return (k === 0 ? "Today" : k === 1 ? "Yesterday" : Qt.locale("en").toString(d, "d MMMM")) + ", " + Qt.formatTime(d, "HH:mm"); }
    function pick(i, go) { if (taping) return; let r = list[i]; at = i; player.source = r ? "file://" + r.path.split("/").map(encodeURIComponent).join("/") : ""; if (go) player.play(); }
    function toggle() { if (player.playing) return player.pause(); if (cutting && (player.place < ca * player.duration - 50 || player.place >= cb * player.duration - 60)) player.position = ca * player.duration; else if (player.duration > 0 && player.place > player.duration - 60) player.position = 0; player.play(); }
    onAtChanged: { cutting = false; if (at < 0) player.stop(); else pick(at, false); }
    function faster() { let l = [1, 1.25, 1.5, 2, 0.75]; speed = l[(l.indexOf(speed) + 1) % l.length]; }
    function bin(i) {
        let r = list[i]; if (!r) return; player.stop(); player.source = "";
        gone = gone.concat([r.path]); list = list.filter(x => x !== r); at = -1; later.restart();
        Kit.say(r.name + " thrown away", () => { gone = gone.filter(p => p !== r.path); let l = root.list.slice(); l.splice(i, 0, r); root.list = l; });
    }
    Timer { id: later; interval: 7200; onTriggered: root.empty() }
    function empty() { if (gone.length) Kit.run(["gio", "trash", "--", ...gone]); gone = []; }
    MediaPlayer { id: player; audioOutput: AudioOutput {} playbackRate: root.speed; loops: root.round && !root.cutting ? MediaPlayer.Infinite : 1; property real place: position; onPositionChanged: { if (!disc.turning) place = position; if (root.cutting && playing && position >= root.cb * duration) { pause(); position = root.ca * duration; } } }

    Frame {
        id: win
        app: "recorder"; name: "Recorder"
        wide: 820; high: 640; least: Qt.size(600, 460)
        closing: () => { root.stop(); root.empty(); }
        head: [ Pill { visible: root.it !== null; text: "New recording"; icon: 0xf036c; hint: "R"; onClicked: { root.at = -1; win.focus(); } } ]
        keys: root.taping ? [["Space", "Stop, and keep it"], ["P", "Pause"], ["M", "Mark this place"], ["Escape", "Throw it away"]]
            : root.cutting ? [["Enter", "Keep the part as a copy"], ["Space", "Listen to it"], ["X", "Leave it whole"]]
            : root.it ? [["Space", "Play and pause"], ["Left  Right", "Five seconds"], ["M", "Mark this place"], [",  .", "Mark before, mark after"], ["X", "Cut out a part"], ["N", "A copy without noise"], ["S", "Faster or slower"], ["L", "Again and again"], ["Ctrl  C", "Copy the file"], ["Delete", "Throw it away"], ["R", "New recording"]]
            : [["Space", "Record"], ["Up  Down", "Open a recording"], ["Ctrl  F", "Find a recording"]]
        onKey: event => {
            let k = event.key;
            if (event.modifiers & Qt.ControlModifier) { if (k === Qt.Key_F && shelf.visible) { hunt.up = true; find.forceActiveFocus(); } else if (k === Qt.Key_C && root.it) copyIt.clicked(); else return; event.accepted = true; return; }
            if (root.cutting && (k === Qt.Key_Return || k === Qt.Key_Enter)) { if (!maker.running) keepIt.clicked(); }
            else if (k === Qt.Key_R && !root.taping) root.start();
            else if (k === Qt.Key_Space || k === Qt.Key_Return) { if (root.taping) root.stop(); else if (root.it) root.toggle(); else root.start(); }
            else if (k === Qt.Key_P && root.taping) root.hold();
            else if (k === Qt.Key_X && root.cutting) root.cutting = false;
            else if (k === Qt.Key_M && (root.taping || root.it)) root.mark();
            else if (k === Qt.Key_Escape && root.cutting) root.cutting = false;
            else if (k === Qt.Key_X && root.it) root.cut();
            else if (k === Qt.Key_S && root.it) root.faster();
            else if (k === Qt.Key_N && root.it) { if (!maker.running) cleanIt.clicked(); }
            else if (k === Qt.Key_L && root.it) root.round = !root.round;
            else if (root.it && (k === Qt.Key_Comma || k === Qt.Key_Period)) root.jump(k === Qt.Key_Period ? 1 : -1);
            else if (k === Qt.Key_Escape && root.taping) root.drop();
            else if (k === Qt.Key_Escape && root.it) root.at = -1;
            else if (root.it && (k === Qt.Key_Left || k === Qt.Key_Right)) player.position = Math.max(0, Math.min(player.duration, player.position + (k === Qt.Key_Right ? 5000 : -5000)));
            else if ((k === Qt.Key_Up || k === Qt.Key_Down) && root.list.length && !root.taping) root.at = Math.max(0, Math.min(root.list.length - 1, root.at + (k === Qt.Key_Down ? 1 : -1)));
            else if (k === Qt.Key_Delete && root.it) root.bin(root.at);
            else return;
            event.accepted = true;
        }
        Item {
            id: left
            width: root.list.length ? parent.width - 300 : parent.width; height: parent.height
            Behavior on width { enabled: root.loaded; NumberAnimation { duration: 420; easing.type: Easing.InOutCubic } }
            Item {
                id: disc
                property bool turning: false
                readonly property real level: root.taping && !root.held ? root.levels[root.levels.length - 1] ?? 0 : 0
                anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: resting ? Math.max(6, (parent.height - height - 110) / 2) : 6 }
                // Nothing open: the ring stands in the middle, as large as while you record
                readonly property bool resting: root.it === null && !root.taping && !tape.ending
                Behavior on anchors.topMargin { enabled: root.loaded; NumberAnimation { duration: 320; easing.type: Easing.InOutCubic } }
                width: Math.min(parent.width - 60, parent.height - 218); height: width
                // It breathes with your voice
                Rectangle { anchors.centerIn: parent; readonly property real r: disc.width * (0.44 + disc.level * 0.10); width: r; height: r; radius: r / 2; color: Qt.alpha(Kit.red, root.taping ? 0.13 : 0); Behavior on width { NumberAnimation { duration: 90 } } }
                Print { anchors.fill: parent; line: Math.max(2, disc.width / 125); shape: root.it ? root.it.shape : root.taping || tape.ending ? root.live : idle; from: root.cutting ? root.ca : 0; part: root.cutting ? root.cb : root.it ? (player.duration > 0 && (player.playing || player.place > 0) ? player.place / player.duration : 0) : root.taping || tape.ending ? 1 : 0; ink: root.it ? Kit.accent : Kit.red; rest: root.it ? Qt.alpha(Kit.ink, 0.32) : Qt.alpha(Kit.ink, 0.13)
                    readonly property var idle: Array.from({ length: 180 }, (_, i) => 0.12 + 0.1 * Math.sin(i * 0.21) * Math.sin(i * 0.052)) }
                MouseArea {
                    anchors.fill: parent; enabled: root.it !== null && !root.cutting; cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    property real last; property bool was: false
                    function angle(x, y) { return Math.atan2(y - height / 2, x - width / 2); }
                    onPressed: mouse => { win.focus(); let d = Math.hypot(mouse.x - width / 2, mouse.y - height / 2); if (d < width * 0.24 || d > width / 2) { mouse.accepted = false; return; } last = angle(mouse.x, mouse.y); was = player.playing; disc.turning = true; player.pause(); let p = ((last + Math.PI / 2) / (2 * Math.PI) + 1) % 1; player.place = p > 0.99 ? 0 : p * player.duration; }
                    onPositionChanged: mouse => { let a = angle(mouse.x, mouse.y), d = Math.atan2(Math.sin(a - last), Math.cos(a - last)); last = a; player.place = Math.max(0, Math.min(player.duration - 1, player.place + d / (2 * Math.PI) * player.duration)); }
                    onReleased: { player.position = player.place; disc.turning = false; if (was) player.play(); }
                }
                // The places you marked
                Repeater {
                    model: root.marks
                    Item {
                        id: flag
                        required property var modelData
                        readonly property real whole: root.it ? player.duration || root.it.ms : (root.beat, Math.max(500, root.levels.length) * 40)
                        readonly property real a: modelData / Math.max(1, whole) * Math.PI * 2 - Math.PI / 2
                        width: 22; height: 22; x: disc.width / 2 + Math.cos(a) * (disc.width / 2 + 3) - 11; y: disc.height / 2 + Math.sin(a) * (disc.width / 2 + 3) - 11; visible: !root.cutting
                        Rectangle { anchors.centerIn: parent; width: flagOver.containsMouse ? 15 : 10; height: width; radius: width / 2; color: Kit.strong; border { width: 2; color: Kit.panel } Behavior on width { NumberAnimation { duration: 180; easing { type: Easing.OutBack; overshoot: 2.5 } } } }
                        scale: 0; Component.onCompleted: scale = 1; Behavior on scale { NumberAnimation { duration: 260; easing { type: Easing.OutBack; overshoot: 2.5 } } }
                        Tap { id: flagOver; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: mouse => { win.focus(); if (!root.it) return; if (mouse.button === Qt.RightButton) root.keepMarks(root.it.path, root.marks.filter(m => m !== flag.modelData)); else player.position = flag.modelData; } }
                        Timer { interval: 380; running: flagOver.containsMouse; onTriggered: Kit.point(flag, root.clock(flag.modelData) + (root.it ? ", right-click removes it" : "")) }
                        Connections { target: flagOver; function onContainsMouseChanged() { if (!flagOver.containsMouse) Kit.unpoint(flag); } }
                        Component.onDestruction: Kit.unpoint(flag)
                    }
                }
                // Two handles for the part you keep
                Repeater {
                    model: root.cutting ? 2 : 0
                    Item {
                        id: grip
                        required property int index
                        readonly property real f: index ? root.cb : root.ca
                        readonly property real a: f * Math.PI * 2 - Math.PI / 2
                        width: 34; height: 34; x: disc.width / 2 + Math.cos(a) * disc.width * 0.45 - 17; y: disc.height / 2 + Math.sin(a) * disc.width * 0.45 - 17; z: 3
                        Rectangle { anchors.centerIn: parent; width: 5; height: disc.width * 0.17; radius: 2.5; color: Kit.strong; rotation: grip.a * 180 / Math.PI + 90 }
                        Rectangle { anchors.centerIn: parent; readonly property real t: grip.index ? -11 : 11; anchors.horizontalCenterOffset: Math.cos(grip.a) * disc.width * 0.075 - Math.sin(grip.a) * t; anchors.verticalCenterOffset: Math.sin(grip.a) * disc.width * 0.075 + Math.cos(grip.a) * t; width: gripOver.pressed ? 24 : 20; height: width; radius: width / 2; color: Kit.strong; border { width: 3; color: Kit.panel } Glyph { anchors.centerIn: parent; code: 0xf0190; color: Kit.bg; font.pixelSize: 12 } }
                        MouseArea {
                            id: gripOver
                            anchors { fill: parent; margins: -8 } cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor; preventStealing: true; property real last
                            function angle(m) { let p = mapToItem(disc, m.x, m.y); return Math.atan2(p.y - disc.height / 2, p.x - disc.width / 2); }
                            onPressed: mouse => { last = angle(mouse); player.pause(); }
                            onPositionChanged: mouse => { let a = angle(mouse), d = Math.atan2(Math.sin(a - last), Math.cos(a - last)) / (2 * Math.PI); last = a; if (grip.index) root.cb = Math.max(root.ca + 0.01, Math.min(1, root.cb + d)); else root.ca = Math.max(0, Math.min(root.cb - 0.01, root.ca + d)); }
                            onReleased: { player.position = grip.index ? Math.max(root.ca * player.duration, root.cb * player.duration - 2000) : root.ca * player.duration; player.play(); win.focus(); }
                        }
                    }
                }
                Rectangle {
                    id: middle
                    anchors.centerIn: parent; width: disc.width * 0.3; height: width; radius: width / 2
                    color: root.it ? Kit.accent : root.taping ? Qt.alpha(Kit.red, 0.22) : Kit.red
                    scale: button.pressed ? 0.93 : button.containsMouse ? 1.04 : 1
                    Behavior on scale { NumberAnimation { duration: 200; easing { type: Easing.OutBack; overshoot: 2 } } }
                    Behavior on color { ColorAnimation { duration: 220 } }
                    Rectangle { visible: root.taping; anchors.centerIn: parent; width: parent.width * 0.32; height: width; radius: 7; color: Kit.red }
                    Glyph { visible: !root.taping; anchors.centerIn: parent; code: root.it ? (player.playing ? 0xf03e4 : 0xf040a) : 0xf036c; color: Kit.bg; font.pixelSize: middle.width * 0.42 }
                    Tap { id: button; stop: true; onClicked: win.focus(); onGo: { if (root.taping) root.stop(); else if (root.it) root.toggle(); else root.start(); } }
                }
            }
            Column {
                anchors { horizontalCenter: parent.horizontalCenter; top: disc.bottom; topMargin: 12 } spacing: 2
                Rolling { anchors.horizontalCenter: parent.horizontalCenter; visible: root.taping || root.it !== null; size: 38; text: { root.beat; return root.taping ? root.clock(root.levels.length * 40) : root.it ? root.clock(player.playing || player.place > 0 ? player.place : root.it.ms) : ""; } }
                TextInput {
                    id: name
                    visible: root.it !== null && !root.taping
                    anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth + 4, left.width - 50); clip: true
                    text: root.it?.name ?? ""; color: Kit.strong; selectByMouse: true; selectionColor: Qt.alpha(Kit.accent, 0.4); font { family: "Outfit"; pixelSize: 18; weight: Font.Medium }
                    onEditingFinished: if (root.it && text.trim() && text !== root.it.name) { let m = root.marks; player.stop(); if (m.length) root.keepMarks(root.it.path, []); root.make("name", [text], m); }
                    Keys.onPressed: event => { if ([Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { win.focus(); event.accepted = true; } else if (event.key === Qt.Key_Escape) { text = root.it.name; win.focus(); event.accepted = true; } }
                    HoverHandler { cursorShape: Qt.IBeamCursor }
                }
                Label { anchors.horizontalCenter: parent.horizontalCenter; color: Kit.muted; font.pixelSize: 15; text: root.cutting ? "Keeps " + root.clock((root.cb - root.ca) * player.duration) + ", from " + root.clock(root.ca * player.duration) + " to " + root.clock(root.cb * player.duration) : root.taping ? (root.held ? "Paused" : "Recording. Click to keep it") : tape.ending ? "One moment" : root.it ? root.when(root.it.time) : root.computer ? "Click, and it records what plays" : "Click, or press Space, and talk" }
                Item { width: 1; height: 8 }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
                    Pill { visible: root.taping; text: root.held ? "Go on" : "Pause"; onClicked: { root.hold(); win.focus(); } }
                    Pill { visible: root.taping; quiet: true; text: "Throw away"; onClicked: { root.drop(); win.focus(); } }
                    Pill { visible: root.taping; text: "Mark"; icon: 0xf00c3; hint: "A place to find again, M"; onClicked: { root.mark(); win.focus(); } }
                    // Where the sound comes from
                    Tabs { visible: !root.taping && !tape.ending && root.it === null; names: ["Microphone", "Computer sound"]; at: root.computer ? 1 : 0; onPicked: i => { mind.put(Object.assign({}, mind.value, { from: i ? "computer" : "mic" })); win.focus(); } }
                    Pill { visible: root.cutting; id: keepIt; strong: true; hint: "Enter"; text: maker.running ? "One moment" : "Keep as a copy"; enabled: !maker.running; onClicked: { let a = root.ca * player.duration, b = root.cb * player.duration; root.make("cut", [String(Math.round(a)), String(Math.round(b))], root.marks.filter(m => m >= a && m <= b).map(m => Math.round(m - a))); win.focus(); } }
                    Pill { visible: root.cutting; quiet: true; text: "Cancel"; onClicked: { root.cutting = false; win.focus(); } }
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter; spacing: 4; visible: root.it !== null && !root.cutting
                    readonly property bool words: left.width > 470
                    Pill { quiet: root.speed === 1; text: root.speed + "×"; hint: "Speed, S"; onClicked: { root.faster(); win.focus(); } }
                    Pill { quiet: !root.round; color: root.round ? Qt.alpha(Kit.accent, 0.3) : Qt.alpha(ink, held ? 0.14 : 0); icon: 0xf0456; hint: root.round ? "Play it once, L" : "Again and again, L"; onClicked: { root.round = !root.round; win.focus(); } }
                    Pill { quiet: true; text: parent.words ? "Mark" : ""; icon: 0xf00c3; hint: "Mark this place, M"; onClicked: { root.mark(); win.focus(); } }
                    Pill { quiet: true; text: parent.words ? "Cut" : ""; icon: 0xf0190; hint: "Keep only a part, X"; onClicked: { root.cut(); win.focus(); } }
                    Pill { id: cleanIt; quiet: true; enabled: !maker.running; text: parent.words ? (maker.running && maker.command[2] === "clean" ? "Cleaning" : "Clean") : ""; icon: 0xf0068; hint: "A copy without noise, evenly loud, N"; onClicked: { root.make("clean", [], root.marks); win.focus(); } }
                    Pill { id: copyIt; quiet: true; icon: 0xf018f; hint: "Copy the file, Ctrl + C"; onClicked: { Kit.run(["sh", "-c", 'printf "%s\\r\\n" "$1" | wl-copy -t text/uri-list', "sh", "file://" + root.it.path.split("/").map(encodeURIComponent).join("/")]); Kit.say("Copied. Paste it in a folder or a chat"); win.focus(); } }
                    Pill { quiet: true; icon: 0xf024b; hint: "Show in Files"; onClicked: Kit.run(["dolphin", "--select", root.it.path]) }
                    Pill { quiet: true; icon: 0xf01b4; hint: "Throw away, Delete"; onClicked: { root.bin(root.at); win.focus(); } }
                }
            }
        }
        Item {
            id: hunt
            property bool up: find.text !== "" || find.activeFocus
            anchors { left: left.right; right: parent.right; rightMargin: 14 } visible: shelf.visible; height: 36
            Label { x: 12; height: 32; verticalAlignment: Text.AlignVCenter; visible: !hunt.up; color: Kit.muted; font.pixelSize: 13; text: { let ms = root.list.reduce((a, r) => a + r.ms, 0); return (root.list.length === 1 ? "1 recording" : root.list.length + " recordings") + ", " + (ms < 6e4 ? Math.round(ms / 1000) + " s" : ms < 36e5 ? Math.round(ms / 6e4) + " min" : (ms / 36e5).toFixed(1) + " h"); } }
            Pill { visible: !hunt.up && root.list.length > 3; anchors.right: parent.right; quiet: true; icon: 0xf0349; hint: "Find one, Ctrl + F"; activeFocusOnTab: false; onClicked: { hunt.up = true; find.forceActiveFocus(); } }
            Rectangle {
                visible: hunt.up; width: parent.width; height: 32; radius: 16; color: Qt.alpha(Kit.ink, 0.09); border { width: 1; color: find.activeFocus ? Qt.alpha(Kit.accent, 0.6) : "transparent" }
                TextInput { id: find; anchors { fill: parent; leftMargin: 15; rightMargin: 34 } verticalAlignment: TextInput.AlignVCenter; color: Kit.strong; clip: true; selectByMouse: true; font { family: "Outfit"; pixelSize: 13 } onActiveFocusChanged: if (!activeFocus) hunt.up = Qt.binding(() => find.text !== "" || find.activeFocus); Keys.onPressed: event => { if (event.key === Qt.Key_Escape) { text = ""; win.focus(); } else if ([Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { if (shelf.seen.length) root.pick(shelf.seen[0], true); win.focus(); } else return; event.accepted = true; } Label { visible: !find.text; anchors.verticalCenter: parent.verticalCenter; text: "Find a recording"; color: Kit.muted } }
                Pill { anchors { right: parent.right } quiet: true; icon: 0xf0156; activeFocusOnTab: false; onClicked: { find.text = ""; win.focus(); } }
            }
        }
        ListView {
            id: shelf
            anchors { left: left.right; right: parent.right; top: hunt.bottom; bottom: parent.bottom; rightMargin: 14; bottomMargin: 14 }
            visible: root.list.length > 0; opacity: root.taping ? 0.4 : 1; Behavior on opacity { NumberAnimation { duration: 200 } }
            clip: true; spacing: 4; boundsBehavior: Flickable.StopAtBounds; readonly property var seen: { let q = find.text.trim().toLowerCase(); return root.list.map((_, i) => i).filter(i => !q || root.list[i].name.toLowerCase().includes(q)); }
            model: seen.length; currentIndex: seen.indexOf(root.at)
            delegate: Rectangle {
                id: row
                required property int index
                readonly property int i: shelf.seen[index] ?? -1
                readonly property var r: root.list[i] ?? null
                readonly property bool on: root.at === i
                width: shelf.width; height: 76; radius: 16; color: on ? Qt.alpha(Kit.accent, 0.16) : Qt.alpha(Kit.ink, tap.containsMouse ? 0.05 : 0)
                Print { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 58; height: 58; hole: 0.3; line: 1.1; shape: row.r?.shape ?? []; part: row.on ? 1 : 0; rest: Qt.alpha(Kit.ink, 0.62) }
                Label { x: 82; y: 19; width: parent.width - 96; text: row.r?.name ?? ""; color: row.on ? Kit.strong : Kit.ink; font { pixelSize: 13; weight: Font.Medium } }
                Label { x: 82; y: 41; width: parent.width - 96; color: Kit.muted; font.pixelSize: 12; text: row.r ? root.clock(row.r.ms) + "    " + root.when(row.r.time) : "" }
                Tap { id: tap; onClicked: { if (row.on) root.toggle(); else root.pick(row.i, true); win.focus(); } }
            }
        }
    }
}
