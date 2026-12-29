import Quickshell
import Quickshell.Io
import QtQuick
import qs.kit

// The stopwatch draws a ring a minute; every lap stays behind as a ring of its own, like in a tree.
Item {
    id: page
    property var win
    readonly property var keys: [["Space", "Start and stop"], ["L", "Lap"], ["R", "Reset"]]
    property var s: ({ started: 0, gone: 0, laps: [] })       // started: when it began to run, 0 if it stands; gone: ms before that
    property double now: Date.now()
    readonly property bool going: s.started > 0
    readonly property double time: s.gone + (going ? Math.max(0, now - s.started) : 0)
    readonly property double lap: time - s.laps.reduce((a, b) => a + b, 0)
    readonly property double best: Math.min(...s.laps)
    readonly property double worst: Math.max(...s.laps)
    // Kept until the computer is off, so you can close the window
    FileView { id: file; path: Quickshell.env("XDG_RUNTIME_DIR") + "/desktop-stopwatch.json"; blockLoading: true; blockWrites: true; printErrors: false; onLoaded: { try { page.s = JSON.parse(text()); } catch (e) { } } }
    function put(v) { s = v; now = Date.now(); file.setText(JSON.stringify(v)); }
    Timer { interval: 33; repeat: true; running: page.going && page.Window.active; onTriggered: page.now = Date.now() }
    function start() { let t = Date.now(); if (going) put({ started: 0, gone: s.gone + t - s.started, laps: s.laps }); else put({ started: t, gone: s.gone, laps: s.laps }); }
    function mark() { if (!going) return; now = Date.now(); if (lap > 200) put({ started: s.started, gone: s.gone, laps: s.laps.concat([lap]) }); }
    function clear() { let old = s; if (!time) return; put({ started: 0, gone: 0, laps: [] }); Kit.say("Back to zero", () => put(old)); }
    function show(ms, fine) { let c = Math.floor(ms / 10), h = Math.floor(c / 360000), m = Math.floor(c / 6000) % 60, two = x => String(x).padStart(2, "0"); return (h ? h + ":" + two(m) : m) + ":" + two(Math.floor(c / 100) % 60) + (fine ? "." + two(c % 100) : ""); }
    function key(event) {
        if (event.modifiers & Qt.ControlModifier) return;
        if (event.key === Qt.Key_Space) start(); else if (event.key === Qt.Key_L || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) mark(); else if (event.key === Qt.Key_R || event.key === Qt.Key_Backspace) clear(); else return;
        event.accepted = true;
    }
    Item {
        id: dial
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom; bottomMargin: 84 }
        width: page.s.laps.length ? parent.width * 0.58 : parent.width
        Behavior on width { NumberAnimation { duration: 420; easing.type: Easing.InOutCubic } }
        readonly property real big: Math.min(width, height) - 30
        Canvas {
            id: rings
            anchors.centerIn: parent; width: dial.big; height: dial.big
            readonly property var again: [page.time, page.s, Kit.accent, Kit.ink, width]
            onAgainChanged: requestPaint()
            onPaint: {
                let c = getContext("2d"), m = width / 2, out = m - 6; c.reset(); c.lineCap = "round";
                let arc = (r, part, col, w) => { c.strokeStyle = col; c.lineWidth = w; c.beginPath(); c.arc(m, m, r, -Math.PI / 2, -Math.PI / 2 + Math.max(0.0001, Math.min(1, part)) * Math.PI * 2); c.stroke(); };
                c.strokeStyle = Qt.alpha(Kit.ink, 0.09); c.lineWidth = 6; c.beginPath(); c.arc(m, m, out, 0, 7); c.stroke();
                let part = page.time % 60000 / 60000;
                if (page.time) arc(out, part, Kit.accent, 6);
                // Laps grow inwards, the newest outside
                let laps = page.s.laps.slice(-9).reverse(), gap = Math.min(9, (out - 100) / 9);
                laps.forEach((l, i) => arc(out - 15 - i * gap, l / page.worst * 0.985, l === page.best && page.s.laps.length > 1 ? Kit.accent : Qt.alpha(Kit.ink, 0.34 - i * 0.022), 3.5));
                let a = part * Math.PI * 2 - Math.PI / 2;
                if (page.time) { c.fillStyle = Kit.strong; c.beginPath(); c.arc(m + Math.cos(a) * out, m + Math.sin(a) * out, 6, 0, 7); c.fill(); }
            }
        }
        Row {
            anchors.centerIn: parent
            Rolling { id: digits; size: Math.max(36, Math.min(64, dial.big * 0.155)); still: true; text: page.show(page.time) }
            Rolling { anchors.bottom: digits.bottom; anchors.bottomMargin: digits.size * 0.11; size: digits.size * 0.5; still: true; color: Kit.muted; text: "." + String(Math.floor(page.time / 10) % 100).padStart(2, "0") }
        }
        Tap { anchors.fill: rings; cursorShape: Qt.PointingHandCursor; onClicked: { page.start(); page.win.focus(); } }
    }
    ListView {
        id: list
        anchors { left: dial.right; right: parent.right; rightMargin: 34; top: parent.top; topMargin: 18; bottom: dial.bottom }
        visible: page.s.laps.length > 0; clip: true; boundsBehavior: Flickable.StopAtBounds
        model: page.s.laps.length
        delegate: Item {
            id: row
            required property int index
            readonly property int n: page.s.laps.length - 1 - index
            readonly property double ms: page.s.laps[n] ?? 0
            readonly property bool best: ms === page.best && page.s.laps.length > 1
            width: list.width; height: 44
            Rectangle { y: 38; height: 3; radius: 1.5; width: parent.width * row.ms / page.worst; color: row.best ? Kit.accent : Qt.alpha(Kit.ink, 0.16) }
            Label { y: 9; text: "Lap " + (row.n + 1); color: Kit.muted; font.pixelSize: 13 }
            Label { y: 9; x: 74; text: row.best ? "fastest" : row.ms === page.worst && page.s.laps.length > 2 ? "slowest" : ""; color: row.best ? Kit.accent : Kit.muted }
            Label { anchors.right: parent.right; y: 6; text: page.show(row.ms, true); color: Kit.strong; font { pixelSize: 18; weight: Font.Medium; features: { "tnum": 1 } } }
        }
        add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 240 } NumberAnimation { property: "x"; from: 24; to: 0; duration: 300; easing.type: Easing.OutCubic } }
        displaced: Transition { NumberAnimation { properties: "y"; duration: 260; easing.type: Easing.OutCubic } }
    }
    Row {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 26 }
        spacing: 10
        Pill { height: 42; implicitWidth: 110; enabled: page.going; text: "Lap"; onClicked: { page.mark(); page.win.focus(); } }
        Pill { height: 42; implicitWidth: 130; strong: true; text: page.going ? "Stop" : page.time ? "Go on" : "Start"; onClicked: { page.start(); page.win.focus(); } }
        Pill { height: 42; implicitWidth: 110; enabled: page.time > 0; text: "Reset"; onClicked: { page.clear(); page.win.focus(); } }
    }
}
