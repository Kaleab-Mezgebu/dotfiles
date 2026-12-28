import QtQuick
import qs.kit
// A few pages next to each other, with a highlight that glides
Rectangle {
    id: tabs
    property var names: []
    property int at: 0
    property color ink: Kit.ink
    signal picked(int index)
    implicitWidth: row.width + 6; implicitHeight: 34; radius: 17
    color: Qt.alpha(ink, 0.07)
    Rectangle {
        readonly property Item on: things.count ? things.itemAt(tabs.at) : null
        x: 3 + (on?.x ?? 0); y: 3; width: on?.width ?? 0; height: 28; radius: 14
        color: Qt.alpha(tabs.ink, 0.13)
        Behavior on x { enabled: Kit.settled; NumberAnimation { duration: 280; easing { type: Easing.OutBack; overshoot: 0.8 } } }
        Behavior on width { enabled: Kit.settled; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    }
    Row {
        id: row
        x: 3; y: 3
        Repeater {
            id: things
            model: tabs.names
            Item {
                id: one
                required property string modelData
                required property int index
                width: name.implicitWidth + 28; height: 28
                Label { id: name; anchors.centerIn: parent; text: one.modelData; color: tabs.ink; opacity: tabs.at === one.index ? 1 : tap.containsMouse ? 0.9 : 0.68; font.weight: Font.Medium }
                Tap { id: tap; onClicked: tabs.picked(one.index) }
            }
        }
    }
}
