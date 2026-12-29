//@ pragma AppId desktop-alarm
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.kit

// The alarm: it gets light slowly. Lift the sun to stop it, push it under the hills to sleep ten more minutes.
ShellRoot {
    id: root
    readonly property string name: Quickshell.env("ALARM_NAME") || ""
    property real sun: 0                // -1 under the hills, 0 on the horizon, 1 up
    property real dawn: 0
    property bool over: false
    property date now: new Date()
    readonly property int nap: 10
    Timer { interval: 1000; running: true; repeat: true; onTriggered: root.now = new Date() }
    NumberAnimation on dawn { from: 0; to: 1; duration: 45000 }
    NumberAnimation { id: fly; target: root; property: "sun"; duration: 900; easing.type: Easing.InOutCubic }
    NumberAnimation { id: settle; target: root; property: "sun"; to: 0; duration: 500; easing { type: Easing.OutBack; overshoot: 1.6 } }
    function up() { if (over) return; over = true; bell.running = false; settle.stop(); fly.to = 1; fly.start(); goodbye.interval = 2300; goodbye.start(); }
    function down() { if (over) return; over = true; bell.running = false; settle.stop(); fly.to = -1; fly.start(); Quickshell.execDetached(["python3", Quickshell.env("HOME") + "/.config/quickshell/apps/clock/bell.py", "snooze", String(nap), name]); goodbye.interval = 2300; goodbye.start(); }
    Timer { id: goodbye; onTriggered: { veil.opacity = 0; end.start(); } }
    Timer { id: end; interval: 500; onTriggered: Qt.quit() }
    Timer { interval: 600000; running: true; onTriggered: root.down() }         // nobody there: once more in a while
    Process {
        id: bell
        running: true
        // Quiet at first, then louder
        command: ["sh", "-c", 'for v in 0.25 0.4 0.6 0.8 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1; do pw-play --volume $v "$1" || sleep 5; sleep 0.6; done', "sh", Quickshell.env("ALARM_SOUND") || ""]
    }
    Component.onDestruction: Quickshell.execDetached(["pkill", "-f", "pw-play.*[d]esktop-bell.wav"])

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: panel
            required property var modelData
            screen: modelData
            WlrLayershell.namespace: "alarm"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            Item {
                id: all
                anchors.fill: parent
                focus: true
                opacity: 0
                Component.onCompleted: opacity = 1
                Behavior on opacity { NumberAnimation { duration: 900 } }
                Binding { target: all; property: "opacity"; value: 0; when: veil.opacity === 0 }
                Keys.onPressed: event => { if (event.key === Qt.Key_Down || event.key === Qt.Key_Space) root.down(); else if ([Qt.Key_Up, Qt.Key_Return, Qt.Key_Enter, Qt.Key_Escape].includes(event.key)) root.up(); }
                Sky {
                    id: sky
                    anchors.fill: parent
                    readonly property real y0: 0.545
                    alt: -0.13 + root.dawn * 0.15 + root.sun * (root.sun >= 0 ? 0.62 : 0.5)
                    sun: Qt.vector2d(0.5, y0 - root.sun * 0.2 - root.dawn * 0.02)
                    cloud: 0.36; wind: 0.15; moon: -1
                    moving: true
                    Timer { interval: 33; repeat: true; running: !sky.Window.active; onTriggered: sky.time += 0.033 }
                }
                Rectangle { anchors.fill: parent; color: "black"; opacity: 0.12 }
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height * 0.12; spacing: 0
                    Rolling { anchors.horizontalCenter: parent.horizontalCenter; size: Math.round(all.height * 0.15); weight: Font.Light; color: "white"; text: Qt.formatTime(root.now, "HH:mm") }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; color: "white"; font { pixelSize: 26; weight: Font.Medium } text: root.over ? (root.sun > 0 ? "Have a good day" : "Ten more minutes") : root.name || "Good morning" }
                }
                Label { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: parent.height * 0.07 } color: "white"; font.pixelSize: 18; opacity: root.over ? 0 : 0.95; Behavior on opacity { NumberAnimation { duration: 200 } } text: "Lift the sun to get up, push it down to sleep ten more minutes" }
                // The sun you can hold
                Item {
                    x: parent.width / 2 - 90; y: parent.height * (sky.y0 - root.sun * 0.2) - 90; width: 180; height: 180
                    Rectangle { anchors.centerIn: parent; width: 132 * grow; height: width; radius: width / 2; color: "transparent"; border { width: 1.5; color: "white" } opacity: root.over || grip.pressed ? 0 : 0.7 * (1.6 - grow) / 0.6; property real grow: 1; SequentialAnimation on grow { loops: Animation.Infinite; NumberAnimation { from: 1; to: 1.6; duration: 1700; easing.type: Easing.OutCubic } PauseAnimation { duration: 500 } } }
                    MouseArea {
                        id: grip
                        anchors.fill: parent; cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor; enabled: !root.over
                        property real from; property real was
                        onPressed: mouse => { settle.stop(); from = mapToItem(all, 0, mouse.y).y; was = root.sun; }
                        onPositionChanged: mouse => { let y = mapToItem(all, 0, mouse.y).y; root.sun = Math.max(-1, Math.min(1, was + (from - y) / all.height / 0.26)); }
                        onReleased: { if (root.sun > 0.42) root.up(); else if (root.sun < -0.3) root.down(); else settle.start(); }
                    }
                }
            }
        }
    }
    Item { id: veil; opacity: 1 }
}
