import QtQuick
// Time as a long ruler that slides past one fixed line
Item {
    id: root
    property var s
    readonly property real u: height / 768
    readonly property int fps: 60
    readonly property real gap: 34 * u              // one mark every five seconds
    readonly property int first: Math.floor(s.clock / 5)
    readonly property int half: Math.ceil(width / gap / 2) + 2
    function two(n) { return (n < 10 ? "0" : "") + n; }
    Rectangle { anchors.fill: parent; color: Qt.darker(root.s.night, 2.6) }
    Repeater {
        model: root.half * 2 + 1
        Item {
            id: mark
            required property int index
            readonly property int n: root.first + index - root.half        // in five seconds
            readonly property bool minute: n % 12 === 0
            readonly property real away: Math.abs(x - root.width / 2) / (root.width / 2)
            x: root.width / 2 + (n * 5 - root.s.clock) / 5 * root.gap
            y: root.height / 2
            opacity: Math.pow(Math.max(0, 1 - away), 1.25)
            Rectangle {
                x: -width / 2; y: -height / 2
                width: Math.max(1, 1.2 * root.u)
                height: (mark.minute ? 92 : mark.n % 6 === 0 ? 46 : 24) * root.u
                color: root.s.ink; opacity: mark.minute ? 1 : 0.55
            }
            Text {
                visible: mark.minute
                anchors { horizontalCenter: parent.left; top: parent.top; topMargin: 66 * root.u }
                text: { let t = (mark.n / 12 + 1440) % 1440; return root.two(Math.floor(t / 60)) + ":" + root.two(t % 60); }
                color: root.s.ink; opacity: 0.75
                font { family: "Outfit"; weight: Font.Light; pixelSize: 20 * root.u; letterSpacing: root.u; features: { "tnum": 1 } }
            }
        }
    }
    Rectangle { anchors.centerIn: parent; width: Math.max(2, 2 * root.u); height: 176 * root.u; radius: width / 2; color: root.s.accent }
    Text {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.verticalCenter; bottomMargin: 118 * root.u }
        text: root.s.time
        color: root.s.ink
        font { family: "Outfit"; weight: Font.ExtraLight; pixelSize: 74 * root.u; features: { "tnum": 1 } }
    }
}
