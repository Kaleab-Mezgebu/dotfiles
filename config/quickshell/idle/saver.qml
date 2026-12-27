import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
// The idle screen: runs the design named in the file "choice", or in IDLE_DESIGN to try one.
// Any key or click ends it.
ShellRoot {
    id: root
    readonly property string design: Quickshell.env("IDLE_DESIGN") || choice.text().trim()
    FileView { id: choice; path: Qt.resolvedUrl("choice").toString().slice(7); blockLoading: true }
    Live { id: live }
    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "idle-screen"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            Item {
                anchors.fill: parent
                focus: true
                opacity: 0
                NumberAnimation on opacity { to: 1; duration: 1800; easing.type: Easing.InOutQuad }
                Keys.onPressed: Qt.quit()
                Rectangle { anchors.fill: parent; color: "black" }
                Loader {
                    anchors.fill: parent
                    readonly property string design: live.ready ? root.design : ""
                    function start() { if (design && !item) setSource("designs/" + design + ".qml", { s: live.now }); }
                    onDesignChanged: start()
                    Component.onCompleted: start()
                    onLoaded: if (item.fps) live.fps = item.fps
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.BlankCursor; onPressed: Qt.quit() }
            }
        }
    }
}
