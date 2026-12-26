import QtQuick
import ".."
// Hour, minute and second as three small planets
Item {
    id: root
    property var s
    readonly property real u: height / 768
    readonly property real c: s.clock
    Light { anchors.fill: parent; s: root.s; draw: "orbit"; v: Qt.vector4d(root.c / 43200 % 1, root.c / 3600 % 1, root.c / 60 % 1, 0) }
    Text {
        anchors.centerIn: parent
        text: root.s.time
        color: root.s.ink
        font { family: "Outfit"; weight: Font.ExtraLight; pixelSize: 70 * root.u; features: { "tnum": 1 } }
    }
}
