import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects

// Asks before logging out. Opened by hypr/scripts/logout.sh.
ShellRoot {
    id: root
    property bool sure: false           // which button is marked; the safe one first

    // ---- Theme (follows the theme switcher) ----
    property color bg: theme.colors?.bg ?? "#1a1b26"
    property color textColor: theme.colors?.text ?? "#c6d0f5"
    property color muted: Qt.tint(theme.colors?.muted ?? "#8f93b3", Qt.alpha(textColor, 0.15))     // reads on a selected row too
    property color accent: theme.colors?.accent ?? "#99d1db"
    readonly property color panel: Qt.tint(bg, Qt.alpha(textColor, 0.06))    // one step lighter than windows, so a panel stands out from them
    readonly property string home: Quickshell.env("HOME")
    FileView {
        path: root.home + "/.config/theme/current.json"
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        printErrors: false
        JsonAdapter { id: theme; property var colors: null }
    }
    function glyph(code) { return String.fromCodePoint(code); }

    // ---- Opening and closing ----
    property bool shown: false
    Component.onCompleted: shown = true
    function close() { if (!shown) return; shown = false; leaving.start(); }
    Timer { id: leaving; interval: 180; onTriggered: Qt.quit() }
    IpcHandler { target: "log-out"; function close(): void { root.close(); } }

    component Label: Text {
        color: root.textColor
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font { family: "Outfit"; pixelSize: 14 }
    }
    component Glyph: Text { color: root.accent; font { family: "Symbols Nerd Font"; pixelSize: 21 } }
    function answer(yes) {
        if (!shown) return;
        if (yes) Quickshell.execDetached([home + "/.config/hypr/scripts/logout.sh", "now"]);
        close();
    }
    component Button: Rectangle {
        id: button
        property alias text: say.text
        property bool marked: false
        signal clicked()
        signal over()
        width: 140; height: 40; radius: 20
        color: marked ? root.accent : Qt.alpha(root.textColor, 0.1)
        Behavior on color { ColorAnimation { duration: 120 } }
        Label { id: say; anchors.centerIn: parent; color: button.marked ? root.bg : root.textColor; font.weight: Font.DemiBold }
        MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onPositionChanged: button.over(); onClicked: button.clicked() }
    }

    PanelWindow {
        id: panel
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "log-out"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Rectangle { anchors.fill: parent; color: "black"; opacity: root.shown ? 0.32 : 0; Behavior on opacity { NumberAnimation { duration: 160 } } }
        MouseArea { anchors.fill: parent; onClicked: root.close() }
        RectangularShadow { anchors.fill: card; radius: card.radius; blur: 44; offset.y: 12; color: Qt.rgba(0, 0, 0, 0.42); opacity: card.opacity; scale: card.scale }
        Rectangle {
            id: card
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round((parent.height - height) / 2)
            width: 360
            height: 186
            radius: 22
            clip: true
            color: Qt.alpha(root.panel, 0.95)      // the blur behind comes from Hyprland
            border { width: 1; color: Qt.alpha(root.textColor, 0.2) }
            opacity: root.shown ? 1 : 0
            scale: root.shown ? 1 : 0.97
            Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 160 } }
            MouseArea { anchors.fill: parent }          // a click here doesn't close it
            focus: true
            Keys.onPressed: event => {
                switch (event.key) {
                case Qt.Key_Escape: root.answer(false); break;
                case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space: root.answer(root.sure); break;
                case Qt.Key_Left: root.sure = false; break;
                case Qt.Key_Right: root.sure = true; break;
                case Qt.Key_Tab: case Qt.Key_Backtab: root.sure = !root.sure; break;
                default: return;
                }
                event.accepted = true;
            }
            Column {
                anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 30 }
                spacing: 6
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Log out?"; font { pixelSize: 21; weight: Font.DemiBold } }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Open apps will close."; color: root.muted }
            }
            Row {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 26 }
                spacing: 12
                Button { text: "Stay"; marked: !root.sure; onOver: root.sure = false; onClicked: root.answer(false) }
                Button { text: "Log out"; marked: root.sure; onOver: root.sure = true; onClicked: root.answer(true) }
            }
        }
    }
}
