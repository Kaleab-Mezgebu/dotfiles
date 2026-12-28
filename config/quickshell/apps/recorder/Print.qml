import QtQuick
import qs.kit
// The face of a recording: its sound, once around
Canvas {
    id: face
    property var shape: []
    property real part: 1               // how far it has been played
    property real from: 0               // and from where
    property color ink: Kit.accent
    property color rest: Qt.alpha(Kit.ink, 0.28)
    property real hole: 0.52            // the empty middle
    property real line: 2.6
    readonly property var again: [shape, part, from, ink, rest, width, line]
    onAgainChanged: requestPaint()
    onPaint: {
        let c = getContext("2d"), m = width / 2, n = shape.length; c.reset(); if (!n) return;
        c.lineCap = "round"; c.lineWidth = line;
        let mid = m * (hole + (1 - hole) * 0.45), room = m * (1 - hole) * 0.5 - line / 2;
        for (let turn = 0; turn < 2; turn++) {
            c.strokeStyle = turn ? ink : rest; c.beginPath();
            for (let i = 0; i < n; i++) { let none = shape[i] < 0; if (none ? turn : (i / n < part && i / n >= from) !== (turn === 1)) continue; let a = i / n * Math.PI * 2 - Math.PI / 2, l = Math.max(0.02, shape[i]) * room, x = Math.cos(a), y = Math.sin(a); c.moveTo(m + x * (mid - l * 0.8), m + y * (mid - l * 0.8)); c.lineTo(m + x * (mid + l * 1.15), m + y * (mid + l * 1.15)); }
            c.stroke();
        }
    }
}
