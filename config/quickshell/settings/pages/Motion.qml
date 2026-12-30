import QtQuick
import Quickshell
import qs
import "../parts"
import "../cloth.js" as Cloth
// The window you see is bent by the same sums as the real ones, only slower, so you can see it. You can also grab it.
Item {
    id: page
    width: parent?.width ?? 0
    height: stage.tall + 18 + rows.height
    readonly property real speed: App.value("motion.speed") ?? 1
    readonly property real bend: App.value("motion.bend") ?? 1
    readonly property bool on: App.value("animations.enabled") ?? true
    readonly property bool crease: !!App.value("motion.crease")
    readonly property var mix: Cloth.mix(speed, bend, App.value("motion.swing") ?? 0, App.value("motion.weight") ?? 1)
    readonly property var feels: [["calm", "Calm"], ["silk", "Silk"], ["quick", "Quick"]]
    readonly property var sets: ({ calm: [true, 0.6, 0.6, false, false], silk: [true, 1, 1, true, true], quick: [true, 1.45, 0.7, false, true] })
    readonly property var keys: ["animations.enabled", "motion.speed", "motion.bend", "motion.light", "motion.swoop"]
    readonly property string feel: !on ? "" : Object.keys(sets).find(f => sets[f].every((v, i) => App.same(App.value(keys[i]), v))) ?? ""

    // The preview stays in view while you scroll, a little smaller
    Card {
        id: stage
        readonly property real tall: 236
        y: App.scrolled
        width: parent.width; height: Math.max(176, tall - App.scrolled)
        clip: true
        Component.onCompleted: App.covered = Qt.binding(() => stage.height + 10)
        Component.onDestruction: App.covered = 0
        Canvas {
            id: cloth
            anchors.fill: parent
            readonly property int slow: 5
            readonly property bool live: stage.Window.active && page.on
            readonly property real room: height - 42            // above the buttons
            readonly property real zoom: Math.max(20, room) * 0.67 / 420      // it stands for a window of 640 x 420
            readonly property real reach: Math.min(1000, width / zoom - 640 - 200)
            readonly property real startX: (width / zoom - 640 - reach) / 2
            readonly property real startY: (room / zoom - 420) / 2
            function home(side) { return [startX + side * reach, startY, 640, 420]; }

            property var sheet: Cloth.sheet(9)
            property var from: home(0)          // where it sets off, and where it goes
            property var goal: home(0)
            property var box: home(0)
            property var fabric: page.mix.silk
            property var pace: [2000, 88]       // the springs in motion.lua that open and move windows
            property int side: 0
            property string act: "rest"         // open, fly, drop, close or rest
            property real time: 0               // since this act began, in the window's own seconds
            property real quiet: 0              // how long it has been still, in yours
            property real light: 0
            property var trail: []
            property var grab: null             // held: [where on the window, from 0 to 1]
            property var held: [0, 0]           // where it was held last
            property point finger

            function begin(what) {
                act = what; time = 0; quiet = 0; trail = [];
                if (what === "open") { from = [goal[0] + 256, goal[1] + 168, 128, 84]; box = from; sheet = Cloth.sheet(page.crease ? 3 : 9); fabric = page.mix.silk; pace = [2000, 88]; light = 1; }
                else if (what === "fly") { from = box; side = 1 - side; goal = home(side); fabric = page.mix.gust; pace = [1100, 66]; light = 1; }
                else if (what === "drop") { from = goal = box; fabric = page.mix.silk; }
            }
            function stand() { goal = from = box = home(side); act = "rest"; trail = []; light = 0; grab = null; sheet = Cloth.sheet(page.crease ? 3 : 9); requestPaint(); }
            function next() { if (act === "open" || act === "drop") begin("fly"); else if (act === "fly") begin("close"); else begin("open"); }
            // A new choice shows at once, not at the end of the old swing
            function changed() {
                if (!live) return stand();
                if (sheet.n !== (page.crease ? 3 : 9)) sheet = Cloth.sheet(page.crease ? 3 : 9);
                if (grab) fabric = page.mix.silk;
                else if (time > 0.25 || act === "rest") { goal = home(side); begin("open"); }      // opening shows the fabric best
                else fabric = act === "fly" ? page.mix.gust : page.mix.silk;
            }
            Connections { target: page; function onMixChanged() { cloth.changed(); } function onCreaseChanged() { cloth.changed(); } }
            onLiveChanged: live ? begin("open") : stand()
            onStartXChanged: settle()
            onStartYChanged: settle()
            // Another size of the stage: carry on from the same moment
            function settle() {
                if (grab || !box) return;
                let was = goal, now = home(side), move = b => b.map((v, i) => i < 2 ? v + now[i] - was[i] : v);
                goal = now; from = move(from); box = move(box);
                requestPaint();
            }

            FrameAnimation {
                running: cloth.live
                onTriggered: { cloth.advance(Math.min(frameTime, 0.05)); if (cloth.quiet < 0.15 || cloth.light > 0) cloth.requestPaint(); }       // nothing to draw while it is still
            }
            function advance(yours) {
                let t = grab || act === "drop" ? yours : yours / slow, was = box, hold = null;
                time += t;
                if (act === "drop") {
                    // Caught while it was still opening: it goes on growing around the finger. Only the hand bends it, not the growing
                    let grow = 1 - Math.exp(-14 * yours), w = 640 - box[2] < 1 ? 640 : box[2] + (640 - box[2]) * grow, h = w * 420 / 640;
                    let x = grab ? finger.x / zoom : box[0] + held[0] * box[2], y = grab ? finger.y / zoom : box[1] + held[1] * box[3];
                    was = [was[0] + held[0] * (was[2] - w), was[1] + held[1] * (was[3] - h), w, h];
                    box = [x - held[0] * w, y - held[1] * h, w, h];
                    hold = grab;
                } else if (act === "close") {
                    let p = Math.min(1, time * page.speed / 0.19), k = 1 - 0.7 * p * p;
                    box = [goal[0] + 320 * (1 - k), goal[1] + 210 * (1 - k), 640 * k, 420 * k];
                } else if (act === "open" || act === "fly") {
                    let p = 1 - Cloth.spring(pace[0] * page.speed * page.speed, pace[1] * page.speed, time)[0];
                    box = from.map((v, i) => v + (goal[i] - v) * p);
                }
                Cloth.push(sheet, was, box, fabric.intensity, hold);
                let far = Cloth.swing(sheet, fabric.k, fabric.c, t);
                light = Math.max(0, light - yours / 1.1);
                if (act === "close") { if (time * page.speed > 0.19) quiet += yours; if (quiet > 0.35) { goal = home(side); next(); } return; }
                quiet = !grab && far < 2.5 && time > 0.12 ? quiet + yours : 0;
                if (quiet > (act === "drop" ? 0.9 : 0.55)) next();
            }

            Connections { target: App; function onAccentChanged() { cloth.requestPaint(); } function onChosenChanged() { cloth.requestPaint(); } }
            // Around the window, as points on the screen
            function outline() {
                let n = page.crease ? 2 : 8, all = [], r = Math.min(0.2, (App.value("decoration.rounding") ?? 0) / zoom / box[2]), q = r * box[2] / box[3];
                let add = (u, v) => { let p = Cloth.at(sheet, box, u, v); all.push([p[0] * zoom, p[1] * zoom]); };
                let sides = [[r, 0, 1 - r, 0], [1, q, 1, 1 - q], [1 - r, 1, r, 1], [0, 1 - q, 0, q]];
                let corners = [[1 - r, q, -90], [1 - r, 1 - q, 0], [r, 1 - q, 90], [r, q, 180]];
                sides.forEach((s, i) => {
                    for (let k = 0; k <= n; k++) add(s[0] + (s[2] - s[0]) * k / n, s[1] + (s[3] - s[1]) * k / n);
                    if (r > 0) for (let k = 1; k < 5; k++) { let a = (corners[i][2] + 18 * k) * Math.PI / 180; add(corners[i][0] + r * Math.cos(a), corners[i][1] + q * Math.sin(a)); }
                });
                return all;
            }
            function draw(g, points) { g.beginPath(); points.forEach((p, i) => i ? g.lineTo(p[0], p[1]) : g.moveTo(p[0], p[1])); g.closePath(); }
            onPaint: {
                let g = getContext("2d");
                g.clearRect(0, 0, width, height);
                g.lineJoin = "round";
                let here = 1;
                if (act === "open") here = Math.min(1, time * page.speed / 0.05);
                else if (act === "close") here = Math.max(0, 1 - time * page.speed / 0.19);
                if (here <= 0) return;
                let now = outline();
                // Where it was a moment ago
                if (act === "fly") {
                    trail.forEach((p, i) => { draw(g, p); g.lineWidth = 1; g.strokeStyle = Qt.alpha(App.accent, 0.3 * (i + 1) / trail.length); g.stroke(); });
                    let last = trail[trail.length - 1];
                    if (!last || Math.hypot(last[0][0] - now[0][0], last[0][1] - now[0][1]) > 14) trail.push(now);
                    else if (trail.length && time > 0.1) trail.shift();
                    if (trail.length > 7) trail.shift();
                }
                g.globalAlpha = here;
                draw(g, now);
                g.fillStyle = Qt.tint(App.bg, Qt.alpha(App.accent, 0.13));
                g.fill();
                let glow = App.value("motion.light") && page.on ? light : 0;
                if (glow > 0.02) { g.lineWidth = 9; g.strokeStyle = Qt.alpha(App.accent, 0.16 * glow); g.stroke(); g.lineWidth = 4; g.strokeStyle = Qt.alpha(App.accent, 0.3 * glow); g.stroke(); }
                g.lineWidth = 1.5; g.strokeStyle = Qt.alpha(App.accent, 0.95); g.stroke();
                // A few lines of text, bent along with it
                g.lineCap = "round"; g.lineWidth = Math.max(1, 17 * zoom * box[2] / 640); g.strokeStyle = Qt.alpha(App.ink, 0.15);
                [0.54, 0.74, 0.43, 0.66, 0.33].forEach((long, i) => {
                    g.beginPath();
                    for (let k = 0; k <= 8; k++) { let p = Cloth.at(sheet, box, 0.11 + long * k / 8, 0.2 + i * 0.15); if (k) g.lineTo(p[0] * zoom, p[1] * zoom); else g.moveTo(p[0] * zoom, p[1] * zoom); }
                    g.stroke();
                });
                g.globalAlpha = 1;
            }
            MouseArea {
                id: hand
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                enabled: cloth.live
                function over(x, y) { let b = cloth.box, u = (x / cloth.zoom - b[0]) / b[2], v = (y / cloth.zoom - b[1]) / b[3]; return cloth.act !== "close" && u >= 0 && u <= 1 && v >= 0 && v <= 1 ? [u, v] : null; }
                cursorShape: cloth.grab ? Qt.ClosedHandCursor : containsMouse && (cloth.time, over(mouseX, mouseY)) ? Qt.OpenHandCursor : Qt.ArrowCursor
                onPressed: mouse => { let g = over(mouse.x, mouse.y); if (!g) { mouse.accepted = false; return; } cloth.begin("drop"); cloth.finger = Qt.point(mouse.x, mouse.y); cloth.held = g; cloth.grab = g; }
                onPositionChanged: mouse => { if (cloth.grab) cloth.finger = Qt.point(mouse.x, mouse.y); }
                onReleased: letGo()
                onCanceled: letGo()
                function letGo() { if (cloth.grab) { cloth.grab = null; cloth.begin("drop"); } }
            }
        }
        Label { x: 18; width: buttons.x - 30; anchors { bottom: parent.bottom; bottomMargin: 18 } text: !page.on ? "Everything appears at once" : cloth.grab || cloth.act === "drop" ? "At its real speed" : (stage.width > 560 ? "Slowed down " + cloth.slow + " times. " : "") + "Grab it and shake it"; color: App.muted; font.pixelSize: 12 }
        Row {
            id: buttons
            anchors { right: parent.right; bottom: parent.bottom; margins: 12 }
            spacing: 8
            Choice { options: page.feels; value: page.feel; onPicked: f => { let c = {}; page.keys.forEach((k, i) => c[k] = page.sets[f][i]); App.setAll(c); } }
            Pill { text: "Try it for real"; strong: true; enabled: !show.running; onClicked: { demo.visible = true; show.restart(); } }
        }
    }
    Item {
        y: stage.y + stage.height + 8
        width: parent.width; height: Math.max(0, page.height - y)
        clip: true
        Column {
            id: rows
            y: stage.tall + 18 - parent.y
            width: parent.width
            spacing: 18
            Group { page: "motion"; name: "" }
            Column {
                width: parent.width
                spacing: 7
                Label { x: 4; text: "How it bends"; color: App.muted; font { pixelSize: 12; weight: Font.Medium } }
                Fabrics { enabled: page.on && page.bend > 0 }
                Item { width: 1; height: 1 }
                Group { page: "motion"; name: "bends"; title: "" }
            }
            Group { page: "motion"; name: "Extras" }
        }
    }

    // A real window that comes and goes twice
    FloatingWindow {
        id: demo
        visible: false
        title: "Settings: motion"
        implicitWidth: 420; implicitHeight: 270
        color: App.bg
        Column {
            anchors.centerIn: parent
            spacing: 6
            Glyph { anchors.horizontalCenter: parent.horizontalCenter; code: 0xf059d; color: App.accent; font.pixelSize: 38 }
            Label { anchors.horizontalCenter: parent.horizontalCenter; text: "This is how windows open"; font { pixelSize: 15; weight: Font.DemiBold } }
        }
    }
    SequentialAnimation {
        id: show
        PauseAnimation { duration: 1100 }
        PropertyAction { target: demo; property: "visible"; value: false }
        PauseAnimation { duration: 500 }
        PropertyAction { target: demo; property: "visible"; value: true }
        PauseAnimation { duration: 1100 }
        PropertyAction { target: demo; property: "visible"; value: false }
        PauseAnimation { duration: 300 }
    }
}
