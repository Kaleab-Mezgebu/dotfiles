import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

ShellRoot {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string script: home + "/.config/theme/theme.py"
    readonly property var categoryColors: ({
        All: "#c6d0f5", Red: "#f0868c", Coral: "#f79b83", Orange: "#f2a65e", Gold: "#e6c85c", Lime: "#bfd860",
        Green: "#7fcf7c", Mint: "#6fdcae", Teal: "#4fcdd0", Sky: "#6cc6f5", Blue: "#86a8f7",
        Indigo: "#9a90f5", Purple: "#c795f2", Pink: "#f29ccb", Mono: "#b5b8c0"
    })

    property var library: []
    property var items: []              // library filtered by category
    property var categories: ["All"]
    property string category: "All"
    property int index: 0
    property string scanText: ""
    property bool shown: false
    property bool applying: false
    property bool leaving: false

    readonly property var selected: items[index] ?? null
    readonly property var palette: selected?.colors ?? null

    // The whole screen wears the selected wallpaper's colours.
    property color bg: palette?.bg ?? "#1a1b26"
    property color hover: palette?.hover ?? "#292a35"
    property color textColor: palette?.text ?? "#c6d0f5"
    property color muted: palette?.muted ?? "#8f93b3"
    property color accent: palette?.accent ?? "#99d1db"
    Behavior on bg { ColorAnimation { duration: 320 } }
    Behavior on hover { ColorAnimation { duration: 320 } }
    Behavior on textColor { ColorAnimation { duration: 320 } }
    Behavior on muted { ColorAnimation { duration: 320 } }
    Behavior on accent { ColorAnimation { duration: 320 } }

    function setLibrary(list) {
        let keep = selected?.path;
        if (!keep) {                    // just opened: start on the theme in use
            try { keep = JSON.parse(current.text()).path; } catch (e) {}
        }
        library = list;
        categories = Object.keys(categoryColors)
            .filter(c => c === "All" || list.some(i => i.category === c));
        filter(category, keep);
    }

    function filter(name, keepPath) {
        category = name;
        let list = name === "All" ? library : library.filter(i => i.category === name);
        let at = Math.max(0, list.findIndex(i => i.path === keepPath));
        carousel.jump(at);              // no long scroll across a new list
        items = list;
        index = at;
    }

    function move(step) {
        if (!applying && items.length)
            index = Math.max(0, Math.min(items.length - 1, index + step));
    }

    function nextCategory(step) {
        if (applying)
            return;
        let n = categories.length;
        filter(categories[(categories.indexOf(category) + step + n) % n], selected?.path);
    }

    function apply() {
        if (!selected || applying)
            return;
        applying = true;
        Quickshell.execDetached(["python3", script, "apply", selected.path]);
        shown = false;
        leaving = true;
        quitTimer.start();
    }

    function close() {
        shown = false;
        leaving = true;
        quitTimer.start();
    }

    Component.onCompleted: {
        shown = true;
        scan.running = true;
    }

    Timer { id: quitTimer; interval: 520; onTriggered: Qt.quit() }

    IpcHandler {
        target: "switcher"
        function close(): void { root.close(); }
        // Handy for scripts and testing
        function step(n: int): void { root.move(n); }
        function category(name: string): void { root.filter(name, ""); }
        function apply(): void { root.apply(); }
    }

    FileView {
        path: root.home + "/.config/theme/current.json"
        id: current
        blockLoading: true
        printErrors: false
    }

    FileView {
        path: (Quickshell.env("XDG_CACHE_HOME") || root.home + "/.cache") + "/theme-switcher/library.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.setLibrary(JSON.parse(text()).items)
    }

    // Picks up wallpapers added since last time
    Process {
        id: scan
        command: ["nice", "-n", "10", "python3", root.script, "index"]
        stdout: SplitParser { onRead: line => root.scanText = "Reading new wallpapers  " + line }
        onExited: root.scanText = ""
    }

    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "theme-switcher"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.applying ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive

        Item {
            id: stage
            anchors.fill: parent
            focus: true

            Keys.onPressed: event => {
                event.accepted = true;
                switch (event.key) {
                case Qt.Key_Left: case Qt.Key_H: root.move(-1); break;
                case Qt.Key_Right: case Qt.Key_L: root.move(1); break;
                case Qt.Key_PageUp: root.move(-10); break;
                case Qt.Key_PageDown: root.move(10); break;
                case Qt.Key_Home: root.move(-root.items.length); break;
                case Qt.Key_End: root.move(root.items.length); break;
                case Qt.Key_Down: case Qt.Key_J: case Qt.Key_Tab: root.nextCategory(1); break;
                case Qt.Key_Up: case Qt.Key_K: case Qt.Key_Backtab: root.nextCategory(-1); break;
                case Qt.Key_R: root.index = Math.floor(Math.random() * root.items.length); break;
                case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space: root.apply(); break;
                case Qt.Key_Escape: root.close(); break;
                default: event.accepted = false;
                }
            }

            // Backdrop
            Rectangle {
                anchors.fill: parent
                color: root.bg
                opacity: root.shown ? 0.88 : 0
                Behavior on opacity { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
            }
            MouseArea {
                anchors.fill: parent
                onClicked: root.close()
                property real travel: 0
                onWheel: wheel => {
                    travel += wheel.angleDelta.y || wheel.angleDelta.x;
                    let steps = Math.trunc(travel / 120);
                    travel -= steps * 120;
                    root.move(-steps);
                }
            }

            // Categories
            Row {
                id: chips
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.shown ? carousel.y - 78 : -60
                opacity: root.shown ? 1 : 0
                spacing: 6
                Behavior on y { NumberAnimation { duration: 480; easing.type: Easing.OutBack; easing.overshoot: 0.8 } }
                Behavior on opacity { NumberAnimation { duration: 320 } }

                Repeater {
                    model: root.categories

                    Rectangle {
                        id: chip
                        required property string modelData
                        readonly property bool active: root.category === modelData

                        width: chipRow.implicitWidth + 24
                        height: 30
                        radius: 8
                        color: active ? root.accent : chipMouse.containsMouse ? root.hover : "transparent"
                        Behavior on color { ColorAnimation { duration: 240 } }

                        Row {
                            id: chipRow
                            anchors.centerIn: parent
                            spacing: 7
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 8; height: 8; radius: 4
                                color: chip.active ? root.bg : root.categoryColors[chip.modelData]
                            }
                            Text {
                                text: chip.modelData
                                color: chip.active ? root.bg : root.textColor
                                font { family: "Outfit"; pixelSize: 12; weight: Font.DemiBold }
                            }
                        }
                        MouseArea {
                            id: chipMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.filter(chip.modelData, root.selected?.path)
                        }
                    }
                }
            }

            // Wallpapers. Every card's place and size follows `pos`, one smoothly
            // animated number, so fast scrolling never makes cards jump.
            Item {
                id: carousel
                width: parent.width
                height: Math.min(330, parent.height * 0.45)
                y: (parent.height - height) / 2 - 10

                readonly property real wide: height * 1.45
                readonly property real narrow: 84
                readonly property real gap: 10
                readonly property real lean: 0.16
                property real pos: root.index
                property bool animate: true
                Behavior on pos {
                    enabled: carousel.animate
                    SmoothedAnimation { velocity: -1; duration: 320; easing.type: Easing.OutCubic }
                }

                function jump(at) {
                    animate = false;
                    root.index = at;
                    animate = true;
                    dealt = 0;
                    deal.restart();
                }

                // 0 -> 1 when closing
                property real leave: root.leaving ? 1 : 0
                Behavior on leave { NumberAnimation { duration: 480; easing.type: Easing.InOutQuad } }

                // 0 -> 1: cards fly in from below, centre first
                property real dealt: 0
                NumberAnimation on dealt { id: deal; from: 0; to: 1; duration: 700 }

                Repeater {
                    model: root.items

                    Loader {
                        id: slot
                        required property var modelData
                        required property int index
                        readonly property real d: index - carousel.pos
                        readonly property real near: Math.max(0, 1 - Math.abs(d))   // 1 when centred
                        readonly property bool chosen: index === root.index

                        active: Math.abs(d) < 9
                        z: chosen ? 1 : 0
                        width: carousel.narrow + (carousel.wide - carousel.narrow) * near
                        height: carousel.height
                        x: {
                            let first = (carousel.wide + carousel.narrow) / 2 + carousel.gap;
                            let a = Math.abs(d);
                            let off = a <= 1 ? a * first : first + (a - 1) * (carousel.narrow + carousel.gap);
                            return carousel.width / 2 + (d < 0 ? -off : off) - width / 2;
                        }

                        sourceComponent: Item {
                            id: card
                            readonly property real delay: Math.min(0.5, Math.abs(slot.d) * 0.07)
                            readonly property real arrive: {
                                let t = Math.max(0, Math.min(1, (carousel.dealt - delay) / 0.5));
                                return 1 - Math.pow(1 - t, 3);
                            }
                            readonly property bool launched: root.applying && slot.chosen

                            // On apply the chosen card bursts to fill the screen
                            // while the real wallpaper changes behind it.
                            readonly property real out: carousel.leave
                            scale: launched ? 1 + 2.4 * out * out : (0.9 + 0.1 * arrive) * (1 - 0.12 * out)
                            opacity: arrive * (launched ? 1 - Math.pow(out, 4) : Math.max(0, 1 - 2 * out))
                            transform: Translate { y: (1 - card.arrive) * 140 }

                            // Clipping to a slant leaves jagged edges. Drawing the card
                            // multisampled first smooths them; the margin holds the slant.
                            Item {
                                id: smoother
                                readonly property real side: Math.ceil(carousel.lean * carousel.height / 2) + 2
                                anchors { fill: parent; leftMargin: -side; rightMargin: -side; topMargin: -2; bottomMargin: -2 }
                                layer.enabled: true
                                layer.samples: 8
                                layer.smooth: true

                                // Slanted frame; the picture inside is slanted back upright
                                Rectangle {
                                    anchors { fill: parent; leftMargin: smoother.side; rightMargin: smoother.side; topMargin: 2; bottomMargin: 2 }
                                    color: root.hover
                                    clip: true
                                    antialiasing: true
                                    transform: Matrix4x4 {
                                        matrix: Qt.matrix4x4(1, -carousel.lean, 0, carousel.lean * carousel.height / 2,
                                                             0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1)
                                    }

                                    Image {
                                        readonly property real slack: carousel.lean * carousel.height
                                        width: carousel.wide + slack
                                        height: carousel.height
                                        x: (parent.width - width) / 2
                                        source: "file://" + slot.modelData.thumb
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        smooth: true
                                        opacity: status === Image.Ready ? 0.45 + 0.55 * slot.near : 0
                                        Behavior on opacity { NumberAnimation { duration: 160 } }
                                        transform: Matrix4x4 {
                                            matrix: Qt.matrix4x4(1, carousel.lean, 0, -carousel.lean * carousel.height / 2,
                                                                 0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1)
                                        }
                                    }

                                    // Accent underline on the centred card
                                    Rectangle {
                                        anchors.bottom: parent.bottom
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: parent.width * slot.near
                                        height: 4
                                        color: root.accent
                                        visible: slot.near > 0
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: slot.chosen ? root.apply() : root.move(slot.index - root.index)
                            }
                        }
                    }
                }
            }

            // Name, palette, position
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.shown ? carousel.y + carousel.height + 26 : stage.height + 20
                opacity: root.shown ? 1 : 0
                spacing: 14
                Behavior on y { NumberAnimation { duration: 480; easing.type: Easing.OutBack; easing.overshoot: 0.8 } }
                Behavior on opacity { NumberAnimation { duration: 320 } }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.selected?.name.replace(/[-_]+/g, " ").trim().split(/\s+/).map(w => w.charAt(0).toUpperCase() + w.slice(1)).join(" ") ?? (root.scanText ? "" : "No wallpapers found")
                    textFormat: Text.PlainText
                    color: root.textColor
                    font { family: "Outfit"; pixelSize: 20; weight: Font.DemiBold }
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    Repeater {
                        model: root.palette ? ["accent", "accent2", "red", "yellow", "green", "cyan", "blue", "magenta"] : []
                        Rectangle {
                            required property string modelData
                            width: 26; height: 26; radius: 13
                            color: root.palette?.[modelData] ?? "transparent"
                            Behavior on color { ColorAnimation { duration: 320 } }
                        }
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.scanText || (root.items.length ? (root.index + 1) + " of " + root.items.length : "")
                    color: root.muted
                    font { family: "Outfit"; pixelSize: 12; features: { "tnum": 1 } }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "← → Browse     ↑ ↓ Colour     R Random     Enter Apply     Esc Close"
                    color: root.muted
                    font { family: "Outfit"; pixelSize: 12 }
                }
            }
        }
    }
}
