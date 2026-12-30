import QtQuick
import qs
import "../cloth.js" as Cloth
// What windows are made of. The line on each is how a window swings, over one second; point at it to see it happen.
FocusScope {
    id: fabrics
    readonly property var keys: ["motion.swing", "motion.weight", "motion.crease"]
    readonly property int now: Cloth.fabrics.findIndex(f => f[1].every((v, i) => App.same(App.value(keys[i]), v)))
    function pick(i) {
        let mix = Cloth.fabrics[i]?.[1], c = {};
        if (!mix) return;
        keys.forEach((k, n) => c[k] = mix[n]);
        App.setAll(c);
        tiles.itemAt(i).play();
    }
    width: parent?.width ?? 0
    implicitHeight: 88
    activeFocusOnTab: enabled
    onActiveFocusChanged: if (activeFocus) App.wantedItem(fabrics)
    Keys.onPressed: event => {
        let by = { [Qt.Key_Left]: -1, [Qt.Key_Right]: 1 }[event.key];
        if (by) pick(now < 0 ? 0 : now + by);
        else if (event.key === Qt.Key_Backspace) App.reset(keys);
        else return;
        event.accepted = true;
    }
    Connections {
        target: App
        function onWantedChanged() { if (App.wanted === "How it bends") { App.wantedItem(fabrics); App.wanted = ""; if (fabrics.now >= 0) tiles.itemAt(fabrics.now).play(); } }
    }
    opacity: enabled ? 1 : 0.38
    Behavior on opacity { NumberAnimation { duration: 160 } }

    Row {
        id: row
        anchors.fill: parent
        spacing: 8
        Repeater {
            id: tiles
            model: Cloth.fabrics
            Rectangle {
                id: tile
                required property var modelData
                required property int index
                readonly property bool now: index === fabrics.now
                readonly property color ink: now ? App.accent : tap.containsMouse ? App.ink : App.muted
                property real drawn: 1      // how much of the line is there
                function play() { run.restart(); }
                width: (row.width - row.spacing * (tiles.count - 1)) / tiles.count; height: parent.height; radius: 14
                color: now ? Qt.alpha(App.accent, 0.12) : Qt.alpha(App.ink, tap.containsMouse ? 0.09 : 0.05)
                readonly property bool here: fabrics.activeFocus && (now || fabrics.now < 0 && index === 0)     // where the arrow keys start
                border { width: here ? 2 : now ? 1.5 : 1; color: here ? App.accent : now ? Qt.alpha(App.accent, 0.6) : App.hairline }
                Behavior on color { ColorAnimation { duration: 160 } }
                Behavior on border.color { ColorAnimation { duration: 160 } }
                NumberAnimation { id: run; target: tile; property: "drawn"; from: 0; to: 1; duration: 1000 }        // in real time
                onDrawnChanged: line.requestPaint()
                onInkChanged: line.requestPaint()
                Canvas {
                    id: line
                    x: 12; y: 12; width: parent.width - 24; height: 40
                    readonly property var path: Cloth.trace(tile.modelData[1], tile.modelData[1][2] ? 16 : 121)
                    onPaint: {
                        let g = getContext("2d"), n = path.length - 1, end = tile.drawn * n;
                        g.clearRect(0, 0, width, height);
                        g.lineJoin = g.lineCap = "round";
                        g.lineWidth = 2;
                        let low = Math.min(...path), high = Math.max(...path), tall = Math.max(1.35, high - low), mid = (high + low) / 2;
                        let spot = i => [2 + i / n * (width - 4), height / 2 - (path[i] - mid) / tall * (height - 6)];
                        let stroke = (to, strength) => {
                            g.beginPath();
                            g.moveTo(...spot(0));
                            let height = spot(0)[1];
                            for (let i = 1; i <= to; i++) { let p = spot(i); if (Math.abs(p[1] - height) > 0.12 || i === n) { g.lineTo(...p); height = p[1]; } }       // more points on a flat line would show as beads
                            let part = to % 1, i = Math.floor(to);
                            if (part > 0.001 && i < n) { let a = spot(i), b = spot(i + 1); g.lineTo(a[0] + (b[0] - a[0]) * part, a[1] + (b[1] - a[1]) * part); }
                            g.strokeStyle = Qt.alpha(tile.ink, strength);
                            g.stroke();
                        };
                        if (tile.drawn < 1) stroke(n, 0.22);
                        stroke(end, 1);
                    }
                }
                Label { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 10 } text: tile.modelData[0]; color: tile.now ? App.strong : App.ink; font { pixelSize: 12; weight: tile.now ? Font.DemiBold : Font.Medium } }
                Tap { id: tap; onEntered: tile.play(); onClicked: fabrics.pick(tile.index) }
            }
        }
    }
}
