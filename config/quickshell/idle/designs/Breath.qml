import QtQuick
import ".."
Item {
    property var s
    Light { anchors.fill: parent; s: parent.s; draw: "breath" }
    Moment { s: parent.s }
}
