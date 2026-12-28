// Super+T: a quick grid of every wallpaper. Type to search, Enter or click to use one.
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects

ShellRoot {
    id: root
    readonly property string home: Quickshell.env("HOME")
    readonly property string script: home + "/.config/theme/theme.py"

    property color bg: theme.colors?.bg ?? "#1a1b26"
    readonly property color panel: Qt.tint(bg, Qt.alpha(textColor, 0.06))    // one step lighter than windows, so a panel stands out from them
    property color textColor: theme.colors?.text ?? "#c6d0f5"
    property color muted: Qt.tint(theme.colors?.muted ?? "#8f93b3", Qt.alpha(textColor, 0.15))     // reads on a selected row too
    property color accent: theme.colors?.accent ?? "#99d1db"

    property var library: []
    property bool shown: false
    readonly property var words: search.text.toLowerCase().split(/\s+/).filter(w => w)
    readonly property var items: !words.length ? library : library.filter(i => {
        let hay = (i.name + " " + i.category).toLowerCase();
        return words.every(w => hay.includes(w));
    })
    onWordsChanged: grid.currentIndex = 0

    // The list also moves under a resting mouse; only a mouse that moves may choose.
    property var rest: null
    function hovered(area, x, y, index) {
        let at = area.mapToItem(null, x, y);
        if (rest && Math.abs(at.x - rest.x) + Math.abs(at.y - rest.y) > 3) grid.currentIndex = index;
        rest = at;
    }

    function nice(name) { return name.replace(/[-_]+/g, " ").trim().split(/\s+/).map(w => w.charAt(0).toUpperCase() + w.slice(1)).join(" "); }
    function close() { shown = false; quitTimer.start(); }
    function apply(item) {
        if (!item || quitTimer.running) return;
        Quickshell.execDetached(["python3", script, "apply", item.path]);
        close();
    }
    Timer { id: quitTimer; interval: 220; onTriggered: Qt.quit() }
    Component.onCompleted: { shown = true; scan.running = true; }

    IpcHandler {
        target: "wallpapers"
        function close(): void { root.close(); }
        function find(text: string): void { search.text = text; }
        function at(): string { return root.items[grid.currentIndex]?.name ?? ""; }
        function count(): string { return root.items.length + " of " + root.library.length; }
        function apply(): void { root.apply(root.items[grid.currentIndex]); }
    }

    FileView {
        path: root.home + "/.config/theme/current.json"
        blockLoading: true
        printErrors: false
        JsonAdapter { id: theme; property var colors: null; property string path: "" }
    }
    FileView {
        path: (Quickshell.env("XDG_CACHE_HOME") || root.home + "/.cache") + "/theme-switcher/library.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            let first = !root.library.length;
            let list = JSON.parse(text()).items;
            if (!first && list.length === root.library.length) return;
            root.library = list;
            if (!first) return;
            Qt.callLater(() => {
                grid.currentIndex = Math.max(0, list.findIndex(i => i.path === theme.path));
                grid.positionViewAtIndex(grid.currentIndex, GridView.Center);
            });
        }
    }
    // Picks up wallpapers added since last time
    Process { id: scan; command: ["nice", "-n", "10", "python3", root.script, "index"] }

    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "wallpaper-picker"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Rectangle { anchors.fill: parent; color: "black"; opacity: root.shown ? 0.32 : 0; Behavior on opacity { NumberAnimation { duration: 160 } } }
        MouseArea { anchors.fill: parent; onClicked: root.close() }

        RectangularShadow {
            anchors.fill: card
            radius: card.radius
            blur: 40
            offset.y: 10
            color: Qt.rgba(0, 0, 0, 0.5)
            opacity: card.opacity
            scale: card.scale
        }
        Rectangle {
            id: card
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.1)
            width: 4 * grid.cellWidth + 28
            height: Math.min(Math.round(parent.height * 0.82), 590)
            radius: 22
            color: Qt.alpha(root.panel, 0.94)
            border { width: 1; color: Qt.alpha(root.textColor, 0.2) }
            opacity: root.shown ? 1 : 0
            scale: root.shown ? 1 : 0.96
            Behavior on opacity { NumberAnimation { duration: 160 } }
            Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            MouseArea { anchors.fill: parent }          // a click here doesn't close it

            // Search
            Rectangle {
                id: bar
                anchors { top: parent.top; left: parent.left; right: parent.right; margins: 18 }
                height: 42
                radius: 13
                color: Qt.alpha(root.textColor, 0.06)
                border { width: 1; color: Qt.alpha(root.textColor, 0.08) }
                Text {
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: String.fromCodePoint(0xf0349)
                    color: root.muted
                    font { family: "Symbols Nerd Font"; pixelSize: 17 }
                }
                TextInput {
                    id: search
                    anchors { fill: parent; leftMargin: 42; rightMargin: 90 }
                    verticalAlignment: TextInput.AlignVCenter
                    focus: true
                    clip: true
                    color: root.textColor
                    selectionColor: root.accent
                    selectedTextColor: root.bg
                    font { family: "Outfit"; pixelSize: 15 }
                    Keys.onPressed: event => {
                        event.accepted = true;
                        switch (event.key) {
                        case Qt.Key_Left: grid.moveCurrentIndexLeft(); break;
                        case Qt.Key_Right: grid.moveCurrentIndexRight(); break;
                        case Qt.Key_Up: grid.moveCurrentIndexUp(); break;
                        case Qt.Key_Down: grid.moveCurrentIndexDown(); break;
                        case Qt.Key_PageUp: grid.currentIndex = Math.max(0, grid.currentIndex - 12); break;
                        case Qt.Key_PageDown: grid.currentIndex = Math.min(grid.count - 1, grid.currentIndex + 12); break;
                        case Qt.Key_Return: case Qt.Key_Enter: root.apply(root.items[grid.currentIndex]); break;
                        case Qt.Key_Escape: if (text) text = ""; else root.close(); break;
                        default: event.accepted = false;
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !search.text
                        text: "Search by name or colour"
                        color: root.muted
                        font: search.font
                    }
                }
                Text {
                    anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    text: root.items.length
                    color: root.muted
                    font { family: "Outfit"; pixelSize: 13 }
                }
            }

            Text {
                anchors.centerIn: grid
                visible: !root.items.length
                text: root.library.length ? "Nothing matches" : "No wallpapers yet"
                color: root.muted
                font { family: "Outfit"; pixelSize: 15 }
            }

            GridView {
                id: grid
                anchors { top: bar.bottom; topMargin: 10; bottom: parent.bottom; bottomMargin: 14; horizontalCenter: parent.horizontalCenter }
                width: 4 * cellWidth
                cellWidth: 212
                cellHeight: 126
                clip: true
                model: root.items
                boundsBehavior: Flickable.StopAtBounds
                highlightFollowsCurrentItem: true
                highlightMoveDuration: 180
                cacheBuffer: 400

                delegate: Item {
                    id: tile
                    required property var modelData
                    required property int index
                    readonly property bool chosen: GridView.isCurrentItem
                    width: grid.cellWidth
                    height: grid.cellHeight

                    Rectangle {                 // ring around the chosen one
                        anchors { fill: parent; margins: 2 }
                        radius: 17
                        color: "transparent"
                        border { width: 2; color: root.accent }
                        opacity: tile.chosen ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 160 } }
                    }
                    ClippingRectangle {
                        anchors { fill: parent; margins: 6 }
                        radius: 13
                        color: Qt.alpha(root.textColor, 0.07)
                        Image {
                            anchors.fill: parent
                            source: "file://" + tile.modelData.thumb
                            sourceSize.width: 400
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            opacity: status === Image.Ready ? 1 : 0
                            scale: tile.chosen ? 1.06 : 1
                            Behavior on opacity { NumberAnimation { duration: 240 } }
                            Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                        }
                        Rectangle {             // name, on the chosen one only
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                            height: 44
                            opacity: tile.chosen ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 160 } }
                            gradient: Gradient {
                                GradientStop { position: 0; color: "transparent" }
                                GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.75) }
                            }
                            Text {
                                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 9 }
                                text: root.nice(tile.modelData.name)
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: "white"
                                font { family: "Outfit"; pixelSize: 12; weight: Font.Medium; capitalization: Font.Capitalize }
                            }
                        }
                        Rectangle {             // the one in use
                            visible: tile.modelData.path === theme.path
                            anchors { top: parent.top; right: parent.right; margins: 8 }
                            width: 20; height: 20; radius: 10
                            color: root.accent
                            Text {
                                anchors.centerIn: parent
                                text: String.fromCodePoint(0xf012c)
                                color: root.bg
                                font { family: "Symbols Nerd Font"; pixelSize: 13 }
                            }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.hovered(this, mouseX, mouseY, tile.index)
                        onPositionChanged: mouse => root.hovered(this, mouse.x, mouse.y, tile.index)
                        onClicked: root.apply(tile.modelData)
                    }
                }
            }
        }
    }
}
