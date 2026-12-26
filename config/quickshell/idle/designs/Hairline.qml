import QtQuick
// A very thin clock over one line, which fills in a minute
Item {
    id: root
    property var s
    readonly property real u: height / 768
    Rectangle { anchors.fill: parent; color: Qt.darker(root.s.night, 2.6) }
    Column {
        anchors.centerIn: parent
        spacing: 6 * root.u
        Text {
            id: time
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.s.time
            color: root.s.ink
            font { family: "Outfit"; weight: Font.Thin; pixelSize: 236 * root.u; letterSpacing: -4 * root.u; features: { "tnum": 1 } }
        }
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 560 * root.u; height: Math.max(1, Math.round(1.4 * root.u))
            Rectangle { anchors.fill: parent; color: root.s.ink; opacity: 0.12 }
            Rectangle {
                height: parent.height
                width: parent.width * (root.s.clock % 60) / 60
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.alpha(root.s.accent, 0.15) }
                    GradientStop { position: 1; color: root.s.accent }
                }
            }
        }
        Item { width: 1; height: 16 * root.u }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDate(root.s.date, "dddd, d MMMM")
            color: root.s.ink; opacity: 0.5
            font { family: "Outfit"; weight: Font.Light; pixelSize: 19 * root.u; letterSpacing: 1.2 * root.u }
        }
    }
}
