import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects

// Overview: every workspace with its windows. Super+O, or three fingers up (see toggle.sh).
// Type to find a window, click or Enter to go there, drag a window to move it to another workspace.
ShellRoot {
    id: root

    // ---- Theme (follows the theme switcher) ----
    property color bg: theme.colors?.bg ?? "#1a1b26"
    property color textColor: theme.colors?.text ?? "#c6d0f5"
    property color muted: Qt.tint(theme.colors?.muted ?? "#8f93b3", Qt.alpha(textColor, 0.15))     // reads on a selected row too
    property color accent: theme.colors?.accent ?? "#99d1db"
    FileView {
        path: Quickshell.env("HOME") + "/.config/theme/current.json"
        blockLoading: true
        printErrors: false
        JsonAdapter { id: theme; property var colors: null; property string path: "" }
    }

    // ---- Windows and workspaces ----
    readonly property var screenOf: Hyprland.focusedMonitor
    // Workspaces go by name: Quickshell can't read their numbers from every Hyprland version
    readonly property var windows: Hyprland.toplevels.values.filter(w => w.lastIpcObject?.mapped && w.wayland)
    readonly property var spaces: {
        let list = Hyprland.workspaces.values.map(w => w.name).concat(windows.map(home));
        list = list.filter((n, i) => list.indexOf(n) === i && (!n.startsWith("special") || windows.some(w => home(w) === n)));
        let numbers = list.filter(n => n > 0).map(Number).sort((a, b) => a - b), free = 1;
        while (numbers.includes(free)) free++;
        // One empty workspace to drop windows on, unless there is one already
        if (free <= 10 && !numbers.some(n => !windows.some(w => home(w) === String(n)))) numbers = numbers.concat(free).sort((a, b) => a - b);
        return numbers.map(String).concat(list.filter(n => !(n > 0)));
    }
    readonly property string active: screenOf?.lastIpcObject?.activeWorkspace?.name ?? ""
    function home(w) { return w.lastIpcObject.workspace.name; }
    function run(what) { Quickshell.execDetached(["hyprctl", "dispatch", what]); }
    function name(w) { return "address:0x" + w.address; }
    function target(space) { return space > 0 ? space : '"' + (space.startsWith("special") ? "" : "name:") + space + '"'; }
    Component.onCompleted: { Hyprland.refreshWorkspaces(); Hyprland.refreshToplevels(); }
    Connections {
        target: Hyprland
        // Positions are not sent with these, so ask for them
        function onRawEvent(event) { if (/^(openwindow|closewindow|movewindowv2|changefloatingmode|fullscreen)$/.test(event.name)) fresh.restart(); }
    }
    Timer { id: fresh; interval: 60; onTriggered: { Hyprland.refreshWorkspaces(); Hyprland.refreshToplevels(); } }

    // ---- Choosing ----
    property string chosen: ""          // address of the window
    property string dragged: ""
    property string over: ""                // the workspace under a dragged window
    readonly property var words: input.text.toLowerCase().split(/\s+/).filter(w => w)
    function fits(w) { let t = (w.title + " " + (w.lastIpcObject.class ?? "")).toLowerCase(); return words.every(x => t.includes(x)); }
    // In reading order: by workspace, then from left to right
    readonly property var order: windows.filter(fits).sort((a, b) => spaces.indexOf(home(a)) - spaces.indexOf(home(b))
        || a.lastIpcObject.at[0] - b.lastIpcObject.at[0] || a.lastIpcObject.at[1] - b.lastIpcObject.at[1])
    readonly property var current: order.find(w => w.address === chosen) ?? (words.length ? order[0] : order.find(w => w.lastIpcObject.focusHistoryID === 0)) ?? null
    function step(by) {
        if (!order.length) return;
        let at = order.indexOf(current);
        chosen = order[at < 0 ? (by > 0 ? 0 : order.length - 1) : (at + by + order.length) % order.length].address;
    }
    // Up and down: the nearest window in the row of workspaces above or below
    function jump(by) {
        if (!current) return step(by);
        let at = spaces.indexOf(home(current)) + by * grid.columns, best = null;
        for (let w of order) {
            let there = spaces.indexOf(home(w));
            if (Math.floor(there / grid.columns) !== Math.floor(at / grid.columns)) continue;
            if (!best || Math.abs(there - at) < Math.abs(spaces.indexOf(home(best)) - at)) best = w;
        }
        if (best) chosen = best.address;
    }
    function go(w) { if (!w) return; then = 'hl.dsp.focus({ window = "' + name(w) + '" })'; close(); }
    function visit(space) { then = space.startsWith("special") ? 'hl.dsp.workspace.toggle_special("' + space.replace(/^special:?/, "") + '")' : "hl.dsp.focus({ workspace = " + target(space) + " })"; close(); }
    function send(w, space) { if (w && space && home(w) !== space) run("hl.dsp.window.move({ workspace = " + target(space) + ', follow = false, window = "' + name(w) + '" })'); }
    function shut(w) { if (w) run('hl.dsp.window.close({ window = "' + name(w) + '" })'); }

    // ---- Opening and closing ----
    property bool shown: false
    property string then: ""            // where to go: only once this is gone, or Hyprland gives the old window the keys back
    function close() { shown = false; leave.start(); }
    Timer { id: leave; interval: 200; onTriggered: { panel.visible = false; if (root.then) Quickshell.execDetached(["sh", "-c", 'sleep 0.03; exec hyprctl dispatch "$1"', "sh", root.then]); Qt.quit(); } }
    Timer { running: true; interval: 40; onTriggered: { root.shown = true; input.forceActiveFocus(); } }
    IpcHandler {
        target: "overview"
        function close(): void { root.close(); }
    }

    function said(w) {
        let c = w.lastIpcObject.class ?? "", app = DesktopEntries.heuristicLookup(c)?.name || c;
        return !app || w.title.toLowerCase().includes(app.toLowerCase()) ? w.title : app + (w.title ? "  ·  " + w.title : "");
    }
    component Label: Text {
        color: root.textColor
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font { family: "Outfit"; pixelSize: 14 }
    }

    PanelWindow {
        id: panel
        screen: Quickshell.screens.find(s => s.name === root.screenOf?.name) ?? Quickshell.screens[0]
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "overview"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Image {                         // the wallpaper, blurred once by the theme engine: lighter than live blur
            anchors.fill: parent
            source: "file://" + (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/theme-switcher/screen/blurred.jpg"
            fillMode: Image.PreserveAspectCrop
            opacity: root.shown ? 1 : 0
            Rectangle { anchors.fill: parent; color: Qt.alpha(root.bg, 0.62) }
            Behavior on opacity { NumberAnimation { duration: 160 } }
            MouseArea { anchors.fill: parent; onClicked: root.close() }
        }

        Item {
            id: stage
            anchors.fill: parent
            opacity: root.shown ? 1 : 0
            scale: root.shown ? 1 : 1.04
            Behavior on opacity { NumberAnimation { duration: 160 } }
            Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

            // ---------------- Search ----------------
            Rectangle {
                id: field
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.round(panel.height * 0.055)
                width: 320
                height: 40
                radius: 20
                color: Qt.alpha(root.textColor, 0.08)
                border { width: 1; color: Qt.alpha(root.textColor, 0.1) }
                Text {
                    id: lens
                    x: 15
                    anchors.verticalCenter: parent.verticalCenter
                    text: String.fromCodePoint(0xf0349)
                    color: root.accent
                    font { family: "Symbols Nerd Font"; pixelSize: 17 }
                }
                TextInput {
                    id: input
                    anchors { left: lens.right; leftMargin: 11; right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    color: root.textColor
                    selectionColor: root.accent
                    selectedTextColor: root.bg
                    clip: true
                    font { family: "Outfit"; pixelSize: 15 }
                    onTextChanged: if (text) root.chosen = ""
                    Keys.onPressed: event => {
                        event.accepted = true;
                        let k = event.key;
                        if (k === Qt.Key_Escape) { if (text) clear(); else root.close(); }
                        else if (k === Qt.Key_Return || k === Qt.Key_Enter) { if (root.current) root.go(root.current); }
                        else if (k === Qt.Key_Right || k === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier)) root.step(1);
                        else if (k === Qt.Key_Left || k === Qt.Key_Backtab) root.step(-1);
                        else if (k === Qt.Key_Down) root.jump(1);
                        else if (k === Qt.Key_Up) root.jump(-1);
                        else if (k === Qt.Key_Delete) root.shut(root.current);
                        else event.accepted = false;
                    }
                    Label { visible: !input.text; text: "Find a window"; color: root.muted; font.pixelSize: 15 }
                }
            }

            // ---------------- Workspaces ----------------
            Item {
                id: grid
                readonly property real gap: 26
                readonly property real label: 30
                readonly property real wide: panel.width * 0.92
                readonly property real high: panel.height * 0.8 - field.height
                readonly property real shape: panel.width / panel.height
                // As many next to each other as makes them biggest
                readonly property var best: {
                    let n = root.spaces.length, best = { columns: 1, width: 0 };
                    for (let c = 1; c <= n; c++) {
                        let rows = Math.ceil(n / c), w = Math.min((wide - (c - 1) * gap) / c, ((high - (rows - 1) * gap) / rows - label) * shape);
                        if (w > best.width) best = { columns: c, width: w };
                    }
                    best.width = Math.floor(Math.min(best.width, panel.width * 0.4));
                    return best;
                }
                readonly property int columns: best.columns
                readonly property real cellHeight: Math.round(best.width / shape) + label
                width: columns * (best.width + gap) - gap
                height: Math.ceil(root.spaces.length / columns) * (cellHeight + gap) - gap
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.round(field.y + field.height + (panel.height - field.y - field.height - height) / 2 - 10)

                Repeater {
                    model: ScriptModel { values: root.spaces }
                    Item {
                        id: cell
                        required property string modelData
                        readonly property var mine: root.windows.filter(w => root.home(w) === modelData)
                        readonly property var monitor: Hyprland.monitors.values.find(m => m.lastIpcObject?.id === mine[0]?.lastIpcObject.monitor) ?? root.screenOf
                        readonly property bool here: modelData === root.active
                        readonly property bool goal: root.dragged !== "" && root.over === modelData
                        readonly property int at: root.spaces.indexOf(modelData)
                        readonly property int row: Math.floor(at / grid.columns)
                        readonly property int beside: Math.min(grid.columns, root.spaces.length - row * grid.columns)       // a shorter last row sits in the middle
                        x: (at % grid.columns) * (width + grid.gap) + (grid.columns - beside) * (width + grid.gap) / 2
                        y: row * (height + grid.gap)
                        width: grid.best.width
                        height: grid.cellHeight
                        z: mine.some(w => w.address === root.dragged) ? 1 : 0       // a dragged window stays on top

                        ClippingRectangle {
                            id: card
                            width: parent.width
                            height: parent.height - grid.label
                            radius: 14
                            color: Qt.alpha(root.textColor, 0.06)
                            Image {
                                anchors.fill: parent
                                source: theme.path ? "file://" + theme.path : ""
                                sourceSize.width: 900
                                asynchronous: true
                                fillMode: Image.PreserveAspectCrop
                                opacity: status === Image.Ready ? (cell.mine.length ? 0.85 : 0.35) : 0
                                Behavior on opacity { NumberAnimation { duration: 160 } }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.visit(cell.modelData) }
                        }
                        Rectangle {
                            anchors { fill: card; margins: -3 }
                            radius: card.radius + 3
                            color: "transparent"
                            border { width: 2; color: cell.goal ? root.accent : cell.here ? Qt.alpha(root.accent, 0.75) : Qt.alpha(root.textColor, 0.1) }
                            Behavior on border.color { ColorAnimation { duration: 160 } }
                        }
                        DropArea {
                            anchors.fill: parent
                            onEntered: root.over = cell.modelData
                            onExited: if (root.over === cell.modelData) root.over = ""
                        }
                        Label {
                            anchors { top: card.bottom; topMargin: 9; horizontalCenter: card.horizontalCenter }
                            width: Math.min(implicitWidth, card.width)
                            text: cell.modelData.startsWith("special") ? "Scratchpad" : cell.mine.length ? cell.modelData : cell.modelData + "  ·  Empty"
                            color: cell.here ? root.accent : root.muted
                            font { pixelSize: 13; weight: cell.here ? Font.DemiBold : Font.Normal }
                        }

                        // ---- Its windows, where they really are ----
                        Item {
                            anchors.fill: card
                            clip: !cell.mine.some(w => w.address === root.dragged)      // a window half off the screen stays in here, a dragged one may leave
                            Repeater {
                                model: ScriptModel { values: cell.mine.slice().sort((a, b) => a.lastIpcObject.floating - b.lastIpcObject.floating || b.lastIpcObject.focusHistoryID - a.lastIpcObject.focusHistoryID); objectProp: "address" }
                                Item {
                                    id: tile
                                    required property var modelData
                                    readonly property var info: modelData.lastIpcObject
                                    readonly property var screenBox: cell.monitor?.lastIpcObject ?? ({ x: 0, y: 0, width: 1920, height: 1080, scale: 1 })
                                    readonly property bool turned: (screenBox.transform ?? 0) % 2 === 1
                                    readonly property real ratio: Math.min(card.width / ((turned ? screenBox.height : screenBox.width) / screenBox.scale), card.height / ((turned ? screenBox.width : screenBox.height) / screenBox.scale))
                                    readonly property bool fit: root.fits(modelData)
                                    readonly property bool picked: root.current === modelData
                                    readonly property bool moving: root.dragged === modelData.address
                                    readonly property point rest: Qt.point((info.at[0] - screenBox.x) * ratio, (info.at[1] - screenBox.y) * ratio)
                                    x: rest.x
                                    y: rest.y
                                    width: info.size[0] * ratio
                                    height: info.size[1] * ratio
                                    z: moving ? 10 : 0
                                    opacity: moving ? 0.85 : fit ? 1 : 0.18
                                    scale: moving ? 0.92 : 1
                                    Behavior on opacity { NumberAnimation { duration: 160 } }
                                    Behavior on scale { NumberAnimation { duration: 160 } }
                                    Drag.active: hand.drag.active
                                    Drag.hotSpot: Qt.point(hand.mouseX, hand.mouseY)

                                    RectangularShadow {
                                        anchors.fill: face
                                        radius: face.radius
                                        blur: 18
                                        offset.y: 4
                                        color: Qt.rgba(0, 0, 0, 0.35)
                                    }
                                    ClippingRectangle {
                                        id: face
                                        anchors { fill: parent; margins: 1 }
                                        radius: 7
                                        color: root.bg
                                        ScreencopyView {
                                            id: picture
                                            anchors.fill: parent
                                            captureSource: tile.modelData.wayland
                                            live: tile.picked       // only the chosen one keeps moving: light on slow computers
                                            opacity: hasContent ? 1 : 0
                                            onWidthChanged: again.restart()         // another size: a new picture
                                            Timer { id: again; interval: 250; onTriggered: if (picture.hasContent && !picture.live) picture.captureFrame() }
                                            Behavior on opacity { NumberAnimation { duration: 120 } }
                                        }
                                        IconImage {
                                            readonly property var app: DesktopEntries.heuristicLookup(tile.info.class ?? "")
                                            visible: !picture.hasContent
                                            anchors.centerIn: parent
                                            implicitSize: Math.min(48, face.height * 0.5)
                                            source: Quickshell.iconPath(app?.icon ?? "", "application-x-executable")
                                        }
                                    }
                                    Rectangle {
                                        anchors.fill: face
                                        radius: face.radius
                                        color: "transparent"
                                        border { width: tile.picked ? 2 : 1; color: tile.picked ? root.accent : Qt.alpha(root.textColor, 0.16) }
                                    }
                                    MouseArea {
                                        id: hand
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                        drag { target: tile; threshold: 8 }
                                        onPositionChanged: if (!drag.active && tile.fit) root.chosen = tile.modelData.address
                                        onClicked: mouse => { if (mouse.button === Qt.MiddleButton) root.shut(tile.modelData); else root.go(tile.modelData); }
                                        drag.onActiveChanged: if (drag.active) { root.dragged = tile.modelData.address; root.over = ""; }
                                        onReleased: {
                                            if (root.dragged !== tile.modelData.address) return;
                                            root.send(tile.modelData, root.over);
                                            root.dragged = "";
                                            root.over = "";
                                            tile.x = Qt.binding(() => tile.rest.x);
                                            tile.y = Qt.binding(() => tile.rest.y);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---------------- What is chosen, and what you can do ----------------
            Label {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Math.round(panel.height * 0.03) }
                width: Math.min(implicitWidth, panel.width * 0.8)
                text: root.words.length && !root.order.length ? "No window matches “" + input.text.trim() + "”"
                    : root.dragged ? "Drop it on a workspace"
                    : root.current ? root.said(root.current) : "Click a window to go there, or drag it to another workspace"
                color: root.muted
            }
        }
    }
}
