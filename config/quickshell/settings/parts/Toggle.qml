import QtQuick
import qs
Rectangle {
    id: sw
    property bool on: false
    signal toggled()
    implicitWidth: 40; implicitHeight: 24; radius: 12
    color: on ? App.accent : Qt.alpha(App.ink, tap.containsMouse ? 0.2 : 0.14)
    Behavior on color { ColorAnimation { duration: 240 } }
    Rectangle {
        // Stretches while pressed, like something with a little weight
        width: tap.pressed ? 23 : 18; height: 18; radius: 9
        y: 3
        x: sw.on ? sw.width - width - 3 : 3
        color: sw.on ? App.bg : Qt.alpha(App.ink, 0.85)
        Behavior on x { NumberAnimation { duration: 240; easing { type: Easing.OutBack; overshoot: 1.1 } } }
        Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 240 } }
    }
    Tap { id: tap; onClicked: sw.toggled() }
}
