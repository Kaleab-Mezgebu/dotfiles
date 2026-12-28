import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import Quickshell.Bluetooth
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

ShellRoot {
    id: root

    // ---- Theme (follows the theme switcher) ----
    property color bg: theme.colors?.bg ?? "#1a1b26"
    readonly property color panel: Qt.tint(bg, Qt.alpha(textColor, 0.06))    // one step lighter than windows, so a panel stands out from them
    property color hover: theme.colors?.hover ?? "#292a35"
    property color line: theme.colors?.line ?? "#353748"
    property color textColor: theme.colors?.text ?? "#c6d0f5"
    property color muted: Qt.tint(theme.colors?.muted ?? "#8f93b3", Qt.alpha(textColor, 0.15))     // reads on a selected row too
    property color accent: theme.colors?.accent ?? "#99d1db"
    property color accent2: theme.colors?.accent2 ?? "#babbf1"
    property color green: theme.colors?.green ?? "#a6d189"
    property color red: theme.colors?.red ?? "#e78284"
    readonly property color surface: Qt.alpha(textColor, 0.06)
    readonly property color surfaceHover: Qt.alpha(textColor, 0.11)
    readonly property color hairline: Qt.alpha(textColor, 0.08)
    Behavior on bg { ColorAnimation { duration: 320 } }
    Behavior on textColor { ColorAnimation { duration: 320 } }
    Behavior on accent { ColorAnimation { duration: 320 } }

    FileView {
        path: Quickshell.env("HOME") + "/.config/theme/current.json"
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        printErrors: false
        JsonAdapter { id: theme; property var colors: null }
    }

    function glyph(code) { return String.fromCodePoint(code); }

    // ---- State ----
    property string page: "main"        // main, bluetooth or output
    property bool shown: false

    property bool wifiOn: true
    property string wifiName: ""
    property bool dnd: false
    property int news: 0                // notifications you have not seen
    readonly property string notes: Quickshell.env("HOME") + "/.config/quickshell/notifications/toggle.sh"

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool btOn: adapter?.enabled ?? false
    readonly property var btDevices: (Bluetooth.devices?.values ?? [])
        .filter(d => d.paired || d.connected || d.deviceName !== "")
        .sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || a.name.localeCompare(b.name))
    readonly property var btConnected: btDevices.filter(d => d.connected)

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var mic: Pipewire.defaultAudioSource
    readonly property var sinks: (Pipewire.nodes?.values ?? []).filter(n => n.isSink && !n.isStream && n.audio)
    PwObjectTracker { objects: [root.sink, root.mic].concat(root.sinks).filter(n => n) }

    readonly property var players: Mpris.players?.values ?? []
    readonly property var player: players.find(p => p.isPlaying) ?? players.find(p => p.trackTitle) ?? null

    readonly property var battery: UPower.displayDevice
    readonly property int charge: Math.round((battery?.percentage ?? 0) * 100)
    readonly property bool charging: battery?.state === UPowerDeviceState.Charging

    function duration(seconds) {
        let m = Math.round(seconds / 60);
        return m >= 60 ? Math.floor(m / 60) + " h " + (m % 60) + " min" : m + " min";
    }
    readonly property string batteryText: {
        if (!battery?.ready) return "";
        if (battery.state === UPowerDeviceState.FullyCharged) return "Fully charged";
        if (charging) return battery.timeToFull > 0 ? duration(battery.timeToFull) + " until full" : "Charging";
        if (!UPower.onBattery) return "Plugged in";
        return battery.timeToEmpty > 0 ? duration(battery.timeToEmpty) + " left" : "On battery";
    }

    // Searching for devices uses power, so only while that page is open.
    readonly property bool searching: page === "bluetooth" && btOn && shown
    onSearchingChanged: if (adapter) adapter.discovering = searching

    function sinkName(node) { return node?.description || node?.nickname || node?.name || "No output"; }

    function deviceClicked(d) {
        if (d.connected) d.disconnect();
        else if (d.paired) d.connect();
        else if (d.pairing) d.cancelPair();
        else d.pair();
    }

    // ---- Power ----
    property string ask: ""             // "restart" or "off" while waiting for a yes
    onAskChanged: if (ask) askTimer.restart()
    Timer { id: askTimer; interval: 8000; onTriggered: root.ask = "" }
    function power(what) {
        Quickshell.execDetached(what === "lock" ? [Quickshell.env("HOME") + "/.config/quickshell/lock/lock.sh"]
            : ["systemctl", what === "sleep" ? "suspend" : what === "restart" ? "reboot" : "poweroff"]);
        close();
    }

    function close() {
        shown = false;
        quitTimer.start();
    }

    Component.onCompleted: shown = true
    Timer { id: quitTimer; interval: 200; onTriggered: Qt.quit() }

    IpcHandler {
        target: "control"
        function close(): void { root.close(); }
        function open(name: string): void { root.page = name; }
    }

    // ---- Wi-Fi, notifications and brightness have no live service: ask every few seconds ----
    Process {
        id: status
        running: true
        environment: ({ LC_ALL: "C.UTF-8" })
        command: ["sh", "-c",
            "nmcli radio wifi 2>/dev/null || echo disabled; cat $XDG_RUNTIME_DIR/notifications 2>/dev/null | grep . || echo off 0; brightnessctl -c backlight -e2 -m 2>/dev/null | head -n1 | cut -d, -f4 | grep . || echo none;"
            + "nmcli -t -f TYPE,NAME connection show --active | sed -n 's/^802-11-wireless://p' | head -n1"]
        stdout: StdioCollector {
            onStreamFinished: {
                let l = text.split("\n");
                if (l.length < 4) return;
                root.wifiOn = l[0] !== "disabled";
                root.dnd = l[1].startsWith("on");
                root.news = parseInt(l[1].split(" ")[1]) || 0;
                brightness.visible = l[2] !== "none";       // a separate monitor has no brightness to set
                if (!brightness.dragging && !brightnessSet.running) brightness.value = parseInt(l[2]) / 100 || 0;
                root.wifiName = l[3].replace(/\\(.)/g, "$1");
            }
        }
    }
    Timer { interval: 2000; running: true; repeat: true; onTriggered: if (!action.running) status.running = true }
    Process { id: action; onExited: status.running = true }
    function run(args) {
        if (action.running) return;
        action.command = args;
        action.running = true;
    }

    // One command at a time, always finishing on the latest value
    Process {
        id: brightnessSet
        property int want: -1
        property int sent: -1
        function send(percent) {
            want = percent;
            if (running || want === sent) return;
            sent = want;
            command = ["brightnessctl", "-c", "backlight", "-q", "-e2", "-n1200", "set", want + "%"];
            running = true;
        }
        onExited: Qt.callLater(() => { if (want !== sent) send(want); else sent = -1; })
    }

    // Lets headphones and speakers pair without a separate Bluetooth app
    Process {
        running: root.searching
        command: ["bluetoothctl", "--agent", "NoInputNoOutput"]
        stdinEnabled: true
        stdout: SplitParser {}
        onStarted: write("default-agent\n")
    }

    HyprlandFocusGrab { windows: [panel]; active: true; onCleared: root.close() }

    // ---- Building blocks ----
    component Label: Text {
        color: root.textColor
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font { family: "Outfit"; pixelSize: 12 }
    }
    component Glyph: Text {
        color: root.textColor
        font { family: "Symbols Nerd Font"; pixelSize: 16 }
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
    component Tap: MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
    }
    component Card: Rectangle {
        Layout.fillWidth: true
        radius: 16
        color: root.surface
        border { width: 1; color: root.hairline }
    }
    component RoundButton: Rectangle {
        id: rb
        property alias icon: rbGlyph.text
        property alias iconColor: rbGlyph.color
        property alias iconSize: rbGlyph.font.pixelSize
        property color fill: "transparent"
        signal clicked()
        implicitWidth: 30; implicitHeight: 30
        radius: width / 2
        color: rbTap.containsMouse && enabled ? (fill.a > 0 ? Qt.lighter(fill, 1.08) : root.surfaceHover) : fill
        opacity: enabled ? 1 : 0.35
        scale: rbTap.pressed ? 0.9 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        Behavior on color { ColorAnimation { duration: 160 } }
        Glyph { id: rbGlyph; anchors.centerIn: parent }
        Tap { id: rbTap; onClicked: rb.clicked() }
    }

    component Tile: Card {
        id: tile
        property string icon
        property string title
        property string detail
        property bool on: false
        property bool more: false
        signal toggled()
        signal opened()

        implicitHeight: 58
        Layout.preferredWidth: 1            // equal halves
        color: tileTap.containsMouse ? root.surfaceHover : root.surface
        scale: tileTap.pressed ? 0.97 : 1
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 160 } }
        Tap { id: tileTap; onClicked: tile.toggled() }

        RowLayout {
            anchors { fill: parent; leftMargin: 11; rightMargin: tile.more ? 5 : 11 }
            spacing: 10
            Rectangle {
                implicitWidth: 34; implicitHeight: 34; radius: 17
                color: tile.on ? root.accent : Qt.alpha(root.textColor, 0.1)
                Behavior on color { ColorAnimation { duration: 240 } }
                Glyph {
                    anchors.centerIn: parent
                    text: tile.icon
                    font.pixelSize: 17
                    color: tile.on ? root.bg : root.textColor
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Label { text: tile.title; font.weight: Font.DemiBold; Layout.fillWidth: true }
                Label { text: tile.detail; font.pixelSize: 12; color: root.muted; Layout.fillWidth: true }
            }
            RoundButton {
                visible: tile.more
                implicitWidth: 24; implicitHeight: 24
                icon: root.glyph(0xf0142); iconColor: root.muted
                onClicked: tile.opened()
            }
        }
    }

    // Thick slider with its icon inside the filled part
    component Slider: Item {
        id: slider
        property string icon
        property real value: 0
        property bool dim: false
        readonly property bool dragging: area.pressed && area.sliding
        signal moved(real to)
        signal iconClicked()

        Layout.fillWidth: true
        implicitHeight: 40

        ClippingRectangle {
            anchors.fill: parent
            radius: 14
            color: Qt.alpha(root.textColor, 0.09)
            Rectangle {
                id: fill
                height: parent.height
                width: slider.height + (parent.width - slider.height) * Math.max(0, Math.min(1, slider.value))
                radius: 14
                opacity: slider.dim ? 0.4 : 1
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: root.accent }
                    GradientStop { position: 1; color: Qt.lighter(root.accent, 1.12) }
                }
                Behavior on width { enabled: !slider.dragging; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 160 } }
            }
            Glyph {
                width: slider.height; height: slider.height
                text: slider.icon
                font.pixelSize: 18
                color: root.bg
            }
            Label {       // steps inside the filled part before that would touch it
                readonly property bool inside: fill.width > slider.width - width - 24
                x: inside ? fill.width - width - 14 : slider.width - width - 14
                anchors.verticalCenter: parent.verticalCenter
                text: Math.round(slider.value * 100) + "%"
                font { pixelSize: 12; weight: Font.DemiBold; features: { "tnum": 1 } }
                color: inside ? root.bg : root.muted
                Behavior on color { ColorAnimation { duration: 120 } }
            }
        }
        MouseArea {
            id: area
            property bool sliding: false
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            function go(x) { slider.moved(Math.max(0, Math.min(1, (x - slider.height / 2) / (width - slider.height)))); }
            onPressed: mouse => { sliding = mouse.x > slider.height; if (sliding) go(mouse.x); }
            onPositionChanged: mouse => { sliding = true; go(mouse.x); }
            onReleased: if (!sliding) slider.iconClicked()
            onWheel: wheel => slider.moved(Math.max(0, Math.min(1, slider.value + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))))
        }
    }

    component PowerButton: Rectangle {
        id: pb
        property string icon
        property string title
        property color tint: root.textColor
        signal clicked()
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 52
        radius: 12
        color: pbTap.containsMouse ? Qt.alpha(tint, 0.13) : "transparent"
        scale: pbTap.pressed ? 0.95 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        Behavior on color { ColorAnimation { duration: 160 } }
        Column {
            anchors.centerIn: parent
            spacing: 3
            Glyph { anchors.horizontalCenter: parent.horizontalCenter; text: pb.icon; color: pb.tint; font.pixelSize: 19 }
            Label { anchors.horizontalCenter: parent.horizontalCenter; text: pb.title; font { pixelSize: 12; weight: Font.Medium } }
        }
        Tap { id: pbTap; onClicked: pb.clicked() }
    }
    component PillButton: Rectangle {
        id: pill
        property alias title: pillText.text
        property color fill: Qt.alpha(root.textColor, 0.1)
        property alias ink: pillText.color
        signal clicked()
        implicitWidth: pillText.implicitWidth + 28; implicitHeight: 32
        radius: 16
        color: pillTap.containsMouse ? Qt.lighter(fill, 1.1) : fill
        Label { id: pillText; anchors.centerIn: parent; font.weight: Font.DemiBold }
        Tap { id: pillTap; onClicked: pill.clicked() }
    }

    component PageHeader: RowLayout {
        id: header
        property string title
        default property alias extra: slot.data
        Layout.fillWidth: true
        spacing: 8
        RoundButton { icon: root.glyph(0xf0141); iconSize: 20; onClicked: root.page = "main" }
        Label { text: header.title; font { pixelSize: 15; weight: Font.DemiBold } Layout.fillWidth: true }
        RowLayout { id: slot }
    }

    component ListRow: Rectangle {
        id: row
        property string icon
        property string title
        property string detail
        property bool on: false
        signal clicked()
        width: parent?.width ?? 0
        height: 46
        radius: 12
        color: rowTap.containsMouse ? root.surfaceHover : on ? Qt.alpha(root.accent, 0.12) : "transparent"
        Behavior on color { ColorAnimation { duration: 160 } }
        Tap { id: rowTap; onClicked: row.clicked() }
        RowLayout {
            anchors { fill: parent; leftMargin: 8; rightMargin: 14 }
            spacing: 10
            Rectangle {
                implicitWidth: 30; implicitHeight: 30; radius: 15
                color: row.on ? root.accent : Qt.alpha(root.textColor, 0.09)
                Glyph { anchors.centerIn: parent; text: row.icon; color: row.on ? root.bg : root.textColor }
            }
            Label { text: row.title; Layout.fillWidth: true; font.weight: row.on ? Font.DemiBold : Font.Normal }
            Label { text: row.detail; visible: text !== ""; font.pixelSize: 12; color: row.on ? root.accent : root.muted }
        }
    }

    component Page: ColumnLayout {
        property string name
        property int side: 1                // where it waits when hidden
        readonly property bool active: root.page === name
        width: pages.width
        x: active ? 0 : side * 48
        opacity: active ? 1 : 0
        visible: opacity > 0
        enabled: active
        spacing: 10
        Behavior on x { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 160 } }
    }

    PanelWindow {
        id: panel
        anchors { top: true; right: true }
        implicitWidth: 414
        implicitHeight: 690
        color: "transparent"
        mask: Region { item: card }
        WlrLayershell.namespace: "control-panel"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        RectangularShadow {
            anchors.fill: card
            radius: card.radius
            blur: 26
            offset.y: 6
            color: Qt.rgba(0, 0, 0, 0.45)
            opacity: card.opacity
            scale: card.scale
            transformOrigin: Item.TopRight
        }

        Rectangle {
            id: card
            anchors { right: parent.right; rightMargin: 7 }
            width: 370
            height: pages.height + 28
            y: root.shown ? 6 : -14
            opacity: root.shown ? 1 : 0
            scale: root.shown ? 1 : 0.96
            transformOrigin: Item.TopRight
            radius: 22
            clip: true
            color: Qt.alpha(root.panel, 0.94)      // the blur behind comes from Hyprland
            border { width: 1; color: Qt.alpha(root.textColor, 0.2) }
            focus: true
            Keys.onEscapePressed: root.ask ? root.ask = "" : root.page === "main" ? root.close() : root.page = "main"
            Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 160 } }
            Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

            Item {
                id: pages
                x: 14; y: 14
                width: parent.width - 28
                height: (root.page === "bluetooth" ? bluetoothPage : root.page === "output" ? outputPage : mainPage).implicitHeight

                // ---------------- Main ----------------
                Page {
                    id: mainPage
                    name: "main"
                    side: -1

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        rowSpacing: 8
                        columnSpacing: 8
                        Tile {
                            icon: root.glyph(root.wifiOn ? 0xf05a9 : 0xf05aa)
                            title: "Wi-Fi"
                            detail: !root.wifiOn ? "Off" : root.wifiName || "No network"
                            on: root.wifiOn
                            more: true
                            onToggled: root.run(["nmcli", "radio", "wifi", root.wifiOn ? "off" : "on"])
                            onOpened: {
                                Quickshell.execDetached([Quickshell.env("HOME") + "/.config/quickshell/wifi/toggle.sh"]);
                                root.close();
                            }
                        }
                        Tile {
                            icon: root.glyph(root.btConnected.length ? 0xf00b1 : root.btOn ? 0xf00af : 0xf00b2)
                            title: "Bluetooth"
                            detail: !root.adapter ? "Not available" : !root.btOn ? "Off"
                                : root.btConnected.length > 1 ? root.btConnected.length + " devices"
                                : root.btConnected[0]?.name ?? "On"
                            on: root.btOn
                            more: true
                            onToggled: if (root.adapter) root.adapter.enabled = !root.btOn
                            onOpened: root.page = "bluetooth"
                        }
                        Tile {
                            icon: root.glyph(root.dnd ? 0xf009b : 0xf009a)
                            title: "Notifications"
                            detail: root.dnd ? "Silent" : root.news ? root.news + " new" : "On"
                            more: true
                            on: !root.dnd
                            onToggled: root.run([root.notes, "quiet"])
                            onOpened: { Quickshell.execDetached(["sh", "-c", 'sleep 0.25; exec "$1"', "sh", root.notes]); root.close(); }
                        }
                        Tile {
                            readonly property bool live: root.mic?.audio ? !root.mic.audio.muted : false
                            icon: root.glyph(live ? 0xf036c : 0xf036d)
                            title: "Microphone"
                            detail: !root.mic ? "Not available" : live ? "On" : "Muted"
                            on: live
                            onToggled: if (root.mic?.audio) root.mic.audio.muted = live
                        }
                    }

                    Card {
                        implicitHeight: sliders.implicitHeight + 24
                        ColumnLayout {
                            id: sliders
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                            spacing: 8
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Slider {
                                    value: root.sink?.audio?.volume ?? 0
                                    dim: root.sink?.audio?.muted ?? true
                                    icon: root.glyph(dim ? 0xf0581 : value < 0.34 ? 0xf057f : value < 0.67 ? 0xf0580 : 0xf057e)
                                    onMoved: to => {
                                        if (!root.sink?.audio) return;
                                        root.sink.audio.muted = false;
                                        root.sink.audio.volume = to;
                                    }
                                    onIconClicked: if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted
                                }
                                RoundButton {
                                    icon: root.glyph(0xf0142); iconColor: root.muted
                                    onClicked: root.page = "output"
                                }
                            }
                            Slider {
                                id: brightness
                                Layout.rightMargin: 36      // lines up with the sound slider
                                icon: root.glyph(0xf05a8)
                                onMoved: to => {
                                    value = Math.max(0.02, to);     // never fully dark
                                    brightnessSet.send(Math.round(value * 100));
                                }
                            }
                        }
                    }

                    // Music, over a blurred copy of its cover
                    ClippingRectangle {
                        id: music
                        visible: root.player !== null
                        Layout.fillWidth: true
                        implicitHeight: 84
                        radius: 16
                        color: root.surface

                        Image {
                            id: cover
                            anchors.fill: parent
                            source: root.player?.trackArtUrl ?? ""
                            sourceSize.width: 160
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            visible: false
                        }
                        MultiEffect {
                            anchors.fill: parent
                            source: cover
                            visible: cover.status === Image.Ready
                            blurEnabled: true
                            blur: 1
                            blurMax: 48
                            autoPaddingEnabled: false
                        }
                        Rectangle {
                            anchors.fill: parent
                            visible: cover.status === Image.Ready
                            color: Qt.alpha(root.bg, 0.66)
                        }

                        RowLayout {
                            anchors { fill: parent; leftMargin: 12; rightMargin: 10; bottomMargin: 3 }
                            spacing: 12
                            ClippingRectangle {
                                implicitWidth: 54; implicitHeight: 54
                                radius: 11
                                color: Qt.alpha(root.textColor, 0.1)
                                Glyph { anchors.centerIn: parent; text: root.glyph(0xf075a); font.pixelSize: 22; color: root.muted }
                                Image {
                                    anchors.fill: parent
                                    source: root.player?.trackArtUrl ?? ""
                                    sourceSize.width: 160
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Label { text: root.player?.trackTitle || "Nothing playing"; font { pixelSize: 13; weight: Font.DemiBold } Layout.fillWidth: true }
                                Label { text: root.player?.trackArtist || root.player?.identity || ""; font.pixelSize: 12; color: Qt.alpha(root.textColor, 0.72); Layout.fillWidth: true }
                            }
                            RowLayout {
                                spacing: 2
                                RoundButton {
                                    icon: root.glyph(0xf04ae); iconSize: 18
                                    enabled: root.player?.canGoPrevious ?? false
                                    onClicked: root.player.previous()
                                }
                                RoundButton {
                                    implicitWidth: 36; implicitHeight: 36
                                    fill: root.textColor
                                    icon: root.glyph(root.player?.isPlaying ? 0xf03e4 : 0xf040a); iconSize: 19; iconColor: root.bg
                                    enabled: root.player?.canTogglePlaying ?? false
                                    onClicked: root.player.togglePlaying()
                                }
                                RoundButton {
                                    icon: root.glyph(0xf04ad); iconSize: 18
                                    enabled: root.player?.canGoNext ?? false
                                    onClicked: root.player.next()
                                }
                            }
                        }

                        // Progress
                        Rectangle {
                            visible: (root.player?.lengthSupported ?? false) && root.player.length > 0
                            anchors { left: parent.left; bottom: parent.bottom }
                            height: 3
                            color: root.accent
                            width: visible ? parent.width * Math.min(1, root.player.position / root.player.length) : 0
                        }
                        Timer {     // position is only worked out when asked for
                            interval: 1000; repeat: true
                            running: root.player?.isPlaying ?? false
                            onTriggered: root.player.positionChanged()
                        }
                    }

                    // Battery and power mode
                    Card {
                        implicitHeight: power.implicitHeight + 24
                        ColumnLayout {
                            id: power
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                            spacing: 11
                            RowLayout {
                                visible: root.battery?.isPresent ?? false       // not on a desktop computer
                                Layout.fillWidth: true
                                Layout.leftMargin: 2
                                Layout.rightMargin: 2
                                spacing: 10
                                Label {
                                    text: root.charge + "%"
                                    font { pixelSize: 22; weight: Font.Bold; features: { "tnum": 1 } }
                                }
                                Label { text: root.batteryText; font.pixelSize: 12; color: root.muted; Layout.fillWidth: true; Layout.topMargin: 5 }
                                Glyph { visible: root.charging; text: root.glyph(0xf0241); color: root.green; font.pixelSize: 15 }
                                Row {       // battery outline that fills to the charge
                                    spacing: 2
                                    Rectangle {
                                        width: 36; height: 18; radius: 6
                                        color: "transparent"
                                        border { width: 1.5; color: Qt.alpha(root.textColor, 0.4) }
                                        Rectangle {
                                            x: 3; y: 3
                                            height: 12; radius: 3.5
                                            width: Math.max(4, 30 * root.charge / 100)
                                            color: root.charging ? root.green : root.charge <= 20 ? root.red : root.accent
                                        }
                                    }
                                    Rectangle { width: 2.5; height: 7; radius: 1.2; anchors.verticalCenter: parent.verticalCenter; color: Qt.alpha(root.textColor, 0.4) }
                                }
                            }
                            // Power modes with a sliding highlight
                            Rectangle {
                                id: modes
                                Layout.fillWidth: true
                                implicitHeight: 34
                                radius: 12
                                color: Qt.alpha(root.textColor, 0.07)
                                readonly property var list: [
                                    { name: "Saver", icon: 0xf032a, profile: PowerProfile.PowerSaver },
                                    { name: "Balanced", icon: 0xf05d1, profile: PowerProfile.Balanced }
                                ].concat(PowerProfiles.hasPerformanceProfile
                                    ? [{ name: "Performance", icon: 0xf04c5, profile: PowerProfile.Performance }] : [])
                                readonly property int current: list.findIndex(m => m.profile === PowerProfiles.profile)
                                readonly property real cell: (width - 6) / list.length

                                Rectangle {
                                    x: 3 + modes.cell * Math.max(0, modes.current)
                                    y: 3
                                    width: modes.cell; height: parent.height - 6
                                    radius: 9
                                    color: root.accent
                                    Behavior on x { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                                }
                                Repeater {
                                    model: modes.list
                                    Item {
                                        id: mode
                                        required property var modelData
                                        required property int index
                                        readonly property color ink: index === modes.current ? root.bg : root.textColor
                                        x: 3 + modes.cell * index
                                        width: modes.cell; height: modes.height
                                        Row {
                                            anchors.centerIn: parent
                                            spacing: 5
                                            Glyph { text: root.glyph(mode.modelData.icon); font.pixelSize: 13; color: mode.ink; anchors.verticalCenter: parent.verticalCenter }
                                            Label { text: mode.modelData.name; font { pixelSize: 12; weight: Font.DemiBold } color: mode.ink; anchors.verticalCenter: parent.verticalCenter }
                                        }
                                        Tap { onClicked: PowerProfiles.profile = mode.modelData.profile }
                                    }
                                }
                            }
                        }
                    }

                    // Lock, sleep, restart, power off; the last two ask first
                    Card {
                        implicitHeight: 62
                        RowLayout {
                            anchors { fill: parent; margins: 5 }
                            spacing: 2
                            opacity: root.ask ? 0 : 1
                            visible: opacity > 0
                            enabled: !root.ask
                            Behavior on opacity { NumberAnimation { duration: 160 } }
                            PowerButton { icon: root.glyph(0xf033e); title: "Lock"; onClicked: root.power("lock") }
                            PowerButton { icon: root.glyph(0xf0594); title: "Sleep"; onClicked: root.power("sleep") }
                            PowerButton { icon: root.glyph(0xf0709); title: "Restart"; onClicked: root.ask = "restart" }
                            PowerButton { icon: root.glyph(0xf0425); title: "Power off"; tint: root.red; onClicked: root.ask = "off" }
                        }
                        RowLayout {
                            anchors { fill: parent; leftMargin: 16; rightMargin: 14 }
                            spacing: 8
                            opacity: root.ask ? 1 : 0
                            visible: opacity > 0
                            enabled: root.ask !== ""
                            Behavior on opacity { NumberAnimation { duration: 160 } }
                            Connections { target: root; function onAskChanged() { if (root.ask) question.what = root.ask; } }
                            Label {
                                id: question
                                property string what: "off"
                                text: what === "restart" ? "Restart now?" : "Power off now?"
                                font { pixelSize: 14; weight: Font.DemiBold }
                                Layout.fillWidth: true
                            }
                            PillButton { title: "Cancel"; onClicked: root.ask = "" }
                            PillButton {
                                title: question.what === "restart" ? "Restart" : "Power off"
                                fill: root.red; ink: root.bg
                                onClicked: root.power(root.ask)
                            }
                        }
                    }
                }

                // ---------------- Bluetooth ----------------
                Page {
                    id: bluetoothPage
                    name: "bluetooth"
                    PageHeader {
                        title: "Bluetooth"
                        Rectangle {
                            implicitWidth: 40; implicitHeight: 23; radius: 11.5
                            color: root.btOn ? root.accent : Qt.alpha(root.textColor, 0.16)
                            Behavior on color { ColorAnimation { duration: 160 } }
                            Rectangle {
                                x: root.btOn ? 20 : 3; y: 3
                                width: 17; height: 17; radius: 8.5
                                color: root.btOn ? root.bg : root.textColor
                                Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                            }
                            Tap { onClicked: if (root.adapter) root.adapter.enabled = !root.btOn }
                        }
                    }
                    Card {
                        implicitHeight: Math.max(120, Math.min(330, btList.implicitHeight + 12))
                        clip: true
                        Label {
                            anchors.centerIn: parent
                            visible: !root.btOn || !root.btDevices.length
                            text: !root.adapter ? "No Bluetooth adapter found" : !root.btOn ? "Bluetooth is off" : "Looking for devices…"
                            color: root.muted
                        }
                        Flickable {
                            anchors { fill: parent; margins: 6 }
                            visible: root.btOn
                            contentHeight: btList.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds
                            clip: true
                            Column {
                                id: btList
                                width: parent.width
                                spacing: 2
                                Repeater {
                                    model: root.btOn ? root.btDevices : []
                                    ListRow {
                                        required property var modelData
                                        readonly property string kind: modelData.icon
                                        icon: root.glyph(/head|audio/.test(kind) ? 0xf02cb : /phone/.test(kind) ? 0xf011c
                                            : /keyboard/.test(kind) ? 0xf030c : /mouse/.test(kind) ? 0xf037d
                                            : /computer/.test(kind) ? 0xf0322 : 0xf00af)
                                        title: modelData.name
                                        on: modelData.connected
                                        detail: modelData.pairing ? "Pairing…"
                                            : modelData.state === BluetoothDeviceState.Connecting ? "Connecting…"
                                            : modelData.state === BluetoothDeviceState.Disconnecting ? "Disconnecting…"
                                            : modelData.connected ? (modelData.batteryAvailable ? Math.round(modelData.battery * 100) + "%" : "Connected")
                                            : modelData.paired ? "Saved" : ""
                                        onClicked: root.deviceClicked(modelData)
                                        Connections {       // a freshly paired device should just start working
                                            target: modelData
                                            function onPairedChanged() {
                                                if (!modelData.paired) return;
                                                modelData.trusted = true;
                                                modelData.connect();
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Label {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        visible: root.btOn
                        text: "Click a device to connect or disconnect"
                        font.pixelSize: 12
                        color: root.muted
                    }
                }

                // ---------------- Sound output ----------------
                Page {
                    id: outputPage
                    name: "output"
                    PageHeader { title: "Play sound on" }
                    Card {
                        implicitHeight: outList.implicitHeight + 12
                        Column {
                            id: outList
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
                            spacing: 2
                            Repeater {
                                model: root.sinks
                                ListRow {
                                    required property var modelData
                                    icon: root.glyph(/bluez/.test(modelData.name) ? 0xf02cb : /hdmi/i.test(modelData.name) ? 0xf0379 : 0xf04c3)
                                    title: root.sinkName(modelData)
                                    on: modelData === root.sink
                                    detail: on ? "In use" : ""
                                    onClicked: Pipewire.preferredDefaultAudioSink = modelData
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
