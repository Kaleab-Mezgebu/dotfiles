import QtQuick
// The small time at the bottom of the scenes that are not clocks
Text {
    property var s
    readonly property real u: parent.height / 768
    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 44 * u }
    text: s.time
    color: s.ink
    opacity: 0.5
    font { family: "Outfit"; weight: Font.Light; pixelSize: 17 * u; letterSpacing: 3 * u; features: { "tnum": 1 } }
}
