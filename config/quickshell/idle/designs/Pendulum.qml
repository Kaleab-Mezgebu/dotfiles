import QtQuick
import ".."
// Fifteen weights, each a little slower than the last: they drift apart and meet again every minute
Item {
    id: root
    property var s
    readonly property real u: height / 768
    readonly property int fps: 60
    Rectangle { anchors.fill: parent; color: Qt.darker(root.s.night, 2.6) }
    Repeater {
        model: 15
        Item {
            id: weight
            required property int index
            readonly property real k: index / 14
            readonly property real swing: (270 - 60 * k) * root.u
            readonly property color tone: Qt.rgba(root.s.accent.r + (root.s.accent2.r - root.s.accent.r) * k, root.s.accent.g + (root.s.accent2.g - root.s.accent.g) * k, root.s.accent.b + (root.s.accent2.b - root.s.accent.b) * k, 1)
            function at(t) { return Math.cos(2 * Math.PI * (15 + index) * t / 60) * swing; }
            x: root.width / 2; y: root.height / 2 + (index - 7.6) * 33 * root.u
            Rectangle { x: -weight.swing; width: weight.swing * 2; height: 1; color: root.s.ink; opacity: 0.05 }
            readonly property real now: at(root.s.t)
            readonly property real past: at(root.s.t - 0.16)
            readonly property real size: 13 * root.u
            Rectangle {             // a short trail
                x: Math.min(weight.now, weight.past) - (weight.now < weight.past ? 0 : height / 2); y: -height / 2
                width: Math.abs(weight.now - weight.past) + height / 2; height: weight.size * 0.62; radius: height / 2
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.alpha(weight.tone, weight.now < weight.past ? 0.38 : 0) }
                    GradientStop { position: 1; color: Qt.alpha(weight.tone, weight.now < weight.past ? 0 : 0.38) }
                }
            }
            Rectangle { x: weight.now - width / 2; y: -height / 2; width: weight.size; height: width; radius: width / 2; color: weight.tone }
        }
    }
    Moment { s: root.s }
}
