import QtQuick
import qs
import "../parts"
Column {
    width: parent?.width ?? 0
    spacing: 18
    Group { page: "mouse"; name: "Pointer" }
    Group { page: "mouse"; name: "Mouse" }
    Group { page: "mouse"; name: "Touchpad" }
}
