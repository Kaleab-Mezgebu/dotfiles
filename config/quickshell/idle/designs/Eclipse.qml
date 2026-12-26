import QtQuick
import ".."
Item {
    property var s
    Light { anchors.fill: parent; s: parent.s; draw: "eclipse" }
    Moment { s: parent.s }
}
