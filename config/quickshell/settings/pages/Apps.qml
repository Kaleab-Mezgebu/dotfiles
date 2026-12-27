import QtQuick
import qs
import "../parts"
Column {
    width: parent?.width ?? 0
    spacing: 18
    Component.onCompleted: App.ask("apps", true)
    Group { page: "apps"; name: "" }
    Group { page: "apps"; name: "Files"; title: "Opening files" }
}
