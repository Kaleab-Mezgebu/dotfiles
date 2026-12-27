import QtQuick
import qs
// A button
Rectangle {
    id: pill
    property alias text: label.text
    property int icon
    property bool strong: false         // filled with the accent
    property bool quiet: false          // no background until you point at it
    readonly property alias held: tap.pressed
    signal clicked()
    implicitWidth: row.implicitWidth + (text ? 26 : 16); implicitHeight: 30
    radius: height / 2
    color: strong ? (tap.containsMouse ? Qt.lighter(App.accent, 1.08) : App.accent) : Qt.alpha(App.ink, tap.containsMouse ? 0.14 : quiet ? 0 : 0.08)
    scale: tap.pressed ? 0.95 : 1
    opacity: enabled ? 1 : 0.4
    activeFocusOnTab: visible
    Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { clicked(); event.accepted = true; } }
    border { width: activeFocus ? 1.5 : 0; color: App.accent }
    Behavior on color { ColorAnimation { duration: 140 } }
    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 7
        Glyph { visible: pill.icon > 0; code: pill.icon; anchors.verticalCenter: parent.verticalCenter; color: label.color; font.pixelSize: 14 }
        Label { id: label; visible: text !== ""; anchors.verticalCenter: parent.verticalCenter; color: pill.strong ? App.bg : pill.quiet && !tap.containsMouse ? App.muted : App.ink; font { pixelSize: 12; weight: Font.DemiBold } }
    }
    Tap { id: tap; onClicked: pill.clicked() }
}
