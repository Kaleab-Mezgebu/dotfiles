import QtQuick
import qs.kit
import "../calendar/dates.js" as D
// A small month to pick a day from
Item {
    id: days
    property date day: new Date()
    property date today: new Date()
    property bool past: true            // may it be a day that is over?
    property date shown: day
    property color ink: Kit.ink
    property var busy: null             // day => is there something on it
    signal picked(date d)
    onDayChanged: shown = day
    implicitWidth: 266; implicitHeight: 38 + 22 + rows * 34
    readonly property var all: D.grid(shown.getFullYear(), shown.getMonth(), Kit.weekStart)
    readonly property int rows: all[35].getMonth() === shown.getMonth() ? 6 : 5
    readonly property var months: "January February March April May June July August September October November December".split(" ")
    WheelHandler { onWheel: event => days.shown = D.addMonths(D.day(days.shown.getFullYear(), days.shown.getMonth(), 1), event.angleDelta.y > 0 ? -1 : 1) }
    Label { x: 8; height: 32; verticalAlignment: Text.AlignVCenter; text: days.months[days.shown.getMonth()] + " " + days.shown.getFullYear(); color: Kit.strong; font { pixelSize: 15; weight: Font.DemiBold } }
    Row { anchors.right: parent.right; Pill { quiet: true; icon: 0xf0141; onClicked: days.shown = D.addMonths(D.day(days.shown.getFullYear(), days.shown.getMonth(), 1), -1) } Pill { quiet: true; icon: 0xf0142; onClicked: days.shown = D.addMonths(D.day(days.shown.getFullYear(), days.shown.getMonth(), 1), 1) } }
    Repeater { model: 7; Label { required property int index; x: index * days.width / 7; y: 38; width: days.width / 7; horizontalAlignment: Text.AlignHCenter; text: "SMTWTFS"[(index + Kit.weekStart) % 7]; color: Kit.muted; font.pixelSize: 12 } }
    Repeater {
        model: days.visible ? days.rows * 7 : 0
        Item {
            id: one
            required property int index
            readonly property date d: days.all[index]
            readonly property bool on: D.same(d, days.day)
            readonly property bool now: D.same(d, days.today)
            readonly property bool can: days.past || D.number(d) >= D.number(days.today)
            x: index % 7 * days.width / 7; y: 60 + Math.floor(index / 7) * 34; width: days.width / 7; height: 34
            Rectangle { anchors.centerIn: parent; width: 32; height: 32; radius: 16; color: one.on ? Kit.accent : Qt.alpha(Kit.ink, over.containsMouse ? 0.12 : 0); border { width: one.now && !one.on ? 1.5 : 0; color: Kit.accent } }
            Label { anchors.centerIn: parent; text: one.d.getDate(); opacity: !one.can ? 0.3 : one.d.getMonth() === days.shown.getMonth() ? 1 : 0.5; color: one.on ? Kit.bg : Kit.strong; font { pixelSize: 13; weight: one.on || one.now ? Font.DemiBold : Font.Normal } }
            Rectangle { visible: !one.on && days.busy !== null && days.busy(one.d); anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 2 } width: 4; height: 4; radius: 2; color: Kit.accent }
            Tap { id: over; enabled: one.can; onClicked: days.picked(one.d) }
        }
    }
}
