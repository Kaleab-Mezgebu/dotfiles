import QtQuick
import qs.kit
// Text whose digits roll to their new value, like the counter of an old car
Item {
    id: roll
    property string text
    property real size: 40
    property color color: Kit.strong
    property int weight: Font.Medium
    property bool still: false          // no rolling, for example while you pull quickly
    readonly property real cell: wide.implicitWidth * 0.95
    Text { id: wide; visible: false; text: "0"; font: probe.font }
    implicitWidth: row.width; implicitHeight: probe.height
    FontMetrics { id: probe; font { family: "Outfit"; pixelSize: roll.size; weight: roll.weight } }
    Row {
        id: row
        Repeater {
            model: roll.text.length
            Item {
                id: one
                required property int index
                readonly property string c: roll.text.charAt(index)
                readonly property bool digit: c >= "0" && c <= "9"
                width: digit ? roll.cell : c === " " ? roll.size * 0.24 : other.implicitWidth; height: probe.height
                clip: digit
                Text { id: other; visible: !one.digit; text: one.c; color: roll.color; font: probe.font }
                Column {
                    visible: one.digit
                    y: -(one.digit ? +one.c : 0) * probe.height
                    Behavior on y { enabled: !roll.still && one.digit; NumberAnimation { duration: 360; easing { type: Easing.OutBack; overshoot: 0.7 } } }
                    Repeater { model: one.digit ? 10 : 0; Text { required property int index; width: roll.cell; height: probe.height; horizontalAlignment: Text.AlignHCenter; text: index; color: roll.color; font: probe.font } }
                }
            }
        }
    }
}
