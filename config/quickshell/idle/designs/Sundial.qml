import QtQuick
import ".."
// A stone plate; the shadow points to the hour
Item {
    id: root
    property var s
    Light { anchors.fill: parent; s: root.s; draw: "sundial"; v: Qt.vector4d(root.s.clock / 43200 % 1, 0, 0, 0) }
    Moment { s: root.s; anchors.bottomMargin: 34 * root.height / 768 }
}
