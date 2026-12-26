import QtQuick
import ".."
Item {
    property var s
    Light { anchors.fill: parent; s: parent.s; draw: "contours" }
    Moment { s: parent.s }
}
