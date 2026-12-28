import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts

ShellRoot {
    id: root

    // ---- Theme (matches waybar/style.css) ----
    readonly property color bg: theme.colors?.bg ?? "#1a1b26"
    readonly property color panel: Qt.tint(bg, Qt.alpha(textPrimary, 0.06))    // one step lighter than windows, so a panel stands out from them
    readonly property color bgRaised: theme.colors?.raised ?? "#202130"
    readonly property color bgHover: theme.colors?.hover ?? "#292a35"
    readonly property color line: theme.colors?.line ?? "#353748"
    readonly property color textPrimary: theme.colors?.text ?? "#c6d0f5"
    readonly property color textMuted: theme.colors?.muted ?? "#8f93b3"
    readonly property color lavender: theme.colors?.accent2 ?? "#babbf1"
    readonly property color accent: theme.colors?.accent ?? "#99d1db"
    readonly property color errorColor: theme.colors?.red ?? "#e78284"
    readonly property string iconFont: "Symbols Nerd Font"
    readonly property string textFont: "Outfit"
    readonly property color surface: Qt.alpha(textPrimary, 0.06)
    readonly property color surfaceHover: Qt.alpha(textPrimary, 0.11)
    readonly property color hairline: Qt.alpha(textPrimary, 0.08)

    FileView {
        path: Quickshell.env("HOME") + "/.config/theme/current.json"
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        printErrors: false           // no theme yet: the defaults above apply
        JsonAdapter { id: theme; property var colors: null }
    }

    // ---- State ----
    property string device: ""
    property bool radioOn: true
    property var current: null        // connected network, or null
    property var networks: []         // every other network, strongest first
    property var pendingNetworks: null
    property var saved: []            // names of saved Wi-Fi profiles
    property string expanded: ""      // SSID whose password field is open
    property string busySSID: ""      // SSID being connected
    property string rowError: ""
    property string message: ""
    property string action: ""
    readonly property bool scanning: scanProcess.running
    readonly property bool busy: actionProcess.running

    // Applying results rebuilds the rows, which would wipe a half-typed
    // password, so hold them until the password field closes.
    onExpandedChanged: {
        if (expanded === "" && pendingNetworks) {
            networks = pendingNetworks;
            pendingNetworks = null;
        }
    }

    function icon(code) {
        return String.fromCodePoint(code);
    }

    // Same arcs as the bar; weaker networks are fainter.
    function signalOpacity(signal) {
        return signal >= 60 ? 1 : signal >= 40 ? 0.75 : signal >= 20 ? 0.55 : 0.35;
    }

    // Split one line of `nmcli -t` output, honouring its \: and \\ escapes.
    function splitFields(text) {
        let fields = [""];
        for (let i = 0; i < text.length; i++) {
            if (text[i] === "\\" && i + 1 < text.length)
                fields[fields.length - 1] += text[++i];
            else if (text[i] === ":")
                fields.push("");
            else
                fields[fields.length - 1] += text[i];
        }
        return fields;
    }

    function scan(rescan) {
        if (scanProcess.running) {
            scanProcess.again = true;
            return;
        }
        scanProcess.rescan = rescan;
        scanProcess.running = true;
    }

    function parseScan(output) {
        let radio = "", dev = "", profiles = [], active = null;
        let found = new Map();

        for (let line of output.split("\n")) {
            let f = splitFields(line);
            if (f[0] === "R") {
                radio = f[1];
            } else if (f[0] === "D" && f[2] === "wifi" && !dev) {
                dev = f[1];
            } else if (f[0] === "S" && f[1] === "802-11-wireless") {
                profiles.push(f[2]);
            } else if (f[0] === "N" && f[4]) {
                let n = {
                    ssid: f[4],
                    signal: parseInt(f[2]) || 0,
                    security: f[3] === "--" ? "" : f[3]
                };
                if (f[1] === "*")
                    active = n;
                let old = found.get(n.ssid);
                if (!old || n.signal > old.signal)
                    found.set(n.ssid, n);
            }
        }

        radioOn = radio !== "disabled";
        device = dev;
        saved = profiles;
        current = active;

        if (radio === "")
            message = "NetworkManager isn't responding";
        else if (dev === "")
            message = "";

        if (active)
            found.delete(active.ssid);
        let list = Array.from(found.values()).sort((a, b) => b.signal - a.signal);

        if (expanded !== "")
            pendingNetworks = list;
        else
            networks = list;
    }

    function run(args, name) {
        if (actionProcess.running)
            return;
        message = "";
        action = name;
        actionProcess.command = args;
        actionProcess.running = true;
    }

    function connectTo(ssid, password) {
        if (busy)
            return;
        rowError = "";
        busySSID = ssid;
        let args = ["nmcli", "--wait", "20", "device", "wifi", "connect", ssid];
        if (password)
            args.push("password", password);
        if (device)
            args.push("ifname", device);
        run(args, "connect");
    }

    function rowClicked(net) {
        if (busy)
            return;
        rowError = "";
        message = "";
        if (expanded === net.ssid) {
            expanded = "";
        } else if (net.security === "" || saved.includes(net.ssid)) {
            expanded = "";
            connectTo(net.ssid, "");
        } else if (net.security.includes("802.1X")) {
            expanded = "";
            message = net.ssid + " needs a username. Set it up in nm-connection-editor.";
        } else {
            expanded = net.ssid;
        }
    }

    function actionFinished(exitCode, output) {
        let ssid = busySSID;
        busySSID = "";
        let text = output.trim().split("\n").pop().replace(/^Error:\s*/, "");

        if (exitCode === 0) {
            if (action === "connect")
                expanded = "";
            if (action === "radio")
                radioTimer.restart();   // the adapter needs a moment to wake
            scan("no");
            return;
        }

        if (action !== "connect") {
            message = text || "Something went wrong";
        } else if (/secrets were required|802-11-wireless-security|password/i.test(text)) {
            expanded = ssid;
            rowError = "Wrong or missing password";
        } else if (expanded === ssid) {
            rowError = text || "Couldn't connect";
        } else {
            message = "Couldn't connect to " + ssid + (text ? ": " + text : "");
        }
        scan("no");
    }

    function close() {
        card.shown = false;
        quitTimer.start();
    }

    Component.onCompleted: {
        scan("no");              // cached results straight away...
        scanProcess.again = true; // ...then a real scan
        card.shown = true;
    }

    Timer { id: quitTimer; interval: 200; onTriggered: Qt.quit() }
    Timer { id: radioTimer; interval: 2500; onTriggered: root.scan("yes") }

    Process {
        id: scanProcess
        property string rescan: "no"
        property bool again: false

        environment: ({ LC_ALL: "C.UTF-8" })
        command: ["sh", "-c",
            "echo \"R:$(nmcli radio wifi)\";"
            + "nmcli -t -f DEVICE,TYPE device | sed 's/^/D:/';"
            + "nmcli -t -f TYPE,NAME connection show | sed 's/^/S:/';"
            + "nmcli -t -f IN-USE,SIGNAL,SECURITY,SSID device wifi list --rescan \"$1\" | sed 's/^/N:/'",
            "sh", rescan]
        stdout: StdioCollector { id: scanOut }
        onExited: {
            root.parseScan(scanOut.text);
            if (again) {
                again = false;
                Qt.callLater(root.scan, "yes");
            }
        }
    }

    Process {
        id: actionProcess
        environment: ({ LC_ALL: "C.UTF-8" })
        stdout: StdioCollector { id: actionOut }
        stderr: StdioCollector { id: actionErr }
        onExited: exitCode => root.actionFinished(exitCode, actionErr.text || actionOut.text)
    }

    HyprlandFocusGrab {
        windows: [panel]
        active: true
        onCleared: root.close()
    }

    // ---- Small building blocks ----
    component Glyph: Text {
        font.family: root.iconFont
        font.pixelSize: 14
        font.bold: true
        color: root.lavender
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    component IconButton: Rectangle {
        id: iconButton
        property alias glyph: glyphText.text
        property alias glyphColor: glyphText.color
        signal clicked()

        implicitWidth: 30
        implicitHeight: 30
        radius: width / 2
        color: iconMouse.containsMouse && enabled ? root.surfaceHover : "transparent"
        opacity: enabled ? 1 : 0.4
        Behavior on color { ColorAnimation { duration: 160 } }

        Glyph { id: glyphText; anchors.centerIn: parent; font.pixelSize: 15 }
        MouseArea {
            id: iconMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: iconButton.clicked()
        }
    }

    component PillButton: Rectangle {
        id: pill
        property alias text: pillText.text
        property color tint: root.accent
        signal clicked()

        implicitWidth: pillText.implicitWidth + 24
        implicitHeight: 28
        radius: 14
        color: Qt.alpha(tint, pillMouse.containsMouse && enabled ? 0.25 : 0.12)
        opacity: enabled ? 1 : 0.45
        Behavior on color { ColorAnimation { duration: 160 } }

        Text {
            font.family: root.textFont
            id: pillText
            anchors.centerIn: parent
            color: pill.tint
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }
        MouseArea {
            id: pillMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pill.clicked()
        }
    }

    PanelWindow {
        id: panel

        anchors.top: true
        anchors.right: true
        implicitWidth: 390
        implicitHeight: 560
        color: "transparent"
        mask: Region { item: card }

        WlrLayershell.namespace: "wifi-panel"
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
            property bool shown: false

            anchors { right: parent.right; rightMargin: 7 }     // lines up with the battery module
            width: 346
            height: content.implicitHeight + 28
            y: shown ? 6 : -14
            opacity: shown ? 1 : 0
            scale: shown ? 1 : 0.96
            transformOrigin: Item.TopRight
            color: Qt.alpha(root.panel, 0.94)      // the blur behind comes from Hyprland
            border { width: 1; color: Qt.alpha(root.textPrimary, 0.2) }
            radius: 22
            clip: true
            focus: true
            Keys.onEscapePressed: root.close()

            Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 160 } }
            Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

            ColumnLayout {
                id: content
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                spacing: 11

                // Header
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    spacing: 8

                    Text {
                        font.family: root.textFont
                        text: "Wi-Fi"
                        color: root.textPrimary
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                    }

                    IconButton {
                        visible: root.device !== ""
                        glyph: root.icon(0xf0450)
                        enabled: root.radioOn && !root.scanning
                        onClicked: { root.message = ""; root.scan("yes"); }
                    }

                    Rectangle {
                        id: radioSwitch
                        visible: root.device !== "" || !root.radioOn
                        implicitWidth: 40
                        implicitHeight: 23
                        radius: 11.5
                        color: root.radioOn ? root.accent : Qt.alpha(root.textPrimary, 0.16)
                        opacity: root.busy ? 0.5 : 1
                        Behavior on color { ColorAnimation { duration: 160 } }

                        Rectangle {
                            width: 17; height: 17; radius: 8.5
                            y: 3
                            x: root.radioOn ? 20 : 3
                            color: root.radioOn ? root.bg : root.textPrimary
                            Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.expanded = "";
                                root.run(["nmcli", "radio", "wifi", root.radioOn ? "off" : "on"], "radio");
                            }
                        }
                    }
                }

                // Divider that doubles as the scan indicator
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 2
                    radius: 1
                    color: root.hairline
                    clip: true

                    Rectangle {
                        id: sweep
                        width: 80
                        height: parent.height
                        radius: 1
                        color: root.accent
                        visible: root.scanning || root.busy
                        NumberAnimation on x {
                            running: sweep.visible
                            loops: Animation.Infinite
                            from: -80; to: 318
                            duration: 1100
                            easing.type: Easing.InOutQuad
                        }
                    }
                }

                Text {
                    font.family: root.textFont
                    visible: root.message !== ""
                    text: root.message
                    textFormat: Text.PlainText
                    color: root.errorColor
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }

                // Current connection
                Rectangle {
                    visible: root.radioOn && root.current !== null
                    Layout.fillWidth: true
                    implicitHeight: 62
                    radius: 16
                    color: Qt.alpha(root.accent, 0.12)
                    border { width: 1; color: Qt.alpha(root.accent, 0.18) }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        spacing: 12

                        Rectangle {
                            implicitWidth: 38; implicitHeight: 38; radius: 19
                            color: root.accent
                            Glyph {
                                anchors.centerIn: parent
                                text: root.icon(0xf1eb)
                                color: root.bg
                                font.pixelSize: 17
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                font.family: root.textFont
                                text: root.current?.ssid ?? ""
                                textFormat: Text.PlainText
                                color: root.textPrimary
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            Text {
                                font.family: root.textFont
                                text: "Connected · " + (root.current?.signal ?? 0) + "%"
                                color: root.accent
                                font.pixelSize: 12
                            }
                        }
                        PillButton {
                            text: "Disconnect"
                            tint: root.errorColor
                            enabled: !root.busy && root.device !== ""
                            onClicked: root.run(["nmcli", "device", "disconnect", root.device], "disconnect")
                        }
                    }
                }

                Text {
                    font.family: root.textFont
                    visible: !root.radioOn || root.networks.length === 0
                    text: !root.radioOn ? "Wi-Fi is off"
                        : root.device === "" && !root.scanning ? "This computer has no Wi-Fi card, or it is unplugged"
                        : root.scanning ? "Looking for networks…"
                        : root.current ? "No other networks nearby" : "No networks nearby"
                    color: root.textMuted
                    font.pixelSize: 12
                    horizontalAlignment: Text.AlignHCenter
                    Layout.fillWidth: true
                    Layout.topMargin: 10
                    Layout.bottomMargin: 10
                }

                // Other networks
                Flickable {
                    visible: root.radioOn && root.networks.length > 0
                    Layout.fillWidth: true
                    implicitHeight: Math.min(rows.implicitHeight, 300)
                    contentHeight: rows.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true
                    ScrollBar.vertical: ScrollBar {
                        policy: rows.implicitHeight > 300 ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
                        width: 4
                        padding: 0
                        contentItem: Rectangle { radius: 2; color: root.line }
                    }

                    Column {
                        id: rows
                        width: parent.width - (implicitHeight > 300 ? 8 : 0)
                        spacing: 2

                        Repeater {
                            model: root.networks

                            Rectangle {
                                id: row
                                required property var modelData
                                readonly property bool open: root.expanded === modelData.ssid
                                readonly property bool connecting: root.busySSID === modelData.ssid

                                width: rows.width
                                height: open ? 42 + form.implicitHeight + 12 : 42
                                radius: 12
                                clip: true
                                color: open ? root.surface
                                    : rowMouse.containsMouse || connecting ? root.surfaceHover : "transparent"
                                Behavior on color { ColorAnimation { duration: 160 } }
                                Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                                onOpenChanged: {
                                    if (open) {
                                        password.forceActiveFocus();
                                    } else {
                                        password.clear();
                                        card.forceActiveFocus();
                                    }
                                }

                                RowLayout {
                                    width: parent.width
                                    height: 42
                                    spacing: 12

                                    Glyph {
                                        Layout.leftMargin: 10
                                        text: root.icon(0xf1eb)
                                        opacity: root.signalOpacity(row.modelData.signal)
                                    }
                                    Text {
                                        font.family: root.textFont
                                        text: row.modelData.ssid
                                        textFormat: Text.PlainText
                                        color: root.textPrimary
                                        font.pixelSize: 13
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                    Text {
                                        font.family: root.textFont
                                        visible: text !== ""
                                        text: row.connecting ? "Connecting…"
                                            : root.saved.includes(row.modelData.ssid) ? "Saved" : ""
                                        color: row.connecting ? root.accent : root.textMuted
                                        font.pixelSize: 12
                                    }
                                    Glyph {
                                        Layout.rightMargin: 10
                                        Layout.preferredWidth: 12
                                        text: row.modelData.security ? root.icon(0xf033e) : ""
                                        color: root.textMuted
                                        font.pixelSize: 12
                                    }
                                }

                                MouseArea {
                                    id: rowMouse
                                    width: parent.width
                                    height: 42
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.rowClicked(row.modelData)
                                }

                                ColumnLayout {
                                    id: form
                                    visible: row.open
                                    x: 10
                                    y: 42
                                    width: parent.width - 20
                                    spacing: 6

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        TextField {
                                            font.family: root.textFont
                                            id: password
                                            property bool reveal: false

                                            Layout.fillWidth: true
                                            implicitHeight: 34
                                            leftPadding: 12
                                            rightPadding: 30
                                            verticalAlignment: TextInput.AlignVCenter
                                            placeholderText: "Password"
                                            placeholderTextColor: root.textMuted
                                            echoMode: reveal ? TextInput.Normal : TextInput.Password
                                            readOnly: root.busy
                                            color: root.textPrimary
                                            selectionColor: root.accent
                                            selectedTextColor: root.bg
                                            font.pixelSize: 12
                                            onAccepted: if (text !== "") root.connectTo(row.modelData.ssid, text)
                                            Keys.onEscapePressed: root.expanded = ""

                                            background: Rectangle {
                                                radius: 11
                                                color: Qt.alpha(root.textPrimary, 0.06)
                                                border.width: 1
                                                border.color: root.rowError ? root.errorColor
                                                    : password.activeFocus ? root.accent : root.hairline
                                            }

                                            IconButton {
                                                anchors.right: parent.right
                                                anchors.rightMargin: 2
                                                anchors.verticalCenter: parent.verticalCenter
                                                implicitWidth: 24
                                                implicitHeight: 24
                                                glyph: root.icon(password.reveal ? 0xf0209 : 0xf0208)
                                                glyphColor: root.textMuted
                                                onClicked: password.reveal = !password.reveal
                                            }
                                        }
                                        PillButton {
                                            implicitHeight: 34
                                            text: "Connect"
                                            enabled: !root.busy && password.text !== ""
                                            onClicked: root.connectTo(row.modelData.ssid, password.text)
                                        }
                                    }
                                    Text {
                                        font.family: root.textFont
                                        visible: root.rowError !== ""
                                        text: root.rowError
                                        textFormat: Text.PlainText
                                        color: root.errorColor
                                        font.pixelSize: 12
                                        wrapMode: Text.Wrap
                                        Layout.fillWidth: true
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
