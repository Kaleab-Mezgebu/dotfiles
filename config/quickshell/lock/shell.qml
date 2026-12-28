// The lock screen. Opened by lock.sh, from the control panel.
// Its look is in Scene.qml, shared with the login screen.
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pam
import QtQuick

ShellRoot {
    id: root
    Component.onCompleted: Quickshell.watchFiles = false      // reloading while locked would lose the lock and shut you out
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

    // The keyboard's language, shown when there is more than one. lock.sh starts with the first, the one with Latin letters
    property string language: ""
    property int languages: 1
    property int languageAt: 0
    Process {
        id: keyboards
        running: true
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    let all = JSON.parse(text).keyboards, k = all.find(x => x.main) ?? all[0];
                    root.languages = k.layout.split(",").length;
                    root.languageAt = k.active_layout_index ?? 0;
                    root.language = k.active_keymap.replace(/ *\(.*/, "");
                } catch (e) { }
            }
        }
    }
    Connections { target: Hyprland; function onRawEvent(event) { if (event.name === "activelayout") again.restart(); } }
    Timer { id: again; interval: 40; onTriggered: keyboards.running = true }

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
                language: root.languages > 1 ? root.language : ""
                foreign: root.languageAt > 0
                onNextLanguage: Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "next"])
                leaving: root.leaving
                onEdited: text => { root.typed = text; root.note = ""; }
                onSubmitted: root.submit()
                Connections { target: root; function onWrong() { scene.shake(); } }
            }
        }
    }
}
