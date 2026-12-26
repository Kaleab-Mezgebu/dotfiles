import QtQuick
import ".."
Item {
    property var s
    Light { anchors.fill: parent; s: parent.s; draw: "aurora"; detail: Math.min(0.5, 540 / height) }
    Moment { s: parent.s }
}
