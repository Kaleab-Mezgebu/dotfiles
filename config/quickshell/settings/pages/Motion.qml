import QtQuick
import Quickshell
import qs
import "../parts"
// The window you see is moved by the same spring as the real ones, only slower, so you can see it.
Column {
    id: page
    width: parent?.width ?? 0
    spacing: 18
    readonly property real speed: App.value("motion.speed") ?? 1
    readonly property real bend: App.value("motion.bend") ?? 1
    readonly property bool on: App.value("animations.enabled") ?? true
    readonly property var feels: [["calm", "Calm"], ["silk", "Silk"], ["quick", "Quick"], ["still", "Still"]]
    readonly property var sets: ({ calm: [true, 0.6, 0.6, false, false], silk: [true, 1, 1, true, true], quick: [true, 1.45, 0.7, false, true], still: [false, 1, 1, true, true] })
    readonly property var keys: ["animations.enabled", "motion.speed", "motion.bend", "motion.light", "motion.swoop"]
    readonly property string feel: !on ? "still" : Object.keys(sets).find(f => sets[f].every((v, i) => App.same(App.value(keys[i]), v))) ?? ""

    Card {
        id: stage
        width: parent.width; height: 236
        clip: true
        Canvas {
            id: cloth
            anchors.fill: parent
            property real time: 0
            readonly property real slow: 9
            readonly property bool live: stage.Window.active && page.on
            FrameAnimation { running: cloth.live; onTriggered: { cloth.time += Math.min(frameTime, 0.05); cloth.requestPaint(); } }
            onLiveChanged: requestPaint()
            Connections { target: App; function onAccentChanged() { cloth.requestPaint(); } function onChosenChanged() { cloth.requestPaint(); } }
            // Where a spring is after t seconds, from 0 to 1, and how fast it goes
            function spring(t, k, c) {
                if (t <= 0) return [0, 0];
                let w = Math.sqrt(k), z = Math.min(0.999, c / (2 * w)), d = w * Math.sqrt(1 - z * z), e = Math.exp(-z * w * t);
                return [1 - e * (Math.cos(d * t) + z * w / d * Math.sin(d * t)), e * w * w / d * Math.sin(d * t) / w];
            }
            onPaint: {
                let g = getContext("2d");
                g.clearRect(0, 0, width, height);
                let W = 178, H = 112, y = 40, left = 46, right = width - left - W, cycle = 2.3;
                let turn = Math.floor(time / cycle), t = time - turn * cycle, there = turn % 2 === 0;
                let k = 1100 * page.speed * page.speed, c = 66 * page.speed;
                let draw = (ago, strength, solid) => {
                    let [p, v] = page.on ? spring((t - 0.25 - ago) / slow, k, c) : [t > 0.25 ? 1 : 0, 0];
                    if (solid < 1 && (p <= 0.001 || p > 0.985)) return;
                    let x = there ? left + (right - left) * p : right - (right - left) * p, way = there ? 1 : -1;
                    let b = -way * v * page.bend * 120;             // the cloth trails behind
                    let r = App.value("decoration.rounding") ?? 0;
                    g.beginPath();
                    g.moveTo(x + r + b * 0.35, y);
                    g.quadraticCurveTo(x + W / 2 + b * 0.2, y + b * 0.12, x + W - r + b * 0.35, y);
                    g.quadraticCurveTo(x + W + b * 0.35, y, x + W + b * 0.3, y + r);
                    g.bezierCurveTo(x + W - b * 0.3, y + H * 0.35, x + W - b * 0.3, y + H * 0.65, x + W + b * 0.3, y + H - r);
                    g.quadraticCurveTo(x + W + b * 0.35, y + H, x + W - r + b * 0.35, y + H);
                    g.quadraticCurveTo(x + W / 2 + b * 0.2, y + H - b * 0.12, x + r + b * 0.35, y + H);
                    g.quadraticCurveTo(x + b * 0.35, y + H, x + b * 0.3, y + H - r);
                    g.bezierCurveTo(x - b * 0.3, y + H * 0.65, x - b * 0.3, y + H * 0.35, x + b * 0.3, y + r);
                    g.quadraticCurveTo(x + b * 0.35, y, x + r + b * 0.35, y);
                    g.closePath();
                    if (solid === 1) {
                        g.fillStyle = Qt.tint(App.bg, Qt.alpha(App.accent, 0.13));
                        g.fill();
                        let glow = App.value("motion.light") && page.on ? Math.max(0, 1 - (t - 0.25) / 1.1) * (t > 0.25 ? 1 : 0) : 0;
                        if (glow > 0.02) { g.lineWidth = 9; g.strokeStyle = Qt.alpha(App.accent, 0.16 * glow); g.stroke(); g.lineWidth = 4; g.strokeStyle = Qt.alpha(App.accent, 0.3 * glow); g.stroke(); }
                        g.save(); g.clip();
                        for (let i = 0; i < 5; i++) { g.fillStyle = Qt.alpha(App.ink, 0.13); g.fillRect(x + 18 + b * (0.3 - 0.55 * Math.sin(Math.PI * (i + 1.4) / 6.4)), y + 20 + i * 16, [96, 132, 76, 118, 58][i], 6); }
                        g.restore();
                    }
                    g.lineWidth = solid === 1 ? 1.5 : 1;
                    g.strokeStyle = Qt.alpha(App.accent, strength);
                    g.stroke();
                };
                // Where it was a moment ago
                if (page.on) for (let i = 7; i > 0; i--) draw(i * 0.075, 0.34 * (1 - i / 8), 0);
                draw(0, 0.95, 1);
            }
        }
        Label { x: 18; anchors { bottom: parent.bottom; bottomMargin: 18 } text: page.on ? "Slowed down " + cloth.slow + " times" : "Everything appears at once"; color: App.muted; font.pixelSize: 11 }
        Row {
            anchors { right: parent.right; bottom: parent.bottom; margins: 12 }
            spacing: 8
            Choice { options: page.feels; value: page.feel; onPicked: f => { let c = {}; page.keys.forEach((k, i) => c[k] = page.sets[f][i]); App.setAll(c); } }
            Pill { text: "Try it for real"; strong: true; enabled: !show.running; onClicked: { demo.visible = true; show.restart(); } }
        }
    }
    Group { page: "motion"; name: "" }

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
