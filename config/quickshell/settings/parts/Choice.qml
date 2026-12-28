import QtQuick
import qs
// A few buttons in one, with a highlight that glides
Rectangle {
    id: choice
    property var options: []            // [[value, text], ...]
    property var value
    property int size: 12
    signal picked(var v)
    readonly property int at: options.findIndex(o => o[0] === value)
    implicitWidth: row.implicitWidth + 6; implicitHeight: 30; radius: 15
    color: Qt.alpha(App.ink, 0.08)
    function nudge(n) { let to = Math.max(0, Math.min(options.length - 1, at + n)); if (to !== at) picked(options[to][0]); }
    Rectangle {
        readonly property Item target: { cells.count; return choice.at >= 0 ? cells.itemAt(choice.at) : null; }
        visible: target !== null
        x: (target?.x ?? 0) + 3; y: 3
        width: target?.width ?? 0; height: 24; radius: 12
        color: App.accent
        Behavior on x { NumberAnimation { duration: 240; easing { type: Easing.OutBack; overshoot: 0.7 } } }
        Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    }
    Row {
        id: row
        x: 3; y: 3
        Repeater {
            id: cells
            model: choice.options
            Item {
                id: cell
                required property var modelData
                required property int index
                width: text.implicitWidth + 24; height: 24
                Label { id: text; anchors.centerIn: parent; text: cell.modelData[1]; color: cell.index === choice.at ? App.bg : tap.containsMouse ? App.strong : App.ink; font { pixelSize: choice.size; weight: Font.DemiBold } Behavior on color { ColorAnimation { duration: 160 } } }
                Tap { id: tap; onClicked: choice.picked(cell.modelData[0]) }
            }
        }
    }
}
