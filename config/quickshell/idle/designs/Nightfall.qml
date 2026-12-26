import QtQuick
import ".."
// Night slowly falls over the wallpaper you have now; only its lights stay on
Item {
    id: root
    property var s
    readonly property real u: height / 768
    readonly property real k: Math.min(1, s.t / 24)
    readonly property real night: k * k * (3 - 2 * k)
    Image {
        id: wall
        anchors.fill: parent
        visible: false
        source: "file://" + root.s.wall
        sourceSize.width: root.width
        fillMode: Image.PreserveAspectCrop
        layer.enabled: true
    }
    Light { anchors.fill: parent; s: root.s; draw: "nightfall"; src: wall; v: Qt.vector4d(root.night, 0, 0, 0) }
    Text {
        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: -40 * root.u }
        text: root.s.time
        color: "white"
        opacity: 0.88 * Math.max(0, root.night * 2 - 1)
        font { family: "Outfit"; weight: Font.ExtraLight; pixelSize: 132 * root.u; letterSpacing: -1 * root.u; features: { "tnum": 1 } }
    }
}
