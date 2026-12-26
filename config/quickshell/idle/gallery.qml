import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
// Shows the twenty idle screens, live. Open it with show.sh
ShellRoot {
    id: root
    Live { id: live; fps: view.fps }
    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "black"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "idle-gallery"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        View {
            id: view
            anchors.fill: parent
            s: live.now
            used: choice.name
            onLeave: Qt.quit()
            onUse: file => { choose.command = [Qt.resolvedUrl("use.sh").toString().slice(7), file]; choose.running = true; }
        }
    }
    FileView { id: choice; property string name: ""; path: Qt.resolvedUrl("choice").toString().slice(7); printErrors: false; watchChanges: true; onFileChanged: reload(); onLoaded: name = text().trim() }
    Process { id: choose; onExited: choice.reload() }
}
