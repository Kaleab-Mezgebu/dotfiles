//@ pragma IconTheme Papirus-Dark
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects

// Clipboard history: what you copied, newest first. Type to search, Enter copies it again. Super+Shift+V.
// list.py reads it from cliphist and says what everything is.
ShellRoot {
    id: root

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
    IpcHandler { target: "clipboard"; function close(): void { root.close(); } }

    component Label: Text {
        color: root.textColor
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font { family: "Outfit"; pixelSize: 14 }
    }
    component Glyph: Text { color: root.accent; font { family: "Symbols Nerd Font"; pixelSize: 21 } }
    component Hint: Row {
        id: hint
        property alias keys: hintKeys.text
        property alias title: hintTitle.text
        signal clicked()
        spacing: 6
        Label { id: hintKeys; font { pixelSize: 12; weight: Font.Medium } }
        Label { id: hintTitle; color: hintOver.hovered ? root.textColor : root.muted; font.pixelSize: 12 }
        HoverHandler { id: hintOver; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: hint.clicked() }
    }

    // ---- What you copied ----
    property var all: []                // [{ id, line, kind, title, detail, time, picture, colour }]
    property bool ready: false
    property var pictures: ({})         // id -> small picture
    readonly property var words: input.text.toLowerCase().split(/\s+/).filter(w => w)
    readonly property var items: !words.length ? all : all.filter(e => { let t = (e.title + " " + e.detail + " " + e.kind).toLowerCase(); return words.every(w => t.includes(w)); })
    onItemsChanged: rows.currentIndex = Math.min(Math.max(0, rows.currentIndex), Math.max(0, items.length - 1))
    readonly property string script: root.home + "/.config/quickshell/clipboard/list.py"
    Process {
        running: true
        command: ["python3", root.script, "list"]
        stdout: StdioCollector { onStreamFinished: { try { root.all = JSON.parse(text); } catch (e) { } root.ready = true; if (root.all.some(e => e.kind === "picture")) shrinker.running = true; } }
    }
    Process {
        id: shrinker
        command: ["python3", root.script, "pictures"]
        stdout: SplitParser { onRead: line => { let at = line.indexOf("\t"), p = Object.assign({}, root.pictures); p[line.slice(0, at)] = line.slice(at + 1); root.pictures = p; } }
    }
    function use(e) {
        if (!e || !shown) return;
        Quickshell.execDetached(["python3", script, "copy", e.id]);
        close();
    }
    function remove(e) {
        if (!e) return;
        Quickshell.execDetached(["python3", script, "delete", e.line]);
        all = all.filter(x => x !== e);
    }
    property date now: new Date()
    function when(t) {
        if (!t) return "";
        let m = Math.floor((now - t * 1000) / 6e4), d = new Date(t * 1000);
        if (m < 1) return "now";
        if (m < 60) return m + " min";
        let days = Math.round((new Date(now).setHours(0, 0, 0, 0) - new Date(d).setHours(0, 0, 0, 0)) / 864e5);
        return days <= 0 ? Qt.formatTime(d, twelve ? "h:mm AP" : "HH:mm") : days === 1 ? "Yesterday" : Qt.formatDate(d, days < 7 ? "dddd" : "d MMM");
    }
    readonly property bool twelve: /"clock.hours": 12\b/.test(mine.text())
    FileView { id: mine; path: root.home + "/.config/hypr/settings.json"; blockLoading: true; printErrors: false }

    PanelWindow {
        id: panel
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "clipboard"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Rectangle { anchors.fill: parent; color: "black"; opacity: root.shown ? 0.32 : 0; Behavior on opacity { NumberAnimation { duration: 160 } } }
        MouseArea { anchors.fill: parent; onClicked: root.close() }
        RectangularShadow { anchors.fill: card; radius: card.radius; blur: 44; offset.y: 12; color: Qt.rgba(0, 0, 0, 0.42); opacity: card.opacity; scale: card.scale }
        Rectangle {
            id: card
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.17)
            width: 620
            height: field.height + (root.items.length ? rows.height + 38 : 110)
            radius: 22
            clip: true
            color: Qt.alpha(root.panel, 0.95)      // the blur behind comes from Hyprland
            border { width: 1; color: Qt.alpha(root.textColor, 0.2) }
            opacity: root.shown ? 1 : 0
            scale: root.shown ? 1 : 0.97
            Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 160 } }
            MouseArea { anchors.fill: parent }          // a click here doesn't close it

            // ---------------- Search ----------------
            Item {
                id: field
                width: parent.width
                height: 60
                Glyph { id: sign; x: 20; anchors.verticalCenter: parent.verticalCenter; text: root.glyph(0xf0147) }
                TextInput {
                    id: input
                    anchors { left: sign.right; leftMargin: 14; right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter }
                    focus: true
                    clip: true
                    color: root.textColor
                    selectionColor: root.accent
                    selectedTextColor: root.bg
                    font { family: "Outfit"; pixelSize: 19 }
                    Keys.onPressed: event => {
                        event.accepted = true;
                        switch (event.key) {
                        case Qt.Key_Escape: if (text) clear(); else root.close(); break;
                        case Qt.Key_Down: case Qt.Key_Tab: rows.incrementCurrentIndex(); break;
                        case Qt.Key_Up: case Qt.Key_Backtab: rows.decrementCurrentIndex(); break;
                        case Qt.Key_PageDown: rows.currentIndex = Math.min(rows.count - 1, rows.currentIndex + 7); break;
                        case Qt.Key_PageUp: rows.currentIndex = Math.max(0, rows.currentIndex - 7); break;
                        case Qt.Key_Return: case Qt.Key_Enter: root.use(root.items[rows.currentIndex]); break;
                        case Qt.Key_Delete: if (cursorPosition < text.length) event.accepted = false; else root.remove(root.items[rows.currentIndex]); break;
                        default: event.accepted = false;
                        }
                    }
                }
                Label { visible: !input.text; anchors { left: input.left; leftMargin: 3; verticalCenter: parent.verticalCenter } text: "What did you copy?"; color: root.muted; font.pixelSize: 19 }
            }

            Label {
                visible: !root.items.length
                anchors { horizontalCenter: parent.horizontalCenter; top: field.bottom; topMargin: 32 }
                text: !root.ready ? "" : root.all.length ? "Nothing you copied matches “" + input.text.trim() + "”" : "What you copy from now on is kept here"
                color: root.muted
            }

            ListView {
                id: rows
                readonly property int tall: 54
                x: 8
                y: field.height
                width: parent.width - 16
                height: Math.min(root.items.length, 7) * tall
                clip: true
                model: root.items
                boundsBehavior: Flickable.StopAtBounds
                highlightMoveDuration: 120
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool chosen: ListView.isCurrentItem
                    readonly property string picture: root.pictures[modelData.id] ?? modelData.picture ?? ""
                    width: rows.width
                    height: rows.tall
                    radius: 11
                    color: chosen ? Qt.alpha(root.textColor, 0.1) : "transparent"
                    ClippingRectangle {
                        id: face
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: 44; height: 38
                        radius: 9
                        color: row.modelData.kind === "colour" ? row.modelData.colour : Qt.alpha(root.textColor, 0.07)
                        Image { id: shot; anchors.fill: parent; source: row.picture ? "file://" + row.picture : ""; asynchronous: true; fillMode: Image.PreserveAspectCrop; sourceSize.width: 160 }
                        Glyph {
                            anchors.centerIn: parent
                            visible: row.modelData.kind !== "colour" && shot.status !== Image.Ready
                            text: root.glyph({ link: 0xf0337, file: 0xf0224, picture: 0xf02e9 }[row.modelData.kind] ?? 0xf09a8)
                            color: root.muted
                            font.pixelSize: 18
                        }
                    }
                    Column {
                        anchors { left: face.right; leftMargin: 14; right: time.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        spacing: 1
                        Label { width: parent.width; text: row.modelData.title; font.weight: Font.Medium }
                        Label { width: parent.width; visible: text !== ""; text: row.modelData.detail; color: root.muted; font.pixelSize: 12 }
                    }
                    Label { id: time; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: root.when(row.modelData.time); color: root.muted; font.pixelSize: 12 }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        property var was: null
                        onPositionChanged: mouse => { let p = mapToItem(null, mouse.x, mouse.y); if (was && Math.abs(p.x - was.x) + Math.abs(p.y - was.y) > 3) rows.currentIndex = row.index; was = p; }
                        onClicked: root.use(row.modelData)
                    }
                }
            }

            Item {
                visible: root.items.length > 0
                anchors.bottom: parent.bottom
                width: parent.width
                height: 38
                Rectangle { x: 1; width: parent.width - 2; height: 1; color: Qt.alpha(root.textColor, 0.08) }
                Row {
                    anchors { left: parent.left; leftMargin: 22; verticalCenter: parent.verticalCenter }
                    spacing: 20
                    Hint { keys: "Enter"; title: "Copy again"; onClicked: root.use(root.items[rows.currentIndex]) }
                    Hint { keys: "Delete"; title: "Forget it"; onClicked: root.remove(root.items[rows.currentIndex]) }
                }
            }
        }
    }
}
