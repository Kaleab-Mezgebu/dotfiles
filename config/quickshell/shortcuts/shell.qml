import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Effects
import "keys.js" as Keyboard

// Shortcuts: see them all, click one and press the new keys. Super+/ (see toggle.sh).
// The list comes from ~/.config/hypr/shortcuts.lua; your changes go to shortcuts.conf next to it.
ShellRoot {
    id: root

    // ---- Theme (follows the theme switcher) ----
    property color bg: theme.colors?.bg ?? "#1a1b26"
    readonly property color panel: Qt.tint(bg, Qt.alpha(textColor, 0.06))    // one step lighter than windows, so a panel stands out from them
    property color textColor: theme.colors?.text ?? "#c6d0f5"
    property color muted: Qt.tint(theme.colors?.muted ?? "#8f93b3", Qt.alpha(textColor, 0.15))     // reads on a selected row too
    property color accent: theme.colors?.accent ?? "#99d1db"
    property color warm: theme.colors?.yellow ?? "#e6c85c"
    readonly property color strong: bg.hslLightness > 0.5 ? Qt.darker(textColor, 1.25) : Qt.tint(textColor, Qt.alpha("white", 0.35))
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
    function glyph(code) { return String.fromCodePoint(code); }

    // ---- The keyboard: which name belongs to which key ----
    property var names: ({})
    Process {
        running: true
        command: ["xkbcli", "dump-keymap-wayland"]
        stdout: StdioCollector { onStreamFinished: root.names = Keyboard.keyboard(text) }
    }

    // ---- The shortcuts ----
    property var all: []                // [{ kind: keys|new|fixed, section, id, title, first, keys, command, problem }]
    readonly property var byId: { let m = {}; for (let s of all) m[s.id] = s; return m; }
    readonly property var differ: all.filter(s => s.kind === "keys" && !equal(s.keys, s.first))
    readonly property string panelId: "Shortcuts"         // the one that opens this panel
    FileView {
        id: live
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/hypr/" + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") + "/shortcuts"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.read(text())
    }
    FileView {
        id: file
        path: root.home + "/.config/hypr/shortcuts.conf"
        blockLoading: true
        blockWrites: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onSaved: reloader.running = true
        onSaveFailed: root.say("Couldn't save to ~/.config/hypr/shortcuts.conf")
    }
    Process {
        id: reloader
        command: ["hyprctl", "reload"]
        onExited: { live.reload(); check.restart(); }
    }
    Timer {                             // Hyprland refused a key: say so
        id: check
        interval: 250
        onTriggered: { let bad = root.all.find(s => s.problem); if (bad) root.say("Hyprland doesn't know those keys for “" + bad.title + "”"); }
    }
    function read(text) {
        let list = [], n = 0;
        for (let line of text.split("\n")) {
            let p = line.split("\t");
            if (p.length < 7) continue;
            let id = p[0] === "keys" ? p[2] : p[0] + ":" + (p[2] || n++);
            list.push({ kind: p[0], section: p[1], id: id, name: p[2], title: p[2].replace(/ #\d+$/, ""), first: p[3], keys: p[4], command: p[5], problem: p[6] === "problem" });
        }
        all = list;
    }
    function equal(a, b) { return Keyboard.id(a, names) === Keyboard.id(b, names); }
    function label(keys) { return Keyboard.say(keys, names); }

    // ---- Changing them ----
    // Your changes, as they are in the file: { keys: { name: keys, or "" for off }, own: [{ name, keys, command }] }
    function changes() {
        let c = { keys: {}, own: [] };
        for (let line of file.text().split("\n")) {
            let p = line.split("\t");
            if (p[0] === "keys" && p[2]) c.keys[p[1]] = p[2];
            else if (p[0] === "off" && p[1]) c.keys[p[1]] = "";
            else if (p[0] === "new" && p[3]) c.own.push({ name: p[1], keys: p[2], command: p[3] });
        }
        return c;
    }
    property var past: []               // earlier versions of the file, for undo
    function save(c) {
        let text = "# Made by the shortcut panel (Super + /). shortcuts.lua explains the lines.\n";
        for (let name in c.keys) text += c.keys[name] ? "keys\t" + name + "\t" + c.keys[name] + "\n" : "off\t" + name + "\n";
        for (let o of c.own) text += "new\t" + o.name + "\t" + o.keys + "\t" + o.command + "\n";
        past = past.concat(file.text());
        file.setText(text);
    }
    function undo() {
        if (!past.length || recording) return;
        file.setText(past[past.length - 1] || "\n");
        past = past.slice(0, -1);
        say("Undone");
    }
    // Gives shortcuts new keys: [[shortcut, keys], ...]
    function put(list) {
        let c = changes();
        for (let [s, keys] of list) {
            if (s.kind === "new") { let o = c.own.find(o => o.name === s.name); if (o) o.keys = keys; }
            else if (equal(keys, s.first)) delete c.keys[s.id];
            else c.keys[s.id] = keys;
        }
        save(c);
    }
    function remove(s) {
        let c = changes();
        c.own = c.own.filter(o => o.name !== s.name);
        save(c);
        stop();
        input.clear();
        say("“" + s.title + "” deleted", true);
    }
    function turnOff(s) {
        put([[s, ""]]);
        stop();
        say("“" + s.title + "” is off", true);
    }
    function resetAll() {
        let c = changes(), off = [];
        for (let o of c.own)            // an original shortcut needs its keys back
            if (o.keys && all.some(s => s.kind === "keys" && equal(s.first, o.keys))) { o.keys = ""; off.push(o.name); }
        c.keys = {};
        save(c);
        sure = false;
        say(off.length ? "All back to the original. Without keys now: " + off.join(", ") : "All back to the original", true);
    }
    property bool sure: false           // asking before that

    // ---- Recording ----
    property string recording: ""       // the id of the shortcut that waits for keys; "+" is a new one
    property var fresh: null            // the new one: { title, command }
    property var down: []               // modifiers held right now
    property var tried: null            // { keys, text, warn, swap, take, takeText }
    readonly property var target: recording === "+" ? { id: "+", kind: "new", title: fresh?.title ?? "", first: "", keys: "" } : byId[recording] ?? null
    // While you press the new keys, they must not do what they do now: Hyprland has a mode without shortcuts for it.
    // toggle.sh ends that mode too, whatever happens to this panel.
    onRecordingChanged: setMode()
    function setMode() {
        if (mode.running) return;       // it looks again when it is done
        mode.quiet = recording !== "";
        mode.command = ["hyprctl", "dispatch", 'hl.dsp.submap("' + (mode.quiet ? "shortcut-recording" : "reset") + '")'];
        mode.running = true;
    }
    Process { id: mode; property bool quiet: false; onExited: if (quiet !== (root.recording !== "")) root.setMode() }
    function start(id) {
        let s = byId[id];
        if (id !== "+" && (!s || s.kind === "fixed")) return;
        if (id !== "+") fresh = null;
        note = null;
        sure = false;
        down = [];
        tried = null;
        recording = id;
        recorder.forceActiveFocus();
        Qt.callLater(() => { let at = rows.findIndex(r => r.id === id); if (at >= 0) { choice = at; view.positionViewAtIndex(at, ListView.Contain); } });
    }
    function stop() {
        recording = "";
        fresh = null;
        tried = null;
        down = [];
        input.forceActiveFocus();
    }
    function press(mods, key) { offer(Keyboard.join(mods, key)); }
    function offer(keys) {
        let s = target, k = Keyboard.parse(keys), strongMods = k.mods.filter(m => m !== "SHIFT");
        if (s.keys && equal(keys, s.keys)) {
            stop();
            say("“" + s.title + "” keeps " + label(keys));
            return;
        }
        if (Keyboard.types(k.key) && !strongMods.length) {
            tried = { keys: keys, warn: true, text: "You need " + label(keys) + " for typing. Hold Super, Ctrl or Alt with it." };
            return;
        }
        // With only Ctrl or Alt, programs lose something they may use themselves
        let costs = Keyboard.types(k.key) && strongMods.length === 1 && strongMods[0] !== "SUPER";
        let others = all.filter(o => o.id !== s.id && o.keys && equal(o.keys, keys));
        if (others.length) {
            let fixed = others.find(o => o.kind === "fixed"), own = others.find(o => o.id === panelId), list = others.map(o => "“" + o.title + "”").join(" and ");
            if (fixed) tried = { keys: keys, warn: true, text: (fixed.title ? "“" + fixed.title + "” always uses these" : "Your own settings files use these") + ". Try other keys." };
            else if (own && !s.keys) tried = { keys: keys, warn: true, text: "These open this panel. Try other keys." };
            else tried = {
                keys: keys, warn: true, text: list + (others.length > 1 ? " use these now." : " uses these now."),
                swap: s.keys && others.length === 1 ? others[0] : null,
                take: own ? null : others, takeText: others.length === 1 ? "Turn that one off" : "Turn those off"
            };
            return;
        }
        if (costs) {
            tried = { keys: keys, warn: false, text: "Programs may use this too, and won't get it any more.", take: [], takeText: "Use it anyway" };
            return;
        }
        finish(keys, []);
    }
    function swap() {
        let s = target, other = tried.swap, keys = tried.keys, old = s.keys;
        finish(keys, [[other, old]], "“" + other.title + "” is now " + label(old));
    }
    function take() { finish(tried.keys, tried.take.map(o => [o, ""]), tried.take.length ? tried.take.map(o => "“" + o.title + "”").join(" and ") + (tried.take.length > 1 ? " are off" : " is off") : ""); }
    // The first button, for Enter
    function agree() { if (tried?.swap) swap(); else if (tried?.take) take(); }
    function finish(keys, others, also) {
        let s = target, more = null;
        if (recording === "+") {
            let c = changes(), title = fresh.title, n = 1;
            while (c.own.some(o => o.name === title) || byId[title]) title = fresh.title + " " + ++n;
            for (let [o, k] of others) { if (o.kind === "new") c.own.find(x => x.name === o.name).keys = k; else if (equal(k, o.first)) delete c.keys[o.id]; else c.keys[o.id] = k; }
            c.own.push({ name: title, keys: keys, command: fresh.command });
            save(c);
            stop();
            keep = "new:" + title;
            say(label(keys) + " opens “" + title + "”" + (also ? "   ·   " + also : ""), true);
            return;
        }
        if (!others.length) more = siblings(s, keys);
        put([[s, keys]].concat(others));
        stop();
        say("“" + s.title + "” is now " + label(keys) + (also ? "   ·   " + also : ""), true, more);
    }
    // You gave Workspace 3 Alt instead of Super: offer the same for all of them
    function siblings(s, keys) {
        let name = s.kind === "keys" ? Keyboard.family(s.title) : "", was = Keyboard.parse(s.keys || s.first), now = Keyboard.parse(keys);
        if (!name || was.key.toLowerCase() !== now.key.toLowerCase()) return null;
        let group = all.filter(o => o.kind === "keys" && o.id !== s.id && Keyboard.family(o.title) === name), ids = group.map(o => o.id).concat(s.id);
        let list = group.map(o => [o, Keyboard.join(now.mods, Keyboard.parse(o.keys || o.first).key)]);
        if (!group.length || list.some(([o, k]) => all.some(x => !ids.includes(x.id) && x.keys && equal(x.keys, k)))) return null;
        return { list: list, text: "Do this for all " + ids.length, done: "All " + ids.length + " “" + name + "” shortcuts now use " + now.mods.map(m => label(m)).join(" + ") };
    }
    function original(s) { offer(s.first); }

    // ---- What happened, at the bottom ----
    property var note: null             // { text, undo, more }
    function say(text, undo, more) { note = { text: text, undo: !!undo, more: more ?? null }; if (more) noteTimer.stop(); else noteTimer.restart(); }
    Timer { id: noteTimer; interval: 12000; onTriggered: root.note = null }

    // ---- The rows: shortcuts, or programs to add ----
    property bool adding: false
    property string keep: ""            // choose this one once it is in the list
    property int choice: 0
    readonly property var rows: adding ? programs() : shortcuts()
    onRowsChanged: {
        if (keep) { let at = rows.findIndex(r => r.id === keep); if (at >= 0) { choice = at; keep = ""; Qt.callLater(() => view.positionViewAtIndex(at, ListView.Contain)); return; } }
        if (!rows[choice] || rows[choice].head) choice = Math.max(0, rows.findIndex(r => !r.head));
    }
    function shortcuts() {
        let words = input.text.toLowerCase().split(/[\s+]+/).filter(w => w), out = [], sections = [];
        let shown = all.filter(s => {
            if (!s.title) return false;
            let text = (s.title + " " + s.section).toLowerCase(), caps = Keyboard.caps(s.keys, names).map(c => c.toLowerCase());
            return words.every(w => text.includes(w) || caps.includes(w) || w === "changed" && s.kind === "keys" && !equal(s.keys, s.first));
        });
        if (recording === "+") out.push({ id: "+" });
        for (let s of shown) if (!sections.includes(s.section)) sections.push(s.section);
        sections = sections.filter(n => n === "Your own").concat(sections.filter(n => n !== "Your own"));      // yours come first
        for (let name of sections) {
            out.push({ id: "head:" + name, head: name });
            for (let s of shown) if (s.section === name) out.push({ id: s.id });
        }
        return out;
    }
    function quote(text) { return "'" + text.replace(/'/g, "'\\''") + "'"; }
    function programs() {
        let typed = input.text.trim(), words = typed.toLowerCase().split(/\s+/).filter(w => w), out = [];
        let fits = DesktopEntries.applications.values.filter(a => !a.noDisplay && words.every(w => (a.name + " " + a.genericName + " " + a.keywords.join(" ")).toLowerCase().includes(w)));
        let first = a => typed && a.name.toLowerCase().startsWith(typed.toLowerCase()) ? 0 : typed && a.name.toLowerCase().includes(typed.toLowerCase()) ? 1 : 2;
        fits.sort((a, b) => first(a) - first(b) || a.name.localeCompare(b.name));
        let seen = {};
        for (let a of fits) {
            if (seen[a.name]) continue;
            seen[a.name] = true;
            // A program for the terminal needs one around it
            let command = a.runInTerminal ? "kitty " + Array.from(a.command).map(quote).join(" ") : "gtk-launch " + quote(a.id);
            out.push({ id: "app:" + a.id, app: a.name, icon: a.icon, about: a.genericName || a.comment, command: command });
        }
        if (typed) {
            let site = /^(https?:\/\/\S+|[\w-]+(\.[\w-]+)*\.[a-z]{2,}(\/\S*)?)$/i.test(typed);
            let web = { id: "web", app: typed.replace(/^https?:\/\/(www\.)?/, "").replace(/\/$/, ""), glyph: 0xf059f, about: "Open this website", command: "xdg-open " + quote(/^https?:/.test(typed) ? typed : "https://" + typed) };
            let run = { id: "run", app: typed, glyph: 0xf018d, about: "Run this command", command: typed };
            if (site) out.unshift(web); else out.push(run);
        }
        return out;
    }
    function add(row) {
        fresh = { title: row.app.replace(/\t/g, " "), command: row.command };
        adding = false;
        input.clear();
        start("+");
    }
    function startAdding() { if (recording) stop(); note = null; sure = false; adding = true; input.clear(); choice = 0; view.positionViewAtBeginning(); input.forceActiveFocus(); }
    function move(by) {
        let at = choice + by;
        while (rows[at]?.head) at += by > 0 ? 1 : -1;
        if (!rows[at]) return;
        choice = at;
        view.positionViewAtIndex(at === 1 && rows[0].head ? 0 : at, ListView.Contain);
    }
    function use(row) { if (!row || row.head) return; if (adding) add(row); else start(row.id); }

    // ---- Opening and closing ----
    property bool shown: false
    readonly property string monitor: Hyprland.focusedMonitor?.name ?? ""
    function open() {
        if (shown) return;
        panel.screen = Quickshell.screens.find(s => s.name === monitor) ?? Quickshell.screens[0];
        panel.visible = true;
        shown = true;
        input.forceActiveFocus();
    }
    function close() { shown = false; recording = ""; leave.start(); }
    Timer { id: leave; interval: 220; onTriggered: Qt.quit() }
    onMonitorChanged: if (monitor) open()
    Timer { running: true; interval: 500; onTriggered: root.open() }
    IpcHandler {
        target: "shortcuts"
        function close(): void { root.close(); }
    }
    HyprlandFocusGrab { windows: [panel]; active: root.shown; onCleared: root.close() }

    // ---- Building blocks ----
    component Label: Text {
        color: root.textColor
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font { family: "Outfit"; pixelSize: 14 }
    }
    component Glyph: Text {
        color: root.textColor
        font { family: "Symbols Nerd Font"; pixelSize: 18 }
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
    component Tap: MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor }
    component Pill: Rectangle {
        id: pill
        property alias title: pillText.text
        property bool main: false
        signal clicked()
        implicitWidth: pillText.implicitWidth + 26
        implicitHeight: 30
        radius: 15
        color: main ? (pillTap.containsMouse ? Qt.lighter(root.accent, 1.1) : root.accent) : Qt.alpha(root.textColor, pillTap.containsMouse ? 0.18 : 0.1)
        scale: pillTap.pressed ? 0.96 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        Behavior on color { ColorAnimation { duration: 160 } }
        Label { id: pillText; anchors.centerIn: parent; color: pill.main ? root.bg : root.textColor; font { pixelSize: 13; weight: Font.DemiBold } }
        Tap { id: pillTap; onClicked: pill.clicked() }
    }
    // One key, drawn like a key
    component Cap: Rectangle {
        id: cap
        property string text
        property bool lit: false
        width: Math.max(28, capText.implicitWidth + 16)
        height: 28
        radius: 7
        color: lit ? Qt.alpha(root.accent, 0.55) : Qt.alpha(root.textColor, 0.2)
        Rectangle {
            width: parent.width
            height: parent.height - 2
            radius: parent.radius
            color: cap.lit ? root.accent : Qt.tint(root.bg, Qt.alpha(root.textColor, 0.13))
        }
        Label { id: capText; anchors.centerIn: parent; anchors.verticalCenterOffset: -1; text: cap.text; color: cap.lit ? root.bg : root.strong; font { pixelSize: 13; weight: Font.Medium } }
    }
    component Caps: Row {
        id: capsRow
        property var list: []
        property bool lit: false
        spacing: 5
        Repeater { model: capsRow.list; Cap { required property string modelData; text: modelData; lit: capsRow.lit } }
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
        implicitWidth: 820
        implicitHeight: screen ? screen.height : 768
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        mask: Region { item: card }
        WlrLayershell.namespace: "shortcuts"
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
            width: 700
            height: Math.min(Math.round(panel.height * 0.82), 720)
            radius: 22
            clip: true
            color: Qt.alpha(root.panel, 0.94)      // the blur behind comes from Hyprland
            border { width: 1; color: Qt.alpha(root.textColor, 0.2) }
            opacity: root.shown ? 1 : 0
            scale: root.shown ? 1 : 0.97
            Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 160 } }

            // Takes the keys while recording
            Item {
                id: recorder
                Keys.onPressed: event => {
                    event.accepted = true;
                    if (event.isAutoRepeat || !root.recording) return;
                    let code = event.nativeScanCode, mod = Keyboard.modifier(code, root.names);
                    if (mod) { if (!root.down.includes(mod)) root.down = root.down.concat(mod); root.tried = null; return; }
                    if (Keyboard.skip(code, root.names)) return;
                    let mods = root.down.slice();
                    for (let [flag, name] of [[Qt.MetaModifier, "SUPER"], [Qt.ControlModifier, "CTRL"], [Qt.AltModifier, "ALT"], [Qt.ShiftModifier, "SHIFT"]])
                        if (event.modifiers & flag && !mods.includes(name)) mods.push(name);
                    if (!mods.length && event.key === Qt.Key_Escape) { root.stop(); return; }
                    if (!mods.length && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (root.tried?.swap || root.tried?.take)) { root.agree(); return; }
                    root.press(mods, Keyboard.write(code, root.names));
                }
                Keys.onReleased: event => {
                    event.accepted = true;
                    let mod = event.isAutoRepeat ? "" : Keyboard.modifier(event.nativeScanCode, root.names);
                    if (mod) root.down = root.down.filter(m => m !== mod);
                }
            }

            // ---------------- Search ----------------
            Item {
                id: field
                width: parent.width
                height: 62
                MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: { if (root.recording) root.stop(); input.forceActiveFocus(); } }
                Glyph {
                    id: sign
                    x: 22
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.glyph(root.adding ? 0xf0415 : 0xf030c)
                    color: root.accent
                    font.pixelSize: 21
                }
                TextInput {
                    id: input
                    anchors { left: sign.right; leftMargin: 14; right: addButton.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    focus: true
                    clip: true
                    color: root.strong
                    selectionColor: Qt.alpha(root.accent, 0.35)
                    selectedTextColor: root.strong
                    selectByMouse: true
                    font { family: "Outfit"; pixelSize: 19 }
                    onTextChanged: { if (root.note?.more) root.note = null; root.choice = 0; if (root.rows[0]?.head) root.choice = 1; view.positionViewAtBeginning(); }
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
                        case Qt.Key_Escape:
                            if (root.sure) root.sure = false;
                            else if (text) clear();
                            else if (root.adding) { root.adding = false; root.choice = 0; }
                            else root.close();
                            return;
                        case Qt.Key_Return: case Qt.Key_Enter: if (root.sure) root.resetAll(); else root.use(root.rows[root.choice]); return;
                        case Qt.Key_Down: root.move(1); return;
                        case Qt.Key_Up: root.move(-1); return;
                        case Qt.Key_PageDown: for (let i = 0; i < 8; i++) root.move(1); return;
                        case Qt.Key_PageUp: for (let i = 0; i < 8; i++) root.move(-1); return;
                        case Qt.Key_N: if (ctrl) { root.startAdding(); return; } break;
                        case Qt.Key_Z: if (ctrl && root.past.length) { root.undo(); return; } break;
                        }
                        event.accepted = false;
                    }
                }
                Label {
                    visible: !input.text && !input.preeditText
                    anchors { left: input.left; leftMargin: 3; right: input.right; verticalCenter: parent.verticalCenter }
                    text: root.adding ? "A program, website or command" : "Search shortcuts"
                    color: Qt.alpha(root.muted, 0.85)
                    font.pixelSize: 19
                }
                Pill {
                    id: addButton
                    anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                    title: root.adding ? "Back" : "Add your own"
                    onClicked: if (root.adding) { root.adding = false; root.choice = 0; input.clear(); input.forceActiveFocus(); } else root.startAdding()
                }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.hairline }
            }

            // ---------------- The list ----------------
            ListView {
                id: view
                anchors { top: field.bottom; bottom: footer.top; left: parent.left; right: parent.right }
                clip: true
                topMargin: 6
                bottomMargin: 10
                boundsBehavior: Flickable.StopAtBounds
                model: ScriptModel { values: root.rows; objectProp: "id" }
                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool isApp: modelData.app !== undefined
                    readonly property var it: modelData.id === "+" ? root.target : root.byId[modelData.id] ?? null
                    readonly property bool active: root.recording !== "" && root.recording === modelData.id
                    readonly property bool chosen: root.choice === index
                    readonly property bool fixed: it?.kind === "fixed"
                    readonly property bool changed: !!it && it.kind === "keys" && !root.equal(it.keys, it.first)
                    width: view.width
                    height: modelData.head ? 38 : active ? 98 : isApp ? 48 : 42
                    opacity: root.recording !== "" && !active ? 0.35 : 1
                    Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 160 } }

                    Label {
                        visible: !!row.modelData.head
                        anchors { left: parent.left; leftMargin: 24; bottom: parent.bottom; bottomMargin: 7 }
                        text: row.modelData.head ?? ""
                        color: root.accent
                        font { pixelSize: 13; weight: Font.DemiBold }
                    }
                    Rectangle {
                        visible: !row.modelData.head
                        anchors { fill: parent; leftMargin: 10; rightMargin: 10; topMargin: 1; bottomMargin: 1 }
                        radius: 12
                        clip: true
                        color: row.active ? Qt.alpha(root.accent, 0.13) : Qt.alpha(root.textColor, row.chosen && !root.recording ? 0.1 : 0)
                        Behavior on color { ColorAnimation { duration: 120 } }
                        MouseArea {
                            anchors.fill: parent
                            enabled: !row.active
                            hoverEnabled: true
                            cursorShape: row.fixed ? Qt.ArrowCursor : Qt.PointingHandCursor
                            // Only a mouse that moves chooses, not a list that scrolls under it
                            onPositionChanged: if (!root.recording) root.choice = row.index
                            onClicked: if (root.recording && root.recording !== row.modelData.id) root.stop(); else root.use(row.modelData)
                        }

                        // A program to add
                        Row {
                            visible: row.isApp
                            anchors { left: parent.left; leftMargin: 14; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                            spacing: 13
                            Item {
                                width: 28; height: 28
                                anchors.verticalCenter: parent.verticalCenter
                                Image {
                                    id: picture
                                    anchors.fill: parent
                                    source: row.modelData.icon ? Quickshell.iconPath(row.modelData.icon, true) : ""
                                    sourceSize { width: 56; height: 56 }
                                    asynchronous: true
                                }
                                Glyph { anchors.centerIn: parent; visible: !picture.source.toString(); text: root.glyph(row.modelData.glyph ?? 0xf08c6); color: root.muted; font.pixelSize: 21 }
                            }
                            Label { id: appName; anchors.verticalCenter: parent.verticalCenter; text: row.modelData.app ?? ""; width: Math.min(implicitWidth, 330); color: root.strong; font.pixelSize: 15 }
                            Label { anchors.verticalCenter: parent.verticalCenter; text: row.modelData.about ?? ""; width: Math.max(0, parent.width - 28 - appName.width - 26); color: root.muted; font.pixelSize: 13 }
                        }

                        // A shortcut
                        Item {
                            visible: !row.isApp
                            width: parent.width
                            height: 40
                            Label {
                                id: title
                                x: 14
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, parent.width - keysArea.width - 190)
                                text: row.it?.title ?? ""
                                color: row.fixed ? root.muted : root.strong
                                font.pixelSize: 15
                            }
                            Label {     // what it was before you changed it
                                visible: row.changed && !row.active
                                anchors { left: title.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
                                text: "was " + root.label(row.it?.first ?? "")
                                color: Qt.alpha(root.muted, 0.8)
                                font.pixelSize: 12
                            }
                            Item {
                                id: keysArea
                                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                width: caps.visible ? caps.width : none.width
                                height: 28
                                Caps {
                                    id: caps
                                    visible: list.length > 0
                                    lit: row.active
                                    opacity: row.fixed ? 0.6 : 1
                                    list: row.active ? Keyboard.caps(root.tried ? root.tried.keys : root.down.join(" + "), root.names) : Keyboard.caps(row.it?.keys ?? "", root.names)
                                }
                                Label {
                                    id: none
                                    visible: !caps.visible
                                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                    text: row.active ? "Press the new keys" : "Off"
                                    color: row.active ? root.accent : root.muted
                                    font { pixelSize: 14; weight: Font.Medium }
                                    SequentialAnimation on opacity {
                                        running: row.active
                                        loops: Animation.Infinite
                                        alwaysRunToEnd: true
                                        NumberAnimation { to: 0.45; duration: 700; easing.type: Easing.InOutSine }
                                        NumberAnimation { to: 1; duration: 700; easing.type: Easing.InOutSine }
                                    }
                                }
                            }
                        }
                        // While it waits for keys
                        Item {
                            visible: row.active
                            y: 42
                            width: parent.width
                            height: 50
                            Label {
                                anchors { left: parent.left; leftMargin: 14; right: choices.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                text: root.tried?.text ?? "Hold Super, Ctrl or Alt and press a key"
                                color: root.tried?.warn ? root.warm : root.muted
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                font.pixelSize: 13
                                lineHeight: 0.95
                            }
                            Row {
                                id: choices
                                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                spacing: 7
                                Pill { visible: !!root.tried?.swap; main: true; title: "Swap them"; onClicked: root.swap() }
                                Pill { visible: !!root.tried?.take; main: !root.tried?.swap; title: root.tried?.takeText ?? ""; onClicked: root.take() }
                                Pill { visible: !root.tried && row.active && row.it?.kind === "keys" && row.changed; title: "Back to " + root.label(row.it?.first ?? ""); onClicked: root.original(row.it) }
                                Pill { visible: !root.tried && row.active && row.it?.kind === "keys" && row.it.keys !== "" && row.it.id !== root.panelId; title: "Turn off"; onClicked: root.turnOff(row.it) }
                                Pill { visible: !root.tried && row.active && row.it?.kind === "new" && row.modelData.id !== "+"; title: "Delete"; onClicked: root.remove(row.it) }
                                Pill { title: "Cancel"; onClicked: root.stop() }
                            }
                        }
                    }
                }
                Rectangle {             // where you are in the list
                    anchors { right: parent.right; rightMargin: 3 }
                    visible: view.contentHeight > view.height
                    width: 3
                    radius: 1.5
                    height: Math.max(30, view.height * view.visibleArea.heightRatio)
                    y: view.visibleArea.yPosition * view.height
                    color: Qt.alpha(root.textColor, 0.16)
                }
                Label {
                    anchors.centerIn: parent
                    visible: !root.rows.length
                    text: !root.all.length ? "The shortcut list is missing. Run: hyprctl reload" : "No shortcut matches “" + input.text.trim() + "”"
                    color: root.muted
                    font.pixelSize: 15
                }
            }

            // ---------------- What happened, and help ----------------
            Item {
                id: footer
                anchors.bottom: parent.bottom
                width: parent.width
                height: 50
                Rectangle { width: parent.width; height: 1; color: root.hairline }
                Label {
                    anchors { left: parent.left; leftMargin: 24; right: buttons.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    text: root.sure ? (root.differ.length === 1 ? "Give the changed shortcut its" : "Give all " + root.differ.length + " changed shortcuts their") + " first keys back? Your own stay."
                        : root.note ? root.note.text
                        : root.recording ? "Esc cancels"
                        : root.adding ? "Choose what to open. Next, you press the keys."
                        : "Click a shortcut, then press the new keys"
                    color: root.sure || root.note ? root.textColor : root.muted
                    font.pixelSize: 13
                }
                Row {
                    id: buttons
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    spacing: 7
                    Pill { visible: root.sure; main: true; title: "Reset all"; onClicked: root.resetAll() }
                    Pill { visible: root.sure; title: "Cancel"; onClicked: root.sure = false }
                    Pill { visible: !root.sure && !!root.note?.more; main: true; title: root.note?.more?.text ?? ""; onClicked: { let m = root.note.more; root.put(m.list); root.say(m.done, true); } }
                    Pill { visible: !root.sure && !!root.note?.undo; title: "Undo"; onClicked: root.undo() }
                    Pill { visible: !root.sure && !root.note && !root.recording && !root.adding && root.differ.length > 0; title: "Reset all"; onClicked: root.sure = true }
                }
            }
        }
    }
}
