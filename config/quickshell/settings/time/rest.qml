//@ pragma AppId screen-time-rest
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
// Twenty seconds to look far away. The middle of the screen stays as it is, and clicks go through: nothing is in your way.
ShellRoot {
    id: root
    property color bg: theme.colors?.bg ?? "#1a1b26"
    property color ink: theme.colors?.text ?? "#c6d0f5"
    property color accent: theme.colors?.accent ?? "#99d1db"
    FileView { path: Quickshell.env("HOME") + "/.config/theme/current.json"; blockLoading: true; printErrors: false; JsonAdapter { id: theme; property var colors: null } }
    property real shown: 0
    property real full: 0
    SequentialAnimation {
        running: true
        NumberAnimation { target: root; property: "shown"; to: 1; duration: 1800; easing.type: Easing.InOutSine }
        NumberAnimation { target: root; property: "full"; to: 1; duration: 20000 }
        NumberAnimation { target: root; property: "shown"; to: 0; duration: 1600; easing.type: Easing.InOutSine }
        ScriptAction { script: Qt.quit() }
    }
    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: window
            required property var modelData
            screen: modelData
            color: "transparent"
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "screen-time-rest"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}
            ShaderEffect {
                anchors.fill: parent
                opacity: root.shown
                fragmentShader: "rest.frag.qsb"
                property size res: Qt.size(width, height)
                property color bg: root.bg
                property color glow: root.accent
                property real full: root.full
            }
            Column {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 46 + 10 * root.shown }
                opacity: root.shown
                spacing: 14
                ShaderEffect {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 34; height: 34
                    fragmentShader: "moon.frag.qsb"
                    property real full: root.full
                    property real size: 34
                    property color ink: Qt.tint(root.ink, Qt.alpha(root.accent, 0.35))
                    property color dark: Qt.alpha(root.ink, 0.14)
                }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Look at something far away"; color: root.ink; font { family: "Outfit"; pixelSize: 19; weight: Font.Light; letterSpacing: 0.3 } }
            }
        }
    }
}
