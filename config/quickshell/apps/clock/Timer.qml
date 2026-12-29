import Quickshell
import Quickshell.Io
import QtQuick
import qs.kit
import "../kit/sums.js" as Sums

// The timer is a candle: pull it taller for more time. It is the same timer as the one next to the clock on the bar.
Item {
    id: page
    property var win
    readonly property var keys: [["Space", counting ? "Blow it out" : "Light it"], ["Up  Down", counting || paused ? "A minute more" : "Longer or shorter"], ["Numbers", "Type a time: 45, 1h30, 90s"]]
    property var t: ({ endsAt: 0, remaining: 0, total: 0 })
    property double now: Date.now()
    property real wish: 25                      // minutes, before it is lit
    property string typed: ""
    readonly property bool counting: t.endsAt > now
    readonly property bool paused: !counting && t.total > 0 && t.remaining > 0
    readonly property real rest: counting ? (t.endsAt - now) / 60000 : paused ? t.remaining / 60000 : wish      // minutes
    property bool wasCounting: false
    onCountingChanged: { if (counting) flame.to = 1; else flame.to = 0; flame.restart(); if (!counting && wasCounting) { puff.restart(); if (t.total === 0 || t.endsAt <= Date.now()) wish = last; } wasCounting = counting; }
    property real last: 25
    FileView {
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/clock-timer.json"; watchChanges: true; blockLoading: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { try { page.now = Date.now(); page.t = JSON.parse(text()); if (page.t.total) page.last = page.t.total / 60000; } catch (e) { } }
    }
    Timer { interval: 200; repeat: true; running: true; onTriggered: page.now = Date.now() }
    function ask(...what) { Kit.run(["sh", "-c", 'ui="$HOME/.config/quickshell/clock/shell.qml"; qs -p "$ui" ipc call clock "$@" >/dev/null 2>&1 || { [ "$1" = timer ] && CLOCK_TIMER=$2 QS_DISABLE_CRASH_HANDLER=1 exec qs -n -p "$ui"; }', "sh", ...what.map(String)]); }
    function light() { if (counting || paused) ask("pause"); else if (wish * 60 >= 1) { last = wish; ask("timer", wish); } typed = ""; }
    function stop() { ask("stop"); wish = last; }
    function key(event) {
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier)) return;
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) light();
        else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) { let d = event.key === Qt.Key_Up ? 1 : -1; if (counting || paused) { if (d > 0) ask("add", 1); } else wish = Math.max(1, Math.round(wish) + d * (wish >= 60 ? 5 : 1)); }
        else if (!counting && !paused && (event.key === Qt.Key_Backspace || /^[\ddhms :.]$/.test(event.text))) { typed = event.key === Qt.Key_Backspace ? typed.slice(0, -1) : (typed + event.text).slice(-14); let m = parse(typed); if (m > 0) wish = m; }
        else return;
        event.accepted = true;
    }
    function parse(s) { s = s.trim(); if (/^\d+$/.test(s)) return +s; let c = s.match(/^(\d+)[:.](\d{1,2})(?:[:.](\d{1,2}))?$/); if (c) return c[3] ? +c[1] * 60 + +c[2] + +c[3] / 60 : +c[1] + +c[2] / 60; let m = 0; for (let p of s.matchAll(/(\d+)\s*([dhms])/g)) m += +p[1] * ({ d: 1440, h: 60, m: 1, s: 1 / 60 })[p[2]]; return m; }

    // Short times need room to be seen, long ones must still fit
    readonly property real most: candle.height - 52 - 176
    function tall(m) { return 14 + (most - 14) * Math.min(1, Math.sqrt(Math.max(0, m) / 120)); }
    function minutes(h) { let m = Math.pow(Math.max(0, Math.min(1, (h - 14) / (most - 14))), 2) * 120; return Math.max(1, m > 60 ? Math.round(m / 5) * 5 : Math.round(m)); }

    MouseArea { anchors.fill: parent; onPressed: page.win.focus() }
    ShaderEffect {
        id: candle
        anchors { fill: parent; topMargin: -58 }
        property real mid: 0.27
        property vector2d size: Qt.vector2d(width, height)
        property real time: 0
        property real tall: page.tall(page.rest)
        property real lit: 0
        property real smoke: 0
        property real sway: 0
        property color wax: Kit.accent
        property color warm: "#ffae5a"
        fragmentShader: Qt.resolvedUrl("candle.frag.qsb")
        Behavior on tall { enabled: !pull.pressed; NumberAnimation { duration: 420; easing { type: Easing.OutBack; overshoot: 0.8 } } }
        NumberAnimation { id: flame; target: candle; property: "lit"; duration: candle.lit < 0.5 ? 520 : 200; easing.type: Easing.OutCubic }
        SequentialAnimation { id: puff; NumberAnimation { target: candle; property: "smoke"; to: 1; duration: 260 } NumberAnimation { target: candle; property: "smoke"; to: 0; duration: 4200; easing.type: Easing.InQuad } }
        Timer { interval: 33; repeat: true; running: (candle.lit > 0 || candle.smoke > 0) && candle.Window.active; onTriggered: candle.time += 0.033 }
        Behavior on sway { SpringAnimation { spring: 2.4; damping: 0.16 } }
        // Hold the candle and pull it; click it to light it or blow it out
        MouseArea {
            id: pull
            x: candle.width * candle.mid - width / 2
            width: 170; height: parent.height
            hoverEnabled: true
            readonly property real tip: candle.height - 52 - candle.tall
            readonly property bool near: containsMouse && mouseY > tip - 90
            cursorShape: !near ? Qt.ArrowCursor : page.counting || page.paused ? Qt.PointingHandCursor : Qt.SizeVerCursor
            property real from; property real was; property bool moved: false; property real px
            onPressed: mouse => { page.win.focus(); if (!near) { mouse.accepted = false; return; } from = mouse.y; was = candle.tall; moved = false; px = mouse.x; }
            onPositionChanged: mouse => { candle.sway = Math.max(-1, Math.min(1, (mouse.x - px) / 14)); px = mouse.x; settle.restart(); if (!pressed || page.counting || page.paused) return; if (Math.abs(mouse.y - from) > 4) moved = true; if (moved) { page.typed = ""; let to = was + from - mouse.y; more = to > page.most + 4; if (!more) page.wish = page.minutes(to); } }
            onReleased: { more = false; if (!moved) page.light(); }
            // Held at the top it keeps growing: there is no longest time
            property bool more: false
            Timer { interval: 90; repeat: true; running: pull.pressed && pull.more; onTriggered: page.wish = Math.round((page.wish + Math.max(5, page.wish * 0.04)) / 5) * 5 }
            onWheel: wheel => { if (!page.counting && !page.paused) page.wish = Math.max(1, Math.round(page.wish) + (wheel.angleDelta.y > 0 ? 1 : -1) * (page.wish >= 60 ? 5 : 1)); }
            Timer { id: settle; interval: 60; onTriggered: candle.sway = 0 }
        }
        Rectangle { visible: !page.counting && !page.paused; x: candle.width * candle.mid - width / 2; y: pull.tip - 34 + bob; width: 34; height: 34; radius: 17; color: Qt.alpha(Kit.ink, pull.near ? 0.16 : 0.08); property real bob: 0; SequentialAnimation on bob { running: !page.counting && !page.paused && !pull.pressed && candle.Window.active; loops: Animation.Infinite; NumberAnimation { to: -5; duration: 900; easing.type: Easing.InOutSine } NumberAnimation { to: 0; duration: 900; easing.type: Easing.InOutSine } } Glyph { anchors.centerIn: parent; code: 0xf0e79; color: Kit.ink } }
    }

    Column {
        anchors { left: parent.left; leftMargin: parent.width * 0.54; right: parent.right; rightMargin: 40; verticalCenter: parent.verticalCenter; verticalCenterOffset: -20 }
        spacing: 6
        // Before it burns: any time you like, in hours, minutes and seconds
        Row {
            id: set
            visible: !page.counting && !page.paused; spacing: 0; topPadding: 16; bottomPadding: 14
            readonly property int all: Math.round(page.wish * 60)
            function put(h, m, s) { page.typed = ""; page.wish = Math.max(0, (h * 3600 + m * 60 + s) / 60); }
            component Unit: Column { property alias text: unit.text; default property alias inner: slot.data; Item { id: slot; width: childrenRect.width; height: childrenRect.height } Label { id: unit; anchors.horizontalCenter: parent.horizontalCenter; topPadding: 12; color: Kit.muted; font.pixelSize: 13 } }
            component Dots: Label { text: ":"; color: Kit.muted; font { pixelSize: 58; weight: Font.Medium } leftPadding: 7; rightPadding: 7 }
            Unit { text: hh.value === 1 ? "hour" : "hours"; Spin { id: hh; size: 62; most: -1; still: pull.pressed; next: mm; value: Math.floor(set.all / 3600); onPicked: v => set.put(v, mm.value, ss.value) } }
            Dots { }
            Unit { text: mm.value === 1 ? "minute" : "minutes"; Spin { id: mm; size: 62; still: pull.pressed; next: ss; value: Math.floor(set.all / 60) % 60; onPicked: v => set.put(hh.value, v, ss.value) } }
            Dots { }
            Unit { text: ss.value === 1 ? "second" : "seconds"; Spin { id: ss; size: 62; still: pull.pressed; value: set.all % 60; onPicked: v => set.put(hh.value, mm.value, v) } }
        }
        Rolling { visible: page.counting || page.paused; size: s >= 36000 && page.width < 800 ? 54 : 74; readonly property int s: Math.ceil(page.rest * 60 - 0.001); text: { let h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, two = x => String(x).padStart(2, "0"); return (h ? h + ":" + two(m) : m) + ":" + two(s % 60); } }
        Label {
            font.pixelSize: 15; color: Kit.muted
            text: { let end = new Date(page.now + page.rest * 60000); return page.paused ? "Blown out. Click it to go on" : (page.counting ? "Burns until " : "Would burn until ") + (page.rest > 1440 || end.getDate() !== new Date(page.now).getDate() ? end.toLocaleString(Qt.locale("en"), "ddd d MMMM") + ", " : "") + Qt.formatTime(end, "HH:mm"); }
        }
        Item { width: 1; height: 16 }
        Row {
            spacing: 8
            Pill { height: 42; implicitWidth: 128; strong: true; text: page.counting ? "Blow out" : page.paused ? "Light again" : "Light it"; icon: page.counting ? 0xf059d : 0xf0238; onClicked: { page.light(); page.win.focus(); } }
            Pill { height: 42; visible: page.counting || page.paused; text: "1 min more"; onClicked: page.ask("add", 1) }
            Pill { height: 42; visible: page.counting || page.paused; quiet: true; text: "Stop"; onClicked: page.stop() }
        }
        Item { width: 1; height: 14 }
        Flow {
            width: parent.width; spacing: 8
            opacity: page.counting || page.paused ? 0 : 1; visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
            Repeater { model: [1, 5, 10, 15, 25, 45, 60, 90, 120, 180]; Pill { required property int modelData; text: modelData < 60 ? modelData + " min" : modelData === 90 ? "1 h 30" : modelData / 60 + " h"; implicitWidth: 68; height: 36; color: page.wish === modelData ? Qt.alpha(Kit.accent, 0.25) : Qt.alpha(Kit.ink, 0.07); onClicked: { page.typed = ""; page.wish = modelData; page.win.focus(); } } }
        }
        Item { width: 1; height: 6 }
        Label { width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone; color: Kit.muted; text: page.counting || page.paused ? "You can close this window. The bar shows it too." : "Pull the candle as tall as you like, or click a number and type" }
    }
}
