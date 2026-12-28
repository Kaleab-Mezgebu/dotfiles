// The little display that appears when the volume or brightness changes.
// It watches the real values, so it works for keys, the bar and any app.
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import QtQuick
import QtQuick.Effects

ShellRoot {
    id: root

    property color bg: theme.colors?.bg ?? "#1a1b26"
    readonly property color panel: Qt.tint(bg, Qt.alpha(textColor, 0.06))    // one step lighter than windows, so a panel stands out from them
    property color textColor: theme.colors?.text ?? "#c6d0f5"
    property color muted: Qt.tint(theme.colors?.muted ?? "#8f93b3", Qt.alpha(textColor, 0.15))     // reads on a selected row too
    property color accent: theme.colors?.accent ?? "#99d1db"

    FileView {
        path: Quickshell.env("HOME") + "/.config/theme/current.json"
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        printErrors: false
        JsonAdapter { id: theme; property var colors: null }
    }

    property string kind: "volume"
    property bool shown: false
    property bool ready: false          // ignore the first values, read at startup
    property bool panelOpen: false      // the control panel already shows these
    Timer { interval: 1500; running: true; onTriggered: root.ready = true }
    Timer { id: hide; interval: 1400; onTriggered: root.shown = false }
    Timer { id: settle; interval: 600 } // a newly plugged-in output reports its own volume

    function show(what) {
        if (!ready || panelOpen || (what === "volume" && settle.running)) return;
        kind = what;
        shown = true;
        hide.restart();
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.data !== "control-panel") return;
            if (event.name === "openlayer") { root.panelOpen = true; root.shown = false; }
            if (event.name === "closelayer") root.panelOpen = false;
        }
    }

    // ---- Volume ----
    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: root.sink ? [root.sink] : [] }
    onSinkChanged: settle.restart()
    readonly property real volume: sink?.audio?.volume ?? 0
    readonly property bool quiet: sink?.audio?.muted ?? false
    onVolumeChanged: show("volume")
    onQuietChanged: show("volume")

    // ---- Brightness ----
    property real brightness: 0
    property int maximum: 0
    property string device: ""
    Process {
        running: true
        command: ["brightnessctl", "-m", "-c", "backlight"]
        stdout: StdioCollector {
            onStreamFinished: {
                let f = text.trim().split("\n")[0].split(",");
                if (f.length < 5) return;
                root.maximum = parseInt(f[4]);
                root.device = f[0];
            }
        }
    }
    FileView {
        path: root.device ? "/sys/class/backlight/" + root.device + "/brightness" : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let now = Math.sqrt(parseInt(text()) / root.maximum); // same curve as the keys (brightnessctl -e2)
            if (!(now >= 0) || now === root.brightness) return;
            root.brightness = now;
            root.show("brightness");
        }
    }

    readonly property real value: Math.max(0, Math.min(1, kind === "volume" ? volume : brightness))
    readonly property bool dim: kind === "volume" && quiet
    readonly property string icon: String.fromCodePoint(
        kind === "brightness" ? (value < 0.34 ? 0xf00de : value < 0.67 ? 0xf00df : 0xf00e0)
        : dim ? 0xf0581 : value < 0.34 ? 0xf057f : value < 0.67 ? 0xf0580 : 0xf057e)

    LazyLoader {
        active: root.shown || card.fading
        PanelWindow {
            screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
            anchors.top: true
            implicitWidth: 300
            implicitHeight: 130
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            mask: Region {}                     // clicks pass through
            WlrLayershell.namespace: "osd"
            WlrLayershell.layer: WlrLayer.Overlay
            Component.onCompleted: card.risen = true

            RectangularShadow {
                anchors.fill: pill
                radius: pill.radius
                blur: 24
                offset.y: 5
                color: Qt.rgba(0, 0, 0, 0.42)
                opacity: pill.opacity
            }
            Rectangle {
                id: pill
                anchors.horizontalCenter: parent.horizontalCenter
                width: 236; height: 46
                y: card.up ? 34 : 16      // just under the bar
                opacity: card.up ? 1 : 0
                radius: 23
                color: Qt.alpha(root.panel, 0.94)
                border { width: 1; color: Qt.alpha(root.textColor, 0.2) }
                Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 160 } }

                Text {
                    x: 14
                    width: 22
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: root.icon
                    color: root.dim ? root.muted : root.accent
                    font { family: "Symbols Nerd Font"; pixelSize: 19 }
                }
                Rectangle {
                    id: track
                    x: 48
                    width: 130; height: 6; radius: 3
                    anchors.verticalCenter: parent.verticalCenter
                    color: Qt.alpha(root.textColor, 0.14)
                    Rectangle {
                        width: parent.width * root.value
                        height: parent.height; radius: 3
                        color: root.dim ? root.muted : root.accent
                        Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    }
                }
                Text {
                    anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    text: root.dim ? "Off" : Math.round(root.value * 100)
                    color: root.textColor
                    font { family: "Outfit"; pixelSize: 14; weight: Font.DemiBold; features: { "tnum": 1 } }
                }
            }
        }
    }
    // Keeps the window until it has faded, then lets it go
    QtObject {
        id: card
        property bool risen: false
        readonly property bool up: risen && root.shown
        property bool fading: false
        onUpChanged: if (up) { fading = true; gone.stop(); } else gone.restart()
        onFadingChanged: if (!fading) risen = false
    }
    Timer { id: gone; interval: 300; onTriggered: card.fading = false }
}
