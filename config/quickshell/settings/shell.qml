//@ pragma AppId desktop-settings
//@ pragma IconTheme Papirus-Dark
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import "catalog.js" as Catalog
import "parts"
import "time"

// Settings. Super+I, or "Settings" in the app launcher (see toggle.sh).
// App.qml holds the values, catalog.js lists every setting, pages/ has what is special on each page.
ShellRoot {
    id: root

    IpcHandler {
        target: "settings"
        function toggle(): void { window.isHere ? root.close() : root.come(); }
        function open(page: string): void { root.visit(page); root.come(); }
        function close(): void { root.close(); }
    }
    function come() { App.run(["hyprctl", "dispatch", 'hl.dsp.focus({ window = "class:^desktop-settings$" })']); }
    function close() { App.hold(false); App.save(); stage.forceActiveFocus(); stage.focus = false; window.visible = false; leave.start(); }        // Quickshell crashes on leaving while a text field has the focus
    Timer { id: leave; interval: 650; onTriggered: Qt.quit() }        // a last change still has to arrive

    function visit(id) {
        if (!Catalog.find(id) || id === App.page) return;
        let order = Catalog.pages.map(p => p.id);
        window.turn = order.indexOf(id) > order.indexOf(App.page) ? 1 : -1;
        App.menu = null;
        App.page = id;
    }
    function pick(s) {
        if (s.door) return App.open(s.door.run);
        visit(s.page);
        if (!s.whole) Qt.callLater(() => App.wanted = s.key ?? s.title);
        input.text = "";
    }
    Component.onCompleted: { App.ask("computer"); let p = Quickshell.env("SETTINGS_PAGE"); if (p && Catalog.find(p)) App.page = p; }

    FloatingWindow {
        id: window
        property int turn: 1
        readonly property bool isHere: Hyprland.activeToplevel?.wayland?.appId === "desktop-settings" || stage.activeFocus && stage.Window.active
        title: "Settings"
        implicitWidth: 980; implicitHeight: 680
        minimumSize: Qt.size(760, 480)
        color: "transparent"
        onVisibleChanged: if (!visible && !leave.running) root.close()

        Rectangle {
            id: stage
            anchors.fill: parent
            radius: 18
            color: Qt.alpha(App.panel, App.value("decoration.blur.enabled") ? 0.95 : 0.985)           // the blur behind comes from Hyprland
            border { width: 1; color: Qt.alpha(App.ink, 0.13) }
            focus: true
            readonly property var hits: Catalog.search(input.text)
            property int at: 0
            onHitsChanged: at = 0

            Keys.onPressed: event => {
                let ctrl = event.modifiers & Qt.ControlModifier;
                if (ctrl && event.key === Qt.Key_Z) App.undo();
                else if (ctrl && event.key === Qt.Key_F || event.key === Qt.Key_Slash) input.forceActiveFocus();
                else if (event.key === Qt.Key_Escape) root.close();
                else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) step(event.key === Qt.Key_Down ? 1 : -1);
                else if ([Qt.Key_PageDown, Qt.Key_PageUp, Qt.Key_Home, Qt.Key_End].includes(event.key)) {
                    let most = Math.max(0, view.contentHeight - view.height), page = view.height * 0.85;
                    glide.enabled = true;
                    view.contentY = event.key === Qt.Key_Home ? 0 : event.key === Qt.Key_End ? most : Math.max(0, Math.min(most, view.contentY + (event.key === Qt.Key_PageDown ? page : -page)));
                    Qt.callLater(() => glide.enabled = false);
                }
                // Just start typing to search
                else if (event.text && !ctrl && !(event.modifiers & Qt.AltModifier) && /[^\s\x00-\x1f\x7f]/.test(event.text)) { input.text = event.text; input.forceActiveFocus(); input.cursorPosition = 1; }
                else return;
                event.accepted = true;
            }
            function step(n) { let i = Catalog.pages.findIndex(p => p.id === App.page) + n; if (Catalog.pages[i]) root.visit(Catalog.pages[i].id); }

            // ---------------- Left: search and pages ----------------
            Item {
                id: side
                width: 214
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom; topMargin: 1; bottomMargin: 1 } width: 1; color: App.hairline }

                Rectangle {
                    id: find
                    x: 14; y: 16; width: parent.width - 28; height: 34; radius: 17
                    color: Qt.alpha(App.ink, input.activeFocus ? 0.1 : 0.06)
                    border { width: 1; color: input.activeFocus ? Qt.alpha(App.accent, 0.6) : "transparent" }
                    Behavior on color { ColorAnimation { duration: 160 } }
                    Glyph { x: 12; code: 0xf0349; color: App.muted; font.pixelSize: 15; anchors.verticalCenter: parent.verticalCenter }
                    TextInput {
                        id: input
                        anchors { left: parent.left; leftMargin: 35; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        color: App.ink
                        clip: true
                        selectByMouse: true
                        selectionColor: Qt.alpha(App.accent, 0.4)
                        font { family: "Outfit"; pixelSize: 13 }
                        Label { visible: !input.text; text: "Search"; color: App.muted; anchors.verticalCenter: parent.verticalCenter }
                        Keys.onPressed: event => {
                            let n = stage.hits.length;
                            if (event.key === Qt.Key_Escape) { if (text) text = ""; else stage.forceActiveFocus(); }
                            else if (event.key === Qt.Key_Down && n) stage.at = (stage.at + 1) % n;
                            else if (event.key === Qt.Key_Up && n) stage.at = (stage.at + n - 1) % n;
                            else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && n) { root.pick(stage.hits[stage.at]); stage.forceActiveFocus(); }
                            else if ((event.key === Qt.Key_Down || event.key === Qt.Key_Up) && !text) { stage.forceActiveFocus(); stage.step(event.key === Qt.Key_Down ? 1 : -1); }
                            else return;
                            event.accepted = true;
                        }
                    }
                }

                // Pages, with a highlight that glides between them
                Item {
                    id: pages
                    anchors { left: parent.left; right: parent.right; top: find.bottom; bottom: parent.bottom; topMargin: 12; margins: 10 }
                    opacity: input.text ? 0 : 1
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    readonly property real tall: Math.min(35, (height - 24) / (Catalog.pages.length + Catalog.doors.length))
                    Rectangle {
                        width: parent.width; height: pages.tall - 2; radius: 10
                        y: Catalog.pages.findIndex(p => p.id === App.page) * pages.tall
                        color: Qt.alpha(App.accent, 0.16)
                        Behavior on y { enabled: App.settled; NumberAnimation { duration: 320; easing { type: Easing.OutBack; overshoot: 0.6 } } }
                    }
                    Column {
                        width: parent.width
                        Repeater {
                            model: Catalog.pages
                            Item {
                                id: entry
                                required property var modelData
                                readonly property bool now: App.page === modelData.id
                                width: parent.width; height: pages.tall
                                Rectangle { width: parent.width; height: parent.height - 2; radius: 10; color: App.ink; opacity: tap.containsMouse && !entry.now ? 0.06 : 0; Behavior on opacity { NumberAnimation { duration: 120 } } }
                                Glyph { x: 11; width: 20; code: entry.modelData.icon; color: entry.now ? App.accent : App.muted; anchors { verticalCenter: parent.verticalCenter; verticalCenterOffset: -1 } }
                                Label { x: 41; text: entry.modelData.name; color: entry.now ? App.strong : App.ink; font.weight: entry.now ? Font.DemiBold : Font.Normal; anchors { verticalCenter: parent.verticalCenter; verticalCenterOffset: -1 } }
                                Tap { id: tap; onClicked: { root.visit(entry.modelData.id); stage.forceActiveFocus(); } }
                            }
                        }
                    }
                    Column {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        Rectangle { x: 11; width: parent.width - 22; height: 1; color: App.hairline }
                        Item { width: 1; height: 6 }
                        Repeater {
                            model: Catalog.doors
                            Rectangle {
                                id: door
                                required property var modelData
                                width: parent.width; height: pages.tall - 2; radius: 10
                                color: Qt.alpha(App.ink, doorTap.containsMouse ? 0.06 : 0)
                                Glyph { x: 11; width: 20; code: door.modelData.icon; color: App.muted; anchors.verticalCenter: parent.verticalCenter }
                                Label { x: 41; text: door.modelData.name; anchors.verticalCenter: parent.verticalCenter }
                                Glyph { anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } code: 0xf005c; color: App.muted; font.pixelSize: 13; opacity: doorTap.containsMouse ? 1 : 0.45 }
                                Tap { id: doorTap; onClicked: App.open(door.modelData.run) }
                            }
                        }
                    }
                }
                // What was found
                ListView {
                    anchors.fill: pages
                    visible: input.text !== ""
                    clip: true
                    model: stage.hits
                    currentIndex: stage.at
                    delegate: Rectangle {
                        id: hit
                        required property var modelData
                        required property int index
                        width: ListView.view.width; height: 46; radius: 10
                        color: stage.at === index ? Qt.alpha(App.accent, 0.16) : "transparent"
                        Glyph { x: 11; width: 20; code: hit.modelData.icon ?? Catalog.find(hit.modelData.page).icon; color: stage.at === hit.index ? App.accent : App.muted; anchors.verticalCenter: parent.verticalCenter }
                        Column {
                            x: 41; width: parent.width - 51
                            anchors.verticalCenter: parent.verticalCenter
                            Label { width: parent.width; text: hit.modelData.title; font.weight: Font.Medium }
                            Label { width: parent.width; visible: text !== ""; text: hit.modelData.door ? "Opens its own panel" : hit.modelData.whole ? "" : Catalog.find(hit.modelData.page).name; color: App.muted; font.pixelSize: 12 }
                        }
                        Tap { onPositionChanged: stage.at = hit.index; onClicked: { root.pick(hit.modelData); stage.forceActiveFocus(); } }
                    }
                    Label { visible: !stage.hits.length; x: 12; y: 10; text: "Nothing found"; color: App.muted }
                }
            }

            // ---------------- Right: the page ----------------
            Item {
                id: right
                anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom }
                clip: true
                MouseArea { width: parent.width; height: 58; onPressed: { stage.forceActiveFocus(); window.startSystemMove(); } }      // move the window here

                Label {
                    id: title
                    x: 26; y: 20
                    text: Catalog.find(App.page).name
                    color: App.strong
                    font { pixelSize: 21; weight: Font.DemiBold }
                }
                Row {
                    anchors { right: parent.right; rightMargin: 16; verticalCenter: title.verticalCenter }
                    spacing: 6
                    readonly property var mine: App.differ.filter(k => Catalog.byKey[k]?.page === App.page)
                    Pill {
                        visible: App.page === "windows" && parent.mine.length > 0
                        quiet: true
                        text: "Hold to see before"
                        onHeldChanged: App.hold(held)
                    }
                    Pill { visible: parent.mine.length > 0; quiet: true; icon: 0xf054d; text: "Put back"; onClicked: { let n = parent.mine.length; App.reset(parent.mine); App.say(n === 1 ? "One setting put back" : n + " settings put back"); } }
                    Pill { quiet: true; icon: 0xf0156; onClicked: root.close() }
                }

                Flickable {
                    id: view
                    anchors { fill: parent; topMargin: 62 }
                    contentHeight: holder.height + 28
                    boundsBehavior: Flickable.StopAtBounds
                    onContentYChanged: App.scrolled = contentY
                    clip: true
                    property real pulled: 0
                    Behavior on contentY { id: glide; enabled: false; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                    Loader {
                        id: holder
                        x: 26 + slip; width: view.width - 52
                        property real slip: 0
                        source: "pages/" + App.page.charAt(0).toUpperCase() + App.page.slice(1) + ".qml"
                        onLoaded: { glide.enabled = false; view.contentY = 0; arrive.restart(); }
                        ParallelAnimation {
                            id: arrive
                            NumberAnimation { target: holder; property: "slip"; from: 26 * window.turn; to: 0; duration: 240; easing.type: Easing.OutCubic }
                            NumberAnimation { target: holder; property: "opacity"; from: 0; to: 1; duration: 240 }
                        }
                    }
                    Connections {
                        target: App
                        function onWantedItem(item) {
                            let p = item.mapToItem(view.contentItem, 0, 0), y = view.contentY, to = y;
                            if (p.y < y + 12 + App.covered) to = p.y - 30 - App.covered;
                            else if (p.y + item.height > y + view.height - 12) to = p.y + item.height - view.height + 30;
                            else return;
                            glide.enabled = true;
                            view.contentY = Math.max(0, Math.min(view.contentHeight - view.height, to));
                            Qt.callLater(() => glide.enabled = false);
                        }
                    }
                }
                // Where you are on a long page
                Rectangle {
                    visible: view.contentHeight > view.height + 2
                    anchors { right: parent.right; rightMargin: 6 }
                    y: view.y + view.visibleArea.yPosition * view.height; height: view.visibleArea.heightRatio * view.height
                    width: 4; radius: 2; color: App.ink; opacity: view.moving ? 0.3 : 0.12
                    Behavior on opacity { NumberAnimation { duration: 240 } }
                }
            }

            // ---------------- A word about what happened ----------------
            Rectangle {
                anchors { horizontalCenter: right.horizontalCenter; bottom: parent.bottom; bottomMargin: App.message ? 18 : 8 }
                width: word.implicitWidth + 34; height: 34; radius: 17
                color: Qt.tint(App.bg, Qt.alpha(App.ink, 0.12))
                border { width: 1; color: Qt.alpha(App.ink, 0.13) }
                opacity: App.message ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 160 } }
                Behavior on anchors.bottomMargin { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                Label { id: word; anchors.centerIn: parent; font.weight: Font.Medium; property string kept; text: App.message || kept; onTextChanged: if (App.message) kept = App.message }
            }
            Menu {}
        }
    }
}
