import QtQuick
import qs.kit
MouseArea {
    id: tap
    property bool stop: false           // the Tab key stops here, and Space or Enter is a click
    property real round: height / 2     // how round the ring around it is
    signal go()
    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
    activeFocusOnTab: stop && visible && enabled
    onClicked: go()
    Keys.onPressed: event => { if (stop && [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { if (!event.isAutoRepeat) go(); event.accepted = true; } }
    Rectangle { visible: tap.activeFocus; anchors { fill: parent; margins: -5 } radius: tap.round + 5; color: "transparent"; border { width: 2; color: Kit.accent } }
}
