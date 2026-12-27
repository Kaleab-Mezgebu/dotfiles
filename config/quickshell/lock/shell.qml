// The lock screen. Opened by lock.sh, from the control panel.
// Its look is in Scene.qml, shared with the login screen.
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import QtQuick

ShellRoot {
    id: root
    readonly property string pictures: Quickshell.env("HOME") + "/.cache/theme-switcher/screen/"
    readonly property string user: Quickshell.env("USER") ?? ""

    FileView {
        path: Quickshell.env("HOME") + "/.config/theme/current.json"
        blockLoading: true
        printErrors: false
        JsonAdapter { id: theme; property var colors: null }
    }

    // 12 or 24 hours, from the Settings app
    FileView {
        id: mine
        path: Quickshell.env("HOME") + "/.config/hypr/settings.json"
        blockLoading: true
        printErrors: false
    }

    // Shared by all screens
    property string typed: ""
    property string note: ""
    property bool leaving: false
    signal wrong()

    function submit() {
        if (typed === "" || pam.active || leaving) return;
        note = "";
        if (!pam.start()) note = "Couldn't check, try again";
    }

    PamContext {
        id: pam
        configDirectory: "pam"
        config: "lock"
        onPamMessage: if (responseRequired) respond(root.typed)
        onCompleted: result => {
            root.typed = "";
            if (result === PamResult.Success) {
                root.leaving = true;
                unlock.start();
            } else {
                root.note = result === PamResult.Failed ? "Wrong password" : "Couldn't check, try again";
                root.wrong();
            }
        }
    }
    Timer {
        id: unlock
        interval: 260
        onTriggered: { session.locked = false; quit.start(); }
    }
    Timer { id: quit; interval: 150; onTriggered: Qt.quit() }

    WlSessionLock {
        id: session
        locked: true

        WlSessionLockSurface {
            color: scene.bg

            Scene {
                id: scene
                anchors.fill: parent
                colors: theme.colors
                sharp: "file://" + root.pictures + "sharp.jpg"
                blurred: "file://" + root.pictures + "blurred.jpg"
                userName: root.user.charAt(0).toUpperCase() + root.user.slice(1)
                timeFormat: /"clock.hours": 12\b/.test(mine.text()) ? "h:mm AP" : "HH:mm"
                typed: root.typed
                note: root.note
                checking: pam.active
                leaving: root.leaving
                onEdited: text => { root.typed = text; root.note = ""; }
                onSubmitted: root.submit()
                Connections { target: root; function onWrong() { scene.shake(); } }
            }
        }
    }
}
