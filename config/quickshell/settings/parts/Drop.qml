import QtQuick
import Quickshell.Widgets
import qs
// Shows the one in use; a click opens the list (Menu.qml)
Rectangle {
    id: drop
    property var options: []            // [[value, text, icon name], ...]
    property var value
    property string none: "Not set"
    readonly property var now: options.find(o => o[0] === value)
    signal picked(var v)
    function open() { App.menu = { from: drop, options: options, now: value, pick: v => drop.picked(v) }; }
    implicitWidth: Math.min(250, row.implicitWidth + 24); implicitHeight: 30; radius: 15
    color: Qt.alpha(App.ink, tap.containsMouse || App.menu?.from === drop ? 0.14 : 0.08)
    Behavior on color { ColorAnimation { duration: 140 } }
    Row {
        id: row
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        IconImage { visible: !!drop.now?.[2]; source: App.icon(drop.now?.[2] ?? ""); implicitSize: 18; anchors.verticalCenter: parent.verticalCenter }
        Label { width: Math.min(implicitWidth, 180); text: drop.now?.[1] ?? drop.none; color: drop.now ? App.ink : App.muted; font { pixelSize: 12; weight: Font.DemiBold } anchors.verticalCenter: parent.verticalCenter }
        Glyph { code: 0xf0140; color: App.muted; font.pixelSize: 14; anchors.verticalCenter: parent.verticalCenter }
    }
    Tap { id: tap; onClicked: drop.open() }
}
