import QtQuick
import qs.kit
// A button
Rectangle {
    id: pill
    property alias text: label.text
    property int icon
    property bool strong: false         // filled with the accent
    property bool quiet: false          // no background until you point at it
    property color ink: Kit.ink         // on a picture: whatever is easy to read there
    property color fill: Kit.accent
    property string hint: ""
    readonly property alias held: tap.pressed
    signal clicked()
    implicitWidth: row.implicitWidth + (text ? 28 : 16); implicitHeight: 32
    radius: height / 2
    color: strong ? (tap.containsMouse ? Qt.lighter(fill, 1.08) : fill) : Qt.alpha(ink, tap.containsMouse ? 0.14 : quiet ? 0 : 0.08)
    scale: tap.pressed ? 0.94 : 1
    opacity: enabled ? 1 : 0.4
    activeFocusOnTab: visible
    Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { clicked(); event.accepted = true; } }
    border { width: activeFocus && quiet ? 1.5 : 0; color: Kit.accent }
    // Around the button, so it can be seen on a filled one too
    Rectangle { visible: parent.activeFocus && !parent.quiet; anchors { fill: parent; margins: -4 } radius: parent.radius + 4; color: "transparent"; border { width: 1.5; color: Kit.accent } }
    Behavior on color { ColorAnimation { duration: 160 } }
    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 7
        Glyph { visible: pill.icon > 0; code: pill.icon; anchors.verticalCenter: parent.verticalCenter; color: label.color; font.pixelSize: 15 }
        Label { id: label; visible: text !== ""; anchors.verticalCenter: parent.verticalCenter; color: pill.strong ? Kit.bg : pill.ink; font { pixelSize: 13; weight: Font.DemiBold } }
    }
    Tap { id: tap; onClicked: pill.clicked() }
    // What it does, a moment after you point at it. The window draws it, so nothing can cover it or cut it off
    Timer { interval: 380; running: pill.hint !== "" && tap.containsMouse && !tap.pressed; onTriggered: Kit.point(pill, pill.hint) }
    Connections { target: tap; function onContainsMouseChanged() { if (!tap.containsMouse) Kit.unpoint(pill); } function onPressed() { Kit.unpoint(pill); } }
    onVisibleChanged: if (!visible) Kit.unpoint(pill)
    Component.onDestruction: Kit.unpoint(pill)
}
