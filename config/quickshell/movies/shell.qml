import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Effects
import "search.js" as Search

// Movies: type a film or an episode, see where you stopped, and continue. Super+F (see toggle.sh).
// The places are written by mpv itself (where-i-stopped.lua); library.py lists the films.
ShellRoot {
    id: root

    // ---- Theme (follows the theme switcher) ----
    property color bg: theme.colors?.bg ?? "#1a1b26"
    readonly property color panel: Qt.tint(bg, Qt.alpha(textColor, 0.06))    // one step lighter than windows, so a panel stands out from them
    property color textColor: theme.colors?.text ?? "#c6d0f5"
    property color muted: Qt.tint(theme.colors?.muted ?? "#8f93b3", Qt.alpha(textColor, 0.15))     // reads on a selected row too
    property color accent: theme.colors?.accent ?? "#99d1db"
    readonly property color strong: Qt.tint(textColor, Qt.alpha("white", 0.35))
    readonly property color surfaceHover: Qt.alpha(textColor, 0.11)
    readonly property color hairline: Qt.alpha(textColor, 0.08)
    Behavior on bg { ColorAnimation { duration: 320 } }
    Behavior on accent { ColorAnimation { duration: 320 } }

    FileView {
        path: root.home + "/.config/theme/current.json"
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        printErrors: false
        JsonAdapter { id: theme; property var colors: null }
    }

    readonly property string home: Quickshell.env("HOME")
    readonly property string here: home + "/.config/quickshell/movies"
    readonly property string dataDir: Quickshell.env("MOVIES_DATA") || home + "/.local/share/movies"
    function glyph(code) { return String.fromCodePoint(code); }

    // ---- The films ----
    property var library: []
    property bool ready: false          // the list has been read at least once
    FileView {                          // the last list, shown at once while a fresh one is made
        path: root.dataDir + "/library.json"
        blockLoading: true
        printErrors: false
        onLoaded: if (!root.ready) root.use(text())
    }
    Process {
        id: lister
        command: ["python3", root.here + "/library.py", "list"]
        stdout: StdioCollector { onStreamFinished: { if (text) { root.use(text); root.ready = true; } } }
    }
    function refresh() { if (!lister.running) lister.running = true; }
    function use(text) {
        let list;
        try { list = Search.prepare(JSON.parse(text)); } catch (e) { return; }
        let kept = chosen ? idOf(chosen) : "";
        let kind = moved;
        library = list;
        look(kind ? kept : "");
        settle.restart();
    }
    Timer { interval: 15000; repeat: true; running: root.shown; onTriggered: root.refresh() }

    // ---- What you typed ----
    property var results: []            // [{ title, index }]
    property int choice: 0
    property bool moved: false          // you picked something yourself: keep it when the list is refreshed
    readonly property var chosen: results[choice] ?? null
    function idOf(r) { return r.title.key + "|" + r.index; }
    function look(keep) {
        let list = input.text.trim() ? Search.find(library, input.text) : library.map(t => ({ title: t, index: t.now }));
        let at = keep ? list.findIndex(r => idOf(r) === keep) : 0;
        if (keep && at < 0) {           // an episode you stepped to
            let [key, index] = keep.split("|");
            at = list.findIndex(r => r.title.key === key);
            if (at >= 0 && list[at].title.items[index]) list[at] = { title: list[at].title, index: +index, episode: true };
        }
        results = list;
        choice = Math.max(0, at);
        now = Date.now();
    }
    function pick(i) {
        if (i < 0 || i >= results.length) return;
        moved = true;
        choice = i;
        rows.positionViewAtIndex(i, ListView.Contain);
    }
    function step(by) {                 // to the episode before or after
        let r = chosen;
        if (!r || !r.title.items[r.index + by]) return;
        moved = true;
        let list = results.slice(), to = { title: r.title, index: r.index + by, episode: true };
        let there = list.findIndex(x => idOf(x) === idOf(to));
        if (there >= 0) { pick(there); return; }
        list[choice] = to;
        results = list;
    }

    // ---- Words ----
    property double now: Date.now()
    function clock(s) {
        s = Math.floor(s);
        let two = n => String(n).padStart(2, "0"), h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60;
        return h ? h + ":" + two(m) + ":" + two(s % 60) : m + ":" + two(s % 60);
    }
    function span(s) {
        let m = Math.max(1, Math.round(s / 60)), h = Math.floor(m / 60);
        return h ? h + " h" + (m % 60 ? " " + m % 60 + " min" : "") : m + " min";
    }
    function when(at, short) {
        let d = new Date(at * 1000), today = new Date(now), days = Math.round((new Date(today).setHours(0, 0, 0, 0) - new Date(d).setHours(0, 0, 0, 0)) / 864e5);
        let time = Qt.formatTime(d, "HH:mm");
        if (days <= 0) return short ? "Today" : "today at " + time;
        if (days === 1) return short ? "Yesterday" : "yesterday at " + time;
        if (days < 7) return short ? Qt.formatDate(d, "dddd") : Qt.formatDate(d, "dddd") + " at " + time;
        return (short ? "" : "on ") + Qt.formatDate(d, d.getFullYear() === today.getFullYear() ? "d MMMM" : "d MMMM yyyy");
    }
    function episode(x, long) {
        return x.season === null ? "" : long ? "Season " + x.season + ", episode " + x.number : "S" + x.season + " E" + x.number;
    }
    function started(x) { return !!x.at && !x.finished; }
    // The line under the name in the list
    function summary(r) {
        let x = r.title.items[r.index], ep = episode(x), pre = ep ? ep + "  ·  " + (r.episode && x.title ? x.title + "  ·  " : "") : "";
        if (x.missing) return pre + "file not found";
        if (x.pid) return pre + "playing now";
        if (x.finished) return pre + "watched";
        if (started(x)) return pre + span(x.length - x.pos) + " left";
        if (r.title.at && r.index === r.title.now) return pre + "up next";
        return ep && !r.title.at && !r.episode ? r.title.items.length + " episodes" : pre + "not watched yet";
    }

    // ---- The picture and length of the chosen film ----
    property var shots: ({})            // "path|seconds" -> { picture, length }
    property var item: chosen ? chosen.title.items[chosen.index] : null
    // Where you stopped. A film you haven't started shows its opening minutes, so nothing is given away.
    function moment(x) { return x && !x.missing ? x.path + "|" + Math.floor(started(x) ? x.pos : 240) : ""; }
    readonly property string wanted: moment(item)
    readonly property var shot: shots[wanted] ?? null
    onWantedChanged: settle.restart()
    Timer { id: settle; interval: 90; onTriggered: root.shoot() }
    Process {
        id: shooter
        property string key: ""
        stdout: StdioCollector {
            onStreamFinished: {
                let d = { picture: "", length: 0 };
                try { d = JSON.parse(text); } catch (e) {}
                let all = Object.assign({}, root.shots);
                all[shooter.key] = d;
                root.shots = all;
            }
        }
        onExited: root.shoot()
    }
    function shoot() {
        if (shooter.running) return;
        // The chosen one first, then the films you are likely to open next, so theirs are there at once
        let key = [wanted].concat(library.slice(0, 4).map(t => moment(t.items[t.now]))).find(k => k && !shots[k]);
        if (!key) return;
        let cut = key.lastIndexOf("|");
        shooter.key = key;
        shooter.command = ["python3", here + "/library.py", "picture", key.slice(0, cut), key.slice(cut + 1)];
        shooter.running = true;
    }

    // ---- Doing it ----
    function play(fromStart) {
        let x = item;
        if (!x || x.missing) return;
        if (x.pid) {                    // already open: go to its window
            Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.focus({ window = \"pid:" + x.pid + "\" })"]);
        } else {
            let from = fromStart || !started(x) ? "start" : x.pos.toFixed(2);
            Quickshell.execDetached(["mpv", "--script-opts-append=where-i-stopped-from=" + from, "--", x.path]);
        }
        close();
    }
    Process { id: marker; onExited: root.refresh() }
    function mark() {
        if (!item || item.missing || item.pid || marker.running) return;
        moved = true;
        marker.command = ["python3", here + "/library.py", "mark", item.path, item.finished ? "new" : "watched"];
        marker.running = true;
    }

    // ---- Opening and closing ----
    property bool shown: false
    readonly property string monitor: Hyprland.focusedMonitor?.name ?? ""      // kept here so it is known before the first open
    function open() {
        if (shown) return;
        leave.stop();
        input.clear();
        moved = false;
        look("");
        rows.positionViewAtBeginning();
        panel.screen = Quickshell.screens.find(s => s.name === monitor) ?? Quickshell.screens[0];
        panel.visible = true;
        shown = true;
        input.forceActiveFocus();
        refresh();
    }
    function close() {
        if (!shown) return;
        shown = false;
        leave.start();
    }
    Timer { id: leave; interval: 200; onTriggered: panel.visible = false }
    Component.onCompleted: refresh()
    property bool openSoon: !Quickshell.env("MOVIES_HIDDEN")
    onMonitorChanged: if (openSoon && monitor) { openSoon = false; open(); }
    Timer { running: root.openSoon; interval: 600; onTriggered: { root.openSoon = false; root.open(); } }

    IpcHandler {
        target: "movies"
        function toggle(): void { if (root.shown) root.close(); else root.open(); }
        function open(): void { root.open(); }
        function close(): void { root.close(); }
        // Continues what you watched last, without the panel
        function last(): void { if (!root.shown) { input.clear(); root.moved = false; root.look(""); if (root.item?.at || root.chosen?.title.at) root.play(false); } }
        // Opens the panel with something already typed, for scripts
        function find(text: string): void { root.open(); input.text = text; }
    }
    HyprlandFocusGrab { windows: [panel]; active: root.shown; onCleared: root.close() }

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
    component Hint: Row {
        id: hint
        property alias keys: hintKeys.text
        property alias title: hintTitle.text
        signal clicked()
        spacing: 6
        Label { id: hintKeys; color: hintTap.hovered ? root.strong : root.textColor; font.weight: Font.Medium }
        Label { id: hintTitle; color: hintTap.hovered ? root.textColor : root.muted }
        HoverHandler { id: hintTap; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: hint.clicked() }
    }
    // Buttons on the picture
    component Pill: Rectangle {
        id: pill
        property alias title: pillText.text
        property int icon: 0
        property bool main: false
        signal clicked()
        implicitWidth: pillRow.implicitWidth + 34
        implicitHeight: 38
        radius: 19
        color: main ? (pillTap.containsMouse ? Qt.lighter(root.accent, 1.1) : root.accent) : Qt.alpha("white", pillTap.containsMouse ? 0.24 : 0.14)
        scale: pillTap.pressed ? 0.96 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        Behavior on color { ColorAnimation { duration: 160 } }
        Row {
            id: pillRow
            anchors.centerIn: parent
            spacing: 8
            Glyph { visible: pill.icon > 0; text: root.glyph(pill.icon); color: pillText.color; font.pixelSize: 17; anchors.verticalCenter: parent.verticalCenter }
            Label { id: pillText; color: pill.main ? root.bg : "white"; font { pixelSize: 14; weight: Font.DemiBold } anchors.verticalCenter: parent.verticalCenter }
        }
        Tap { id: pillTap; onClicked: pill.clicked() }
    }
    component Arrow: Rectangle {
        id: arrow
        property int icon
        signal clicked()
        width: 30; height: 30; radius: 15
        color: Qt.rgba(0, 0, 0, arrowTap.containsMouse ? 0.6 : 0.38)
        opacity: enabled ? 1 : 0.35
        Behavior on color { ColorAnimation { duration: 160 } }
        Glyph { anchors.centerIn: parent; text: root.glyph(arrow.icon); color: "white"; font.pixelSize: 18 }
        Tap { id: arrowTap; onClicked: arrow.clicked() }
    }

    // The screen behind gets a little darker
    PanelWindow {
        screen: panel.screen
        visible: panel.visible
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        mask: Region {}
        WlrLayershell.namespace: "panel-shade"
        WlrLayershell.layer: WlrLayer.Overlay
        Rectangle { anchors.fill: parent; color: "black"; opacity: root.shown ? 0.32 : 0; Behavior on opacity { NumberAnimation { duration: 160 } } }
    }

    PanelWindow {
        id: panel
        visible: false
        anchors.top: true
        implicitWidth: 780
        implicitHeight: screen ? screen.height : 768
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        mask: Region { item: card }
        WlrLayershell.namespace: "movies"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        RectangularShadow {
            anchors.fill: card
            radius: card.radius
            blur: 44
            offset.y: 12
            color: Qt.rgba(0, 0, 0, 0.42)
            opacity: card.opacity
            scale: card.scale
        }

        Rectangle {
            id: card
            readonly property real rest: Math.round(panel.height * 0.1)
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.shown ? rest : rest - 14
            width: 680
            height: field.height + hero.height + rows.height + footer.height
            radius: 22
            clip: true
            color: Qt.alpha(root.panel, 0.94)      // the blur behind comes from Hyprland
            border { width: 1; color: Qt.alpha(root.textColor, 0.2) }
            opacity: root.shown ? 1 : 0
            scale: root.shown ? 1 : 0.97
            Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 160 } }

            // ---------------- Search ----------------
            Item {
                id: field
                width: parent.width
                height: 60
                MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: input.forceActiveFocus() }
                Glyph {
                    id: reel
                    x: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.glyph(0xf0381)
                    color: root.accent
                    font.pixelSize: 21
                }
                TextInput {
                    id: input
                    anchors { left: reel.right; leftMargin: 14; right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter }
                    focus: true
                    clip: true
                    color: root.strong
                    selectionColor: Qt.alpha(root.accent, 0.35)
                    selectedTextColor: root.strong
                    selectByMouse: true
                    font { family: "Outfit"; pixelSize: 19 }
                    onTextChanged: { root.moved = false; root.look(""); rows.positionViewAtBeginning(); }
                    cursorDelegate: Rectangle {
                        width: 2
                        radius: 1
                        color: root.accent
                        visible: input.activeFocus
                        SequentialAnimation on opacity {
                            running: root.shown
                            loops: Animation.Infinite
                            PauseAnimation { duration: 500 }
                            NumberAnimation { to: 0; duration: 120 }
                            PauseAnimation { duration: 300 }
                            NumberAnimation { to: 1; duration: 120 }
                        }
                    }
                    Keys.onPressed: event => {
                        const ctrl = event.modifiers & Qt.ControlModifier;
                        event.accepted = true;
                        switch (event.key) {
                        case Qt.Key_Escape: if (text) clear(); else root.close(); return;
                        case Qt.Key_Return: case Qt.Key_Enter: root.play(event.modifiers & Qt.ShiftModifier); return;
                        case Qt.Key_Down: root.pick(root.choice + 1); return;
                        case Qt.Key_Up: root.pick(root.choice - 1); return;
                        case Qt.Key_Tab: root.step(1); return;
                        case Qt.Key_Backtab: root.step(-1); return;
                        case Qt.Key_D: if (ctrl) { root.mark(); return; } break;
                        }
                        event.accepted = false;
                    }
                }
                Label {
                    visible: !input.text && !input.preeditText
                    anchors { left: input.left; leftMargin: 3; verticalCenter: parent.verticalCenter }
                    text: "Which film or episode?"
                    color: Qt.alpha(root.muted, 0.85)
                    font.pixelSize: 19
                }
            }

            // ---------------- Where you stopped ----------------
            Item {
                id: hero
                readonly property var film: root.item
                readonly property bool going: film ? root.started(film) : false
                readonly property bool fresh: !!film && !film.missing && !film.pid && !going && !film.finished      // not started
                readonly property real length: film?.length ?? root.shot?.length ?? 0
                y: field.height
                width: parent.width
                height: film ? 318 : 76
                clip: true
                Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                Label {
                    anchors.centerIn: parent
                    visible: !hero.film
                    text: input.text.trim() ? "Nothing on this PC matches “" + input.text.trim() + "”" : root.ready ? "No films found in Movies, Videos or Downloads" : "Looking for your films…"
                    width: Math.min(implicitWidth, parent.width - 60)
                    color: root.muted
                    font.pixelSize: 15
                }

                Item {
                    anchors.fill: parent
                    visible: !!hero.film
                    Rectangle { anchors.fill: parent; color: Qt.darker(root.bg, 1.35) }
                    // Two pictures, so one fades into the next
                    Image {
                        id: old
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                    }
                    Image {
                        id: still
                        readonly property string wantedPicture: root.shot?.picture ?? ""
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        onWantedPictureChanged: {
                            if (!wantedPicture && !root.shot) { tooLong.restart(); return; }
                            tooLong.stop();
                            if (status === Image.Ready) old.source = source;
                            fade.stop();
                            opacity = 0;
                            source = wantedPicture ? "file://" + wantedPicture : "";
                            if (!wantedPicture) old.source = "";
                            else if (status === Image.Ready) fade.restart();
                        }
                        // The last picture may stay for a blink, but never beside another film's name
                        Timer { id: tooLong; interval: 160; onTriggered: if (!root.shot) { old.source = ""; still.source = ""; } }
                        onStatusChanged: if (status === Image.Ready) fade.restart()
                        NumberAnimation { id: fade; target: still; property: "opacity"; from: 0; to: 1; duration: 240; easing.type: Easing.OutCubic }
                    }
                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.34) }
                            GradientStop { position: 0.3; color: Qt.rgba(0, 0, 0, 0.22) }
                            GradientStop { position: 0.72; color: Qt.rgba(0, 0, 0, 0.74) }
                            GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.9) }
                        }
                    }

                    Row {
                        anchors { right: parent.right; rightMargin: 16; top: parent.top; topMargin: 14 }
                        visible: root.chosen?.title.series ?? false
                        spacing: 8
                        Arrow { icon: 0xf0141; enabled: (root.chosen?.index ?? 0) > 0; onClicked: root.step(-1) }
                        Arrow { icon: 0xf0142; enabled: (root.chosen?.index ?? 0) < (root.chosen?.title.items.length ?? 0) - 1; onClicked: root.step(1) }
                    }

                    Column {
                        anchors { left: parent.left; leftMargin: 24; right: parent.right; rightMargin: 24; bottom: parent.bottom; bottomMargin: 20 }
                        spacing: 0
                        Label {
                            function t2(x, t) { return t.at && root.chosen.index === t.now ? "Up next" : "Not watched yet"; }
                            width: parent.width
                            text: {
                                if (!hero.film) return "";
                                let ep = root.episode(hero.film, true);
                                if (hero.fresh) return t2(hero.film, root.chosen.title);
                                return root.chosen.title.name + (root.chosen.title.year ? "  ·  " + root.chosen.title.year : "") + (ep ? "  ·  " + ep : "");
                            }
                            color: Qt.rgba(1, 1, 1, 0.8)
                            font { pixelSize: 13; weight: Font.Medium }
                        }
                        Label {
                            width: parent.width
                            visible: text !== "" && !hero.fresh
                            text: hero.film?.title ?? ""
                            color: "white"
                            font { pixelSize: 17; weight: Font.DemiBold }
                        }
                        Item { width: 1; height: 8 }
                        Label {
                            width: parent.width
                            text: {
                                let x = hero.film, t = root.chosen?.title;
                                if (!x) return "";
                                if (x.missing) return "This file is no longer here";
                                if (x.pid) return "Playing now";
                                if (hero.going) return "You stopped at " + root.clock(x.pos);
                                if (x.finished) return "You finished this one";
                                return t.name;       // not started: its name is what matters
                            }
                            color: "white"
                            font { pixelSize: 30; weight: Font.DemiBold }
                        }
                        Label {
                            width: parent.width
                            topPadding: 2
                            text: {
                                let x = hero.film, t = root.chosen?.title, parts = [];
                                if (!x) return "";
                                if (hero.going) parts.push(root.span(x.length - x.pos) + " left of " + root.span(x.length), (x.missing ? "last watched " : "") + root.when(x.at));
                                else if (x.finished) parts.push(root.when(x.at));
                                else {
                                    let ep = root.episode(x, true);
                                    if (ep) parts.push(ep + (x.title ? ": " + x.title : ""));
                                    else if (t.year) parts.push(t.year);
                                    if (hero.length) parts.push(root.span(hero.length));
                                    let before = t.items[t.last];
                                    if (t.at && root.chosen.index === t.now && before) parts.push("you finished " + (root.episode(before) || "the last one") + " " + root.when(before.at));
                                }
                                return parts.join("  ·  ");
                            }
                            color: Qt.rgba(1, 1, 1, 0.8)
                            font.pixelSize: 14
                        }
                        Label {                 // the last thing that was said
                            width: parent.width
                            topPadding: 7
                            visible: hero.going && (hero.film?.words?.length ?? 0) > 0
                            text: visible ? "“" + hero.film.words.slice(-2).join(" ") + "”" : ""
                            color: Qt.rgba(1, 1, 1, 0.72)
                            font { pixelSize: 14; italic: true }
                        }
                        Item { width: 1; height: 14; visible: hero.going }
                        Rectangle {
                            visible: hero.going
                            width: parent.width
                            height: 4
                            radius: 2
                            color: Qt.rgba(1, 1, 1, 0.24)
                            Rectangle {
                                width: hero.going ? Math.max(4, parent.width * Math.min(1, hero.film.pos / hero.film.length)) : 0
                                height: 4
                                radius: 2
                                color: root.accent
                                Behavior on width { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                            }
                        }
                        Item { width: 1; height: 16 }
                        Row {
                            spacing: 10
                            visible: !!hero.film && !hero.film.missing
                            Pill {
                                main: true
                                icon: 0xf040a
                                title: !hero.film ? "" : hero.film.pid ? "Go to it" : hero.going ? "Continue" : hero.film.finished ? "Watch again" : "Play"
                                onClicked: root.play(false)
                            }
                            Pill {
                                visible: hero.going && !hero.film.pid
                                icon: 0xf0459
                                title: "Start over"
                                onClicked: root.play(true)
                            }
                        }
                        Label {
                            visible: hero.film?.missing ?? false
                            width: parent.width
                            text: "It was deleted, renamed, or is on a disk that isn't connected."
                            color: Qt.rgba(1, 1, 1, 0.8)
                            font.pixelSize: 14
                        }
                    }
                }
            }

            // ---------------- Everything that matches ----------------
            ListView {
                id: rows
                readonly property int tall: 44
                y: hero.y + hero.height
                x: 8
                width: parent.width - 16
                height: root.results.length > 1 ? Math.min(root.results.length, 4.5) * tall + 16 : 0
                Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                header: Item { height: 8 }
                footer: Item { height: 8 }
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: root.results
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property var film: modelData.title.items[modelData.index]
                    readonly property bool chosen: root.choice === index
                    width: rows.width
                    height: rows.tall
                    radius: 11
                    color: chosen ? root.surfaceHover : rowTap.containsMouse ? Qt.alpha(root.textColor, 0.05) : "transparent"
                    Tap { id: rowTap; onClicked: root.pick(row.index); onDoubleClicked: root.play(false) }
                    Label {
                        id: name
                        anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                        width: Math.min(implicitWidth, parent.width * 0.5)
                        text: row.modelData.title.name + (row.modelData.title.year ? "  " + row.modelData.title.year : "")
                        font { pixelSize: 14; weight: Font.Medium }
                    }
                    Label {
                        anchors { left: name.right; leftMargin: 12; right: gauge.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        text: root.summary(row.modelData)
                        color: root.muted
                        font.pixelSize: 13
                    }
                    Rectangle {
                        id: gauge
                        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        visible: root.started(row.film)
                        width: visible ? 70 : 0
                        height: 3
                        radius: 1.5
                        color: Qt.alpha(root.textColor, 0.16)
                        Rectangle { width: row.film.length ? parent.width * Math.min(1, row.film.pos / row.film.length) : 0; height: 3; radius: 1.5; color: root.accent }
                    }
                }
            }

            // ---------------- Keys ----------------
            Item {
                id: footer
                anchors.bottom: parent.bottom
                width: parent.width
                height: root.item ? 38 : 0
                visible: height > 0
                Rectangle { x: 1; width: parent.width - 2; height: 1; color: root.hairline }
                Row {
                    anchors { left: parent.left; leftMargin: 22; verticalCenter: parent.verticalCenter }
                    spacing: 20
                    Hint { keys: "Enter"; title: hero.going && !hero.film.pid ? "Continue" : "Play"; onClicked: root.play(false) }
                    Hint { visible: hero.going && !hero.film.pid; keys: "Shift Enter"; title: "Start over"; onClicked: root.play(true) }
                    Hint { visible: root.chosen?.title.series ?? false; keys: "Tab"; title: "Next episode"; onClicked: root.step(1) }
                }
                Hint {
                    anchors { right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter }
                    visible: !!hero.film && !hero.film.missing && !hero.film.pid
                    keys: "Ctrl D"
                    title: hero.film?.finished ? "Mark as not watched" : "Mark as watched"
                    onClicked: root.mark()
                }
            }
        }
    }
}
