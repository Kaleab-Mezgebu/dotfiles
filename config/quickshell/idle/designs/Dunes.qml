import QtQuick
import ".."
Item {
    property var s
    Light { anchors.fill: parent; s: parent.s; draw: "dunes" }
    Moment { s: parent.s }
}
