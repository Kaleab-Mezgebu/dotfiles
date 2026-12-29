//@ pragma IconTheme Papirus-Dark
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import Quickshell.Services.Notifications
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

// Notifications: the pop-ups under the bar, and everything you missed (Super+N, see toggle.sh).
// They stay open for the app that sent them, so a click still leads to the right chat or tab later.
ShellRoot {
    id: root

    // ---- Things you may want to change; the first and third are in the Settings app too ----
    readonly property int stay: (mine["alerts.stay"] ?? 8) * 1000       // how long a pop-up stays, in milliseconds
    readonly property int atMost: 100           // how many are kept
    readonly property int days: mine["alerts.days"] ?? 7                // and for how long
    readonly property int popups: 4             // how many pop-ups at once

    // ---- From the Settings app (Super+I) ----
    property var mine: ({})
    FileView {
        path: Quickshell.env("HOME") + "/.config/hypr/settings.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.mine = JSON.parse(text()) ?? {}; } catch (e) { } }
    }

    // ---- Theme (follows the theme switcher) ----
    property color bg: theme.colors?.bg ?? "#1a1b26"
    readonly property color panel: Qt.tint(bg, Qt.alpha(textColor, 0.06))    // one step lighter than windows, so a panel stands out from them
    property color textColor: theme.colors?.text ?? "#c6d0f5"
    property color muted: Qt.tint(theme.colors?.muted ?? "#8f93b3", Qt.alpha(textColor, 0.15))     // reads on a selected row too
    property color accent: theme.colors?.accent ?? "#99d1db"
    property color red: theme.colors?.red ?? "#e78284"
    readonly property color hairline: Qt.alpha(textColor, 0.2)
    Behavior on bg { ColorAnimation { duration: 320 } }
    Behavior on textColor { ColorAnimation { duration: 320 } }
    Behavior on accent { ColorAnimation { duration: 320 } }
    readonly property string home: Quickshell.env("HOME")
    FileView {
        path: root.home + "/.config/theme/current.json"
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        printErrors: false
        JsonAdapter { id: theme; property var colors: null }
    }

    // ---- What came in, newest first ----
    // { key, app, entry, icon, title, body, time, urgent, seen, link, file, count }
    property var items: []
    // The film panel covers their place: they wait until it is closed
    property bool covered: false
    Connections { target: Hyprland; function onRawEvent(event) { if (event.data === "movies" && (event.name === "openlayer" || event.name === "closelayer")) root.covered = event.name === "openlayer"; } }
    property var showing: []                    // keys of the pop-ups
    property var live: ({})                     // key -> the notification itself, while its app still knows it
    property int turn: 0                        // goes up when `live` changes
    property bool quiet: false                  // do not disturb
    readonly property int fresh: items.filter(e => !e.seen).length
    property date now: new Date()
    Timer { interval: 20000; repeat: true; running: root.shown; triggeredOnStart: true; onTriggered: root.now = new Date() }

    FileView {
        id: saved
        path: (Quickshell.env("XDG_STATE_HOME") || root.home + "/.local/state") + "/notifications/history.json"
        blockLoading: true
        printErrors: false
    }
    Timer { id: saving; interval: 150; onTriggered: saved.setText(JSON.stringify(root.items)) }
    // For the control panel: "quiet new"
    FileView { id: summary; path: Quickshell.env("XDG_RUNTIME_DIR") + "/notifications"; printErrors: false }
    function tell() { summary.setText((quiet ? "on" : "off") + " " + fresh + "\n"); }
    onFreshChanged: tell()
    onQuietChanged: { tell(); if (quiet) showing = showing.filter(k => find(k)?.urgent); }
    Component.onCompleted: {
        try { items = JSON.parse(saved.text()).filter(e => e.key && !e.passing && Date.now() - e.time < days * 864e5); } catch (e) { }
        tell();
    }

    function find(key) { return items.find(e => e.key === key); }
    function change(list) { items = list; saving.restart(); }
    // Bold, italic and links only: a message must not load pictures
    function plain(text) {
        return text.replace(/<br\s*\/?>/gi, "\n").replace(/<[^>]*>/g, "").replace(/&lt;/g, "<").replace(/&gt;/g, ">")
            .replace(/&quot;/g, '"').replace(/&(apos|#39);/g, "'").replace(/&amp;/g, "&").trim();
    }
    // Browsers put the website first: a link, an empty line, the message
    function website(body) { return body.match(/^\s*<a href="(https?:\/\/[^"]+)">[^<]*<\/a>\s*\n/i)?.[1] ?? ""; }

    function describe(n, old) {
        let link = website(n.body), body = link ? n.body.replace(/^[^\n]*\n\s*/, "") : n.body;
        let entry = n.desktopEntry || DesktopEntries.heuristicLookup(n.appName)?.id || "";
        let file = n.hints["x-open"] ?? "";
        return {
            key: old?.key ?? Date.now() + "-" + n.id, id: n.id,
            app: link ? link.replace(/^https?:\/\/(www\.)?/, "").replace(/\/.*$/, "") : n.appName === "notify-send" ? "" : n.appName,
            sender: n.appName, entry: entry, icon: n.appIcon || iconName(n.image) || (n.image.startsWith("file:") || n.image.startsWith("/") ? n.image : ""), title: plain(n.summary), body: plain(body),
            time: Date.now(), urgent: n.urgency === NotificationUrgency.Critical, seen: false,
            link: link, file: String(file).startsWith("/") ? String(file) : "", count: 1
        };
    }
    // "notify-send -i name" comes in as a picture; only the name can be saved, and it may not exist
    function iconName(picture) { return picture.startsWith("image://icon/") ? picture.slice(13).replace(/\?.*$/, "") : ""; }
    function keep(key, n) { live[key] = n; turn++; }
    function forget(key, n) { if (live[key] === n) { delete live[key]; turn++; } }

    NotificationServer {
        keepOnReload: true
        persistenceSupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        imageSupported: true
        actionsSupported: true
        onNotification: n => root.receive(n)
    }
    function receive(n) {
        n.tracked = true;
        let known = n.lastGeneration ? items.find(e => e.id === n.id && !live[e.key]) : null;     // this file was edited: nothing new came in
        let e = known ?? describe(n);
        if (!known) {
            // The same message again: one line with a count
            let twin = items.find(o => o.sender === e.sender && o.title === e.title && o.body === e.body && e.time - o.time < 36e5);
            if (twin) { e.count = twin.count + 1; remove(twin.key); }
            // "Replace my last one", as some scripts ask
            let tag = n.hints["x-canonical-private-synchronous"] ?? n.hints["x-dunst-stack-tag"];
            if (tag) { e.tag = n.appName + tag; let last = items.find(o => o.tag === e.tag); if (last) remove(last.key); }
            if (n.transient) e.passing = true;                  // shown, but not kept
            let all = [e].concat(items), old = all.slice(atMost).map(o => live[o.key]);
            change(all.slice(0, atMost));
            for (let o of old) o?.dismiss();
        }
        let key = e.key;
        keep(key, n);
        n.closed.connect(reason => {
            forget(key, n);
            showing = showing.filter(k => k !== key);
            if (find(key)?.passing) change(items.filter(o => o.key !== key));
        });
        let look = () => root.renew(key, n), again = () => Qt.callLater(look);        // once, although several things change
        n.summaryChanged.connect(again);
        n.bodyChanged.connect(again);
        if (!known) popUp(key);
    }
    // An app changed what it said
    function renew(key, n) {
        let old = find(key);
        if (!old || live[key] !== n) return;
        let e = describe(n, old);
        if (e.title === old.title && e.body === old.body) return;
        e.tag = old.tag; e.passing = old.passing;
        change([e].concat(items.filter(o => o.key !== key)));
        popUp(key);
    }
    function popUp(key) {
        if (shown || (quiet && !find(key).urgent)) return;
        if (!showing.length) place.screen = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0];
        showing = [key].concat(showing.filter(k => k !== key)).slice(0, popups);
    }
    function hide(key) {
        showing = showing.filter(k => k !== key);
        if (find(key)?.passing) remove(key);
    }
    function remove(key) {
        showing = showing.filter(k => k !== key);
        let n = live[key];
        change(items.filter(e => e.key !== key));
        if (n) n.dismiss();
    }
    function clear() { for (let e of items.slice()) remove(e.key); }

    // ---- Going there ----
    function main(key) { turn; return live[key]?.actions.find(a => a.identifier === "default") ?? null; }
    function others(key) { turn; return (live[key]?.actions ?? []).filter(a => a.identifier !== "default" && a.identifier !== "settings" && a.text); }
    function leads(e) { return !!(e && (main(e.key) || e.file || e.link || e.entry || e.sender === "Clock")); }
    function go(key) {
        let e = find(key);
        if (!leads(e)) return;
        change(items.map(o => o.key === key ? Object.assign({}, o, { seen: true }) : o));
        showing = showing.filter(k => k !== key);
        travel.wanted = e;
        travel.interval = shown ? 230 : 40;     // only once this is gone, or Hyprland gives the old window the keys back
        close();
        travel.restart();
    }
    Timer {
        id: travel
        property var wanted
        onTriggered: {
            let e = wanted, action = root.main(e.key);
            arrive.urgent = "";
            if (action) { action.invoke(); arrive.restart(); }          // the app opens the right chat, then its window comes up
            else if (e.file) Quickshell.execDetached(["xdg-open", e.file]);
            else if (e.sender === "Clock") Quickshell.execDetached([root.home + "/.config/quickshell/clock/toggle.sh"]);
            else if (e.link) Quickshell.execDetached(["xdg-open", e.link]);
            else root.window(e, true);
        }
    }
    Timer {
        id: arrive
        property string urgent
        interval: 300
        onTriggered: if (urgent) root.focus(urgent); else root.window(travel.wanted, false)
    }
    Connections {
        target: Hyprland
        // A window that asks for attention after the click is the one meant
        function onRawEvent(event) { if (event.name === "urgent" && arrive.running) { arrive.urgent = "0x" + event.data; arrive.stop(); arrive.triggered(); } }
    }
    function focus(address) { Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.focus({ window = "address:' + address + '" })']); }
    function window(e, open) { search.wanted = e; search.open = open; search.running = true; }
    Process {
        id: search
        property var wanted
        property bool open
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let simple = t => (t ?? "").toLowerCase().replace(/[^a-z0-9]/g, ""), e = search.wanted;
                let entry = e.entry ? DesktopEntries.byId(e.entry) ?? DesktopEntries.heuristicLookup(e.entry) : null;
                let names = [e.entry, entry?.startupClass, e.sender].map(simple).filter(t => t), all = [];
                try { all = JSON.parse(text).filter(c => c.mapped).sort((a, b) => a.focusHistoryID - b.focusHistoryID); } catch (x) { }
                let hit = all.find(c => names.includes(simple(c.class)))
                    ?? all.find(c => { let k = simple(c.class); return names.some(t => t.length > 3 && k.length > 3 && (k.includes(t) || t.includes(k))); });
                if (hit) root.focus(hit.address);
                else if (search.open && entry) entry.execute();
            }
        }
    }

    // ---- The panel ----
    property bool shown: false
    property int choice: -1
    function open() { if (shown) return; leaving.stop(); choice = -1; showing.forEach(hide); screenNow = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]; loader.active = true; shown = true; }
    property var screenNow
    function close() {
        if (!shown) return;
        shown = false;
        change(items.map(e => e.seen ? e : Object.assign({}, e, { seen: true })));
        leaving.restart();
    }
    Timer { id: leaving; interval: 200; onTriggered: loader.active = false }
    IpcHandler {
        target: "notifications"
        function toggle(): void { root.shown ? root.close() : root.open(); }
        function close(): void { root.close(); }
        function quiet(): void { root.quiet = !root.quiet; }
    }
    function step(by) { if (items.length) choice = Math.max(0, Math.min(items.length - 1, choice + by)); }

    function clock(t) { return Qt.formatTime(new Date(t), mine["clock.hours"] === 12 ? "h:mm AP" : "HH:mm"); }
    function ago(t) {
        let m = Math.floor((now - t) / 6e4);
        return m < 1 ? "now" : m < 60 ? m + " min" : clock(t);
    }
    function day(t) {
        let start = new Date(now); start.setHours(0, 0, 0, 0);
        let behind = Math.ceil((start - t) / 864e5);
        return behind <= 0 ? "Today" : behind === 1 ? "Yesterday" : new Date(t).toLocaleDateString(Qt.locale(), "dddd");
    }

    // ---- Building blocks ----
    component Label: Text {
        color: root.textColor
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font { family: "Outfit"; pixelSize: 13 }
    }
    component Tap: MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor }
    component Round: Rectangle {
        id: rb
        property string icon
        property color ink: root.muted
        property color fill: "transparent"
        signal clicked()
        implicitWidth: 28; implicitHeight: 28; radius: 14
        color: rbTap.containsMouse && fill.a === 0 ? Qt.alpha(root.textColor, 0.11) : fill
        Text { anchors.centerIn: parent; text: rb.icon; color: rbTap.containsMouse && rb.fill.a === 0 ? root.textColor : rb.ink; font { family: "Symbols Nerd Font"; pixelSize: 15 } }
        Tap { id: rbTap; onClicked: rb.clicked() }
    }
    // The sender's picture, else its icon, else its first letter
    component Face: ClippingRectangle {
        id: face
        property var e
        property int size: 34
        readonly property string picture: {
            root.turn;
            let p = root.live[e?.key]?.image ?? "";
            return root.iconName(p) ? "" : p;
        }
        readonly property string named: { let i = e?.icon ?? ""; return i.startsWith("/") ? "file://" + i : i.startsWith("file:") ? i : i ? Quickshell.iconPath(i, true) : ""; }
        readonly property string usual: { let i = e?.entry && DesktopEntries.byId(e.entry)?.icon; return i ? Quickshell.iconPath(i, true) : ""; }
        // Browsers delete theirs once the message is closed, so try the next one
        readonly property var pictures: [e?.file && /\.(png|jpe?g|webp)$/i.test(e.file) ? "file://" + e.file : "", picture, named, usual].filter(p => p)
        property int at: 0
        onPicturesChanged: at = 0
        implicitWidth: size; implicitHeight: size
        radius: 10
        color: shot.status === Image.Ready ? "transparent" : Qt.alpha(root.accent, 0.16)
        Image {
            id: shot
            anchors.fill: parent
            source: face.pictures[face.at] ?? ""
            sourceSize { width: 128; height: 128 }
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            onStatusChanged: if (status === Image.Error) Qt.callLater(() => face.at++)
        }
        Label {
            anchors.centerIn: parent
            visible: shot.status !== Image.Ready
            text: String.fromCodePoint(0xf009a)
            color: root.accent
            font { family: "Symbols Nerd Font"; pixelSize: 17 }
        }
    }
    component Choices: Row {
        id: choices
        property string key
        spacing: 6
        Repeater {
            model: root.others(choices.key).slice(0, 3)
            Rectangle {
                required property var modelData
                width: what.implicitWidth + 22; height: 26; radius: 13
                color: Qt.alpha(root.textColor, whatTap.containsMouse ? 0.16 : 0.09)
                Label { id: what; anchors.centerIn: parent; text: parent.modelData.text; font { pixelSize: 12; weight: Font.Medium } }
                Tap { id: whatTap; onClicked: { let a = parent.modelData; root.hide(choices.key); a.invoke(); } }
            }
        }
    }

    // ---------------- Pop-ups ----------------
    QtObject { id: place; property var screen }
    LazyLoader {
        active: root.showing.length > 0 && !root.covered
        PanelWindow {
            screen: place.screen ?? Quickshell.screens[0]
            anchors.top: true
            implicitWidth: 420
            implicitHeight: Math.max(1, stack.implicitHeight + 40)
            color: "transparent"
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: 0
            mask: Region { item: stack }
            WlrLayershell.namespace: "notifications"
            WlrLayershell.layer: WlrLayer.Overlay

            Column {
                id: stack
                anchors.horizontalCenter: parent.horizontalCenter
                y: 6
                width: 360
                spacing: 8
                Repeater {
                    model: ScriptModel { values: root.showing }
                    Item {
                        id: pop
                        required property string modelData
                        readonly property var e: root.find(modelData)
                        readonly property bool leads: { root.turn; return root.leads(e); }
                        readonly property int wait: { let t = root.live[modelData]?.expireTimeout ?? -1; return t > 0 ? t : e?.urgent ? 0 : root.stay; }
                        width: 360
                        height: bubble.height
                        property bool up: false
                        Component.onCompleted: up = true
                        Timer { interval: pop.wait || 1; running: pop.wait > 0 && !hover.hovered; onTriggered: pop.up = false }
                        Timer { interval: 190; running: !pop.up; onTriggered: root.hide(pop.modelData) }

                        RectangularShadow { anchors.fill: bubble; radius: 16; blur: 24; offset.y: 5; color: Qt.rgba(0, 0, 0, 0.4); opacity: bubble.opacity }
                        Rectangle {
                            id: bubble
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 340
                            height: inside.implicitHeight + 26
                            y: pop.up ? 0 : -14
                            opacity: pop.up ? 1 : 0
                            radius: 16
                            color: Qt.alpha(root.panel, 0.94)
                            border { width: 1; color: pop.e?.urgent ? root.red : root.hairline }
                            Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 160 } }
                            HoverHandler { id: hover }
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: pop.leads ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: mouse => mouse.button === Qt.LeftButton && pop.leads ? root.go(pop.modelData) : pop.up = false
                            }
                            RowLayout {
                                id: inside
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 13; leftMargin: 15; rightMargin: 15 }
                                spacing: 13
                                Face { e: pop.e; Layout.alignment: Qt.AlignTop }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 2
                                    Label { id: name; Layout.fillWidth: true; text: pop.e?.title ?? ""; font { pixelSize: 14; weight: Font.DemiBold } }
                                    Label { id: words; Layout.fillWidth: true; visible: text !== ""; text: pop.e?.body ?? ""; wrapMode: Text.Wrap; maximumLineCount: 4; opacity: 0.78; font.pixelSize: 14 }
                                    Choices { key: pop.modelData; visible: children.length > 1; Layout.topMargin: 6 }
                                }
                            }
                            Round {
                                anchors { right: parent.right; top: parent.top; margins: 6 }
                                visible: hover.hovered
                                implicitWidth: 24; implicitHeight: 24
                                fill: root.bg
                                icon: String.fromCodePoint(0xf0156)
                                onClicked: pop.up = false
                            }
                        }
                    }
                }
            }
        }
    }

    // ---------------- Everything you missed ----------------
    LazyLoader {
        id: loader
        PanelWindow {
            id: panel
            screen: root.screenNow
            anchors { top: true; right: true }
            implicitWidth: 390
            implicitHeight: Math.min(690, (screen?.height ?? 768) - 40)
            exclusiveZone: 0
            color: "transparent"
            mask: Region { item: card }
            WlrLayershell.namespace: "notifications-panel"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
            property bool up: false
            Component.onCompleted: { up = true; card.forceActiveFocus(); }
            HyprlandFocusGrab { windows: [panel]; active: root.shown; onCleared: root.close() }

            RectangularShadow { anchors.fill: card; radius: card.radius; blur: 26; offset.y: 6; color: Qt.rgba(0, 0, 0, 0.45); opacity: card.opacity; scale: card.scale; transformOrigin: Item.TopRight }
            Rectangle {
                id: card
                readonly property bool up: panel.up && root.shown
                anchors { right: parent.right; rightMargin: 7 }
                width: 346
                height: root.items.length ? Math.min(panel.height - 30, list.contentHeight + 70) : 190
                y: up ? 6 : -14
                opacity: up ? 1 : 0
                scale: up ? 1 : 0.96
                transformOrigin: Item.TopRight
                radius: 22
                clip: true
                color: Qt.alpha(root.panel, 0.94)      // the blur behind comes from Hyprland
                border { width: 1; color: root.hairline }
                focus: true
                Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 160 } }
                Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                Keys.onPressed: event => {
                    let e = root.items[root.choice];
                    switch (event.key) {
                    case Qt.Key_Escape: root.close(); break;
                    case Qt.Key_Down: case Qt.Key_Tab: root.step(1); break;
                    case Qt.Key_Up: case Qt.Key_Backtab: root.step(-1); break;
                    case Qt.Key_Return: case Qt.Key_Enter: if (e) root.go(e.key); break;
                    case Qt.Key_Delete: if (event.modifiers & Qt.ShiftModifier) root.clear(); else if (e) { root.remove(e.key); root.choice = Math.min(root.choice, root.items.length - 1); } break;
                    default: return;
                    }
                    event.accepted = true;
                }

                RowLayout {
                    id: header
                    anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 20; rightMargin: 14; topMargin: 14 }
                    height: 30
                    spacing: 4
                    Label { text: "Notifications"; Layout.fillWidth: true; font { pixelSize: 15; weight: Font.DemiBold } }
                    Rectangle {
                        visible: root.items.length > 0
                        implicitWidth: clearText.implicitWidth + 20; implicitHeight: 26; radius: 13
                        color: clearTap.containsMouse ? Qt.alpha(root.textColor, 0.11) : "transparent"
                        Label { id: clearText; anchors.centerIn: parent; text: "Clear all"; color: clearTap.containsMouse ? root.textColor : root.muted; font { pixelSize: 12; weight: Font.Medium } }
                        Tap { id: clearTap; onClicked: root.clear() }
                    }
                    Round {                     // do not disturb
                        icon: String.fromCodePoint(root.quiet ? 0xf009b : 0xf009a)
                        fill: root.quiet ? root.accent : "transparent"
                        ink: root.quiet ? root.bg : root.muted
                        onClicked: root.quiet = !root.quiet
                    }
                }

                Column {
                    anchors { centerIn: parent; verticalCenterOffset: 14 }
                    visible: !root.items.length
                    spacing: 4
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: "All caught up"; font { pixelSize: 15; weight: Font.Medium } }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: root.quiet ? "Do not disturb is on" : "New ones wait for you here"; color: root.muted; font.pixelSize: 12 }
                }

                ListView {
                    id: list
                    anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: parent.bottom; topMargin: 8; leftMargin: 8; rightMargin: 8; bottomMargin: 10 }
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    currentIndex: root.choice
                    highlightMoveDuration: 140
                    model: ScriptModel { values: root.items; objectProp: "key" }
                    remove: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 120 } NumberAnimation { property: "x"; to: 40; duration: 160; easing.type: Easing.OutCubic } }
                    displaced: Transition { NumberAnimation { property: "y"; duration: 240; easing.type: Easing.OutCubic } }

                    delegate: Item {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property var e: modelData
                        readonly property bool leads: { root.turn; return root.leads(e); }
                        readonly property bool on: rowHover.hovered || root.choice === index
                        readonly property string label: { let d = root.day(e.time); return index > 0 && root.items[index - 1] && root.day(root.items[index - 1].time) === d ? "" : d; }
                        width: list.width
                        height: body.height + (label ? 28 : 2)

                        Label { x: 12; y: 7; visible: row.label !== ""; text: row.label; color: root.muted; font { pixelSize: 12; weight: Font.Medium } }
                        Rectangle {
                            id: body
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 2 }
                            height: content.implicitHeight + 20
                            radius: 14
                            color: row.on ? Qt.alpha(root.textColor, 0.08) : "transparent"
                            Behavior on color { ColorAnimation { duration: 120 } }
                            HoverHandler { id: rowHover }
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                cursorShape: row.leads ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: mouse => mouse.button === Qt.MiddleButton ? root.remove(row.e.key) : root.go(row.e.key)
                            }
                            RowLayout {
                                id: content
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10; leftMargin: 12; rightMargin: 12 }
                                spacing: 12
                                Face { e: row.e; Layout.alignment: Qt.AlignTop }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 7
                                        Label { Layout.fillWidth: true; text: row.e.title; font { weight: Font.DemiBold; pixelSize: 13 } }
                                        Rectangle { visible: !row.e.seen; opacity: rowHover.hovered ? 0 : 1; implicitWidth: 6; implicitHeight: 6; radius: 3; color: row.e.urgent ? root.red : root.accent }
                                        Label { text: root.ago(row.e.time); opacity: rowHover.hovered ? 0 : 1; color: root.muted; font { pixelSize: 12; features: { "tnum": 1 } } }
                                    }
                                    Label { Layout.fillWidth: true; visible: text !== ""; text: row.e.body; wrapMode: Text.Wrap; maximumLineCount: 2; opacity: 0.78; font.pixelSize: 12; lineHeight: 1.08 }
                                    Label { Layout.fillWidth: true; Layout.topMargin: 2; visible: text !== ""; text: [row.e.app, row.e.count > 1 ? row.e.count + " times" : ""].filter(t => t).join("  ·  "); color: root.muted; font.pixelSize: 12 }
                                    Choices { key: row.e.key; visible: row.on && children.length > 1; Layout.topMargin: 6 }
                                }
                            }
                            Round {
                                anchors { right: parent.right; top: parent.top; margins: 6 }
                                visible: rowHover.hovered
                                implicitWidth: 24; implicitHeight: 24
                                fill: Qt.tint(root.bg, Qt.alpha(root.textColor, 0.1))
                                icon: String.fromCodePoint(0xf0156)
                                onClicked: root.remove(row.e.key)
                            }
                        }
                    }
                }
            }
        }
    }
}
