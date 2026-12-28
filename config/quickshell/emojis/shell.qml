import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects

// Emojis: a grid to look through, or type a word. Opened by hypr/scripts/emoji.sh, which types what you picked.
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
    IpcHandler { target: "emojis"; function close(): void { root.close(); } }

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

    // ---- All emojis: "emoji, group, kind, name, other words", with tabs ----
    property var all: []
    FileView {
        path: Quickshell.env("EMOJI_LIST") || "/usr/share/rofi-emoji/all_emojis.txt"
        blockLoading: true
        onLoaded: {
            let seen = {}, list = [];
            for (let line of text().split("\n")) {
                let part = line.split("\t"), sign = part[0], name = part[3], words = part[4];
                if (!name || seen[name]) continue;       // many are there twice, with and without the "in colour" mark
                seen[name] = true;
                list.push({ sign, name, words: " " + (name + " " + (words ?? "").replace(/\|/g, " ")).toLowerCase(), skin: name.includes("skin tone") });
            }
            root.all = list;
        }
    }
    readonly property var words: input.text.toLowerCase().split(/\s+/).filter(w => w)
    readonly property var items: {
        if (!words.length) return all.filter(e => !e.skin);       // the same ones in other skin colours are found by typing
        let rank = e => { let n = e.name.toLowerCase(), w = words[0]; return (n === w ? 0 : n.startsWith(w) ? 1 : (" " + n).includes(" " + w) ? 2 : 3) + (e.skin ? 4 : 0); };
        return all.filter(e => words.every(w => e.words.includes(" " + w))).map((e, i) => [rank(e), i, e]).sort((a, b) => a[0] - b[0] || a[1] - b[1]).map(x => x[2]);
    }
    onWordsChanged: { grid.currentIndex = 0; grid.positionViewAtBeginning(); }
    readonly property var chosen: items[grid.currentIndex] ?? null

    // ---- Several at once ----
    property var added: []
    FileView { id: out; path: Quickshell.env("EMOJI_OUT") || Quickshell.env("XDG_RUNTIME_DIR") + "/emoji-picked"; blockWrites: true; printErrors: false }
    function add() { if (chosen) added = added.concat(chosen.sign); }
    function use() {                    // everything added, and the chosen one unless it is what was added last
        if (!shown) return;
        let list = added.slice();
        if (chosen && list[list.length - 1] !== chosen.sign) list.push(chosen.sign);
        if (list.length) out.setText(list.join(""));
        close();
    }

    PanelWindow {
        id: panel
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "emojis"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Rectangle { anchors.fill: parent; color: "black"; opacity: root.shown ? 0.32 : 0; Behavior on opacity { NumberAnimation { duration: 160 } } }
        MouseArea { anchors.fill: parent; onClicked: root.close() }
        RectangularShadow { anchors.fill: card; radius: card.radius; blur: 44; offset.y: 12; color: Qt.rgba(0, 0, 0, 0.42); opacity: card.opacity; scale: card.scale }
        Rectangle {
            id: card
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(parent.height * 0.17)
            width: grid.width + 28
            height: field.height + grid.height + 46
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
                Glyph { id: sign; x: 20; anchors.verticalCenter: parent.verticalCenter; text: root.glyph(0xf01f2) }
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
                        case Qt.Key_Left: grid.moveCurrentIndexLeft(); break;
                        case Qt.Key_Right: grid.moveCurrentIndexRight(); break;
                        case Qt.Key_Up: grid.moveCurrentIndexUp(); break;
                        case Qt.Key_Down: grid.moveCurrentIndexDown(); break;
                        case Qt.Key_PageUp: grid.currentIndex = Math.max(0, grid.currentIndex - 70); break;
                        case Qt.Key_PageDown: grid.currentIndex = Math.min(grid.count - 1, grid.currentIndex + 70); break;
                        case Qt.Key_Return: case Qt.Key_Enter: if (event.modifiers & Qt.ShiftModifier) root.add(); else root.use(); break;
                        case Qt.Key_Backspace: if (event.modifiers & Qt.ShiftModifier) root.added = root.added.slice(0, -1); else event.accepted = false; break;
                        default: event.accepted = false;
                        }
                    }
                }
                Label { visible: !input.text; anchors { left: input.left; leftMargin: 3; verticalCenter: parent.verticalCenter } text: "Which emoji?"; color: root.muted; font.pixelSize: 19 }
            }

            Label {
                visible: !root.items.length
                anchors.centerIn: grid
                text: "No emoji for “" + input.text.trim() + "”"
                color: root.muted
            }
            GridView {
                id: grid
                x: 14
                y: field.height
                width: 10 * cellWidth
                height: 8 * cellHeight
                cellWidth: 50; cellHeight: 46
                clip: true
                model: root.items
                boundsBehavior: Flickable.StopAtBounds
                highlightMoveDuration: 0
                cacheBuffer: 200
                delegate: Rectangle {
                    id: cell
                    required property var modelData
                    required property int index
                    width: grid.cellWidth; height: grid.cellHeight
                    radius: 11
                    color: GridView.isCurrentItem ? Qt.alpha(root.textColor, 0.13) : "transparent"
                    Text { anchors.centerIn: parent; text: cell.modelData.sign; textFormat: Text.PlainText; color: root.textColor; font { family: "Noto Color Emoji"; pixelSize: 25 } }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        property var was: null
                        onPositionChanged: mouse => { let p = mapToItem(null, mouse.x, mouse.y); if (was && Math.abs(p.x - was.x) + Math.abs(p.y - was.y) > 3) grid.currentIndex = cell.index; was = p; }
                        onClicked: mouse => { grid.currentIndex = cell.index; if (mouse.modifiers & Qt.ShiftModifier) root.add(); else root.use(); }
                    }
                }
            }

            Item {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 40
                Rectangle { x: 1; width: parent.width - 2; height: 1; color: Qt.alpha(root.textColor, 0.08) }
                Label {
                    anchors { left: parent.left; leftMargin: 22; right: several.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    text: root.added.length ? root.added.join("") : root.chosen ? root.chosen.name.charAt(0).toUpperCase() + root.chosen.name.slice(1) : ""
                }
                Hint { id: several; anchors { right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter } keys: root.added.length ? "Shift Backspace" : "Shift Enter"; title: root.added.length ? "Take one back" : "Pick several"; onClicked: root.added.length ? root.added = root.added.slice(0, -1) : root.add() }
            }
        }
    }
}
