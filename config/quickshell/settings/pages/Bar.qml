import QtQuick
import qs
import "../parts"
Column {
    width: parent?.width ?? 0
    spacing: 18
    Group { page: "bar"; name: "Clock" }
    Group { page: "bar"; name: "Notifications" }
}
