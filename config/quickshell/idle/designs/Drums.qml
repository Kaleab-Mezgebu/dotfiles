import QtQuick
import ".."
// Digits that turn like the drums of a fine mechanical counter
Item {
    id: root
    property var s
    readonly property real u: height / 768
    readonly property int fps: 60
    readonly property real c: s.clock
    readonly property real h: turn(c / 3600, 0.6 / 3600)
    function turn(x, part) {        // rests on a digit, then glides to the next one at the end of its time
        let f = x - Math.floor(x), k = Math.max(0, (f - 1 + part) / part);
        return Math.floor(x) + k * k * k * (k * (k * 6 - 15) + 10);
    }
    Rectangle { anchors.fill: parent; color: Qt.darker(root.s.night, 2.6) }
    Row {
        anchors.centerIn: parent
        spacing: 2 * root.u
        Drum { size: 196 * root.u; ink: root.s.ink; count: 3; value: root.h >= 23 ? root.h - 21 : root.turn(root.c / 36000, 0.6 / 36000) }
        // Late in the evening this drum has only 0 to 3 on it, so that 23 is followed by 00
        Drum { size: 196 * root.u; ink: root.s.ink; count: root.h >= 22 ? 4 : 10; value: root.h >= 22 ? root.h - 20 : root.h }
        Item { width: 44 * root.u; height: 1 }
        Drum { size: 196 * root.u; ink: root.s.ink; count: 6; value: root.turn(root.c / 600, 0.6 / 600) }
        Drum { size: 196 * root.u; ink: root.s.ink; value: root.turn(root.c / 60, 0.6 / 60) }
        Item { width: 44 * root.u; height: 1 }
        Drum { size: 196 * root.u; ink: root.s.accent; count: 6; value: root.turn(root.c / 10, 0.06) }
        Drum { size: 196 * root.u; ink: root.s.accent; value: root.turn(root.c, 0.6) }
    }
}
