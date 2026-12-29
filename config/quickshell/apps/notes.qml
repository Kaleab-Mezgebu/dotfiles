//@ pragma AppId desktop-notes
import Quickshell
import Quickshell.Io
import QtQuick
import qs.kit
import "kit/sums.js" as Sums

// Notes: sheets of paper. A line that ends with = gets its answer, a line that starts with - can be ticked off,
// and a note you throw away is crumpled up. Undo smooths it out again.
ShellRoot {
    id: root
    readonly property string helper: Kit.here + "notes/notes.py"
    property var notes: []              // { path, title, body, time, plain }, newest first; plain: the title is only the name of the file
    property int at: -1
    readonly property var note: notes[at] ?? null
    property bool loaded: false
    property bool filling: false
    readonly property var shown: { let q = find.text.trim().toLowerCase(); return notes.map((n, i) => i).filter(i => !q || (notes[i].title + " " + notes[i].body).toLowerCase().includes(q)); }

    Process { id: list; running: true; command: ["python3", root.helper, "list"]; stdout: StdioCollector { onStreamFinished: { try { root.notes = JSON.parse(text); } catch (e) { } root.loaded = true; if (root.fresh || !root.notes.length) root.add(); else root.open(0); } } }
    property bool fresh: false
    function plain(t) { return t.replace(/^–··· /gm, "- [ ] ").replace(/^···– /gm, "- [x] "); }
    function pretty(t) { return t.replace(/^(?:[-*+] )?\[ \] /gm, "–··· ").replace(/^(?:[-*+] )?\[[xX]\] /gm, "···– "); }
    function open(i) {
        save(); at = i; filling = true;
        title.text = notes[i]?.title ?? ""; body.text = pretty(notes[i]?.body ?? ""); filling = false;
        page.contentY = 0; body.cursorPosition = body.length;
        if (!notes[i]?.title && !body.text) title.forceActiveFocus(); else body.forceActiveFocus();
        marks.look();
    }
    function add() { save(); if (note && !title.text && !body.text) return title.forceActiveFocus(); find.text = ""; notes = [{ path: "", title: "", body: "", time: Date.now() }].concat(notes); open(0); arrive.restart(); }
    // ---- Saving: by itself, a moment after the last letter ----
    property bool changed: false
    Timer { id: soon; interval: 700; onTriggered: root.save() }
    function edited() { if (filling || at < 0) return; changed = true; soon.restart(); }
    property var queue: []
    function save() {
        soon.stop();
        if (!changed || !note) return;
        changed = false;
        let n = Object.assign({}, note, { title: title.text, body: plain(body.text), time: Date.now(), key: note.key ?? Date.now() });
        let l = notes.slice(); l.splice(at, 1); l.unshift(n); notes = l; at = 0;
        queue = queue.filter(q => q !== n.key).concat([n.key]); next();
    }
    function next() {
        if (writer.running || !queue.length) return;
        let k = queue[0], n = notes.find(x => x.key === k); queue = queue.slice(1);
        if (!n || !n.path && !n.title && !n.body) return next();
        writer.key = k; writer.text = (n.title && !n.plain ? "# " + n.title + "\n\n" : "") + n.body;
        writer.command = ["python3", helper, "save", n.path].concat(n.plain && n.title ? [n.title] : []); writer.running = true;
    }
    Process {
        id: writer
        property var key; property string text
        stdinEnabled: true
        onStarted: { write(text); stdinEnabled = false; }
        stdout: StdioCollector { onStreamFinished: { let p = text.trim(), n = root.notes.find(x => x.key === writer.key); if (n && p) n.path = p; } }
        onExited: code => { stdinEnabled = true; if (code) Kit.say("Couldn't save this note"); root.next(); if (root.leaving && !running) root.leaving = false; }
    }
    property bool leaving: false

    // ---- Throwing away ----
    Timer { id: taken; interval: 70; property var then; onTriggered: then() }
    function crumple() {
        if (!note || paperBall.visible) return;
        save();
        let n = Object.assign({}, note), i = at;
        // First the picture of the sheet, then the sheet itself may go
        body.focus = false; title.focus = false;
        paperBall.fold = 0; paperBall.px = paperBall.py = paperBall.turn = 0; paperBall.visible = true; photo.scheduleUpdate();
        taken.then = () => { toss.start(); let l = notes.slice(); l.splice(i, 1); notes = l; at = -1; filling = true; title.text = ""; body.text = ""; filling = false; marks.look(); };
        taken.start();
        if (n.path) Kit.run(["python3", helper, "bin", n.path]);
        if (n.title || n.body) Kit.say("Thrown away", () => { if (taken.running) { taken.stop(); taken.then(); } toss.stop(); paperBall.visible = true; smooth.start(); root.notes = [Object.assign(n, { path: "", key: Date.now() })].concat(root.notes); root.at = 0; root.filling = true; title.text = n.title; body.text = pretty(n.body); body.cursorPosition = body.length; root.filling = false; root.changed = true; root.save(); marks.look(); });
    }

    Frame {
        id: win
        app: "notes"; name: "Notes"
        wide: 940; high: 640; least: Qt.size(620, 420)
        closing: () => root.save()
        head: [
            Pill { icon: 0xf03eb; text: "New"; hint: "Ctrl + N"; onClicked: root.add() },
            Pill { quiet: true; icon: 0xf01b4; hint: "Throw away, Ctrl + Delete"; enabled: root.note !== null; onClicked: root.crumple() }
        ]
        onCalled: what => { if (what === "new") { if (root.loaded) root.add(); else root.fresh = true; } }
        keys: [["Ctrl  N", "New note"], ["Ctrl  F", "Search"], ["- and a space", "A line to tick off"], ["Ctrl  Enter", "Tick it"], ["= at the end", "Works the line out"], ["Tab", "Writes the answer down"], ["Page Down", "Next note"], ["Ctrl  Delete", "Throw it away"]]
        onKey: event => root.keys(event)
    }
    function keys(event) {
        let ctrl = event.modifiers & Qt.ControlModifier;
        if (ctrl && event.key === Qt.Key_N) add();
        else if (ctrl && (event.key === Qt.Key_F || event.key === Qt.Key_K)) find.forceActiveFocus();
        else if (ctrl && event.key === Qt.Key_Delete || ctrl && event.key === Qt.Key_Backspace && event.modifiers & Qt.ShiftModifier) crumple();
        else if (event.key === Qt.Key_Escape) win.close();
        else if (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp) { let i = shown.indexOf(at) + (event.key === Qt.Key_PageDown ? 1 : -1); if (shown[i] !== undefined) open(shown[i]); }
        else return;
        event.accepted = true;
    }
    function when(ms) { let d = new Date(ms), t = new Date(), days = Math.round((new Date(t.getFullYear(), t.getMonth(), t.getDate()) - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 864e5); return days === 0 ? Qt.formatTime(d, "HH:mm") : days === 1 ? "Yesterday" : days < 7 ? Qt.locale("en").dayName(d.getDay()) : Qt.locale("en").toString(d, "d MMM"); }

    Item {
        parent: win.stage
        anchors { fill: parent; topMargin: 58 }
        // ---- All notes ----
        Item {
            id: side
            width: 236; height: parent.height
            Rectangle {
                id: finder
                x: 16; width: parent.width - 28; height: 34; radius: 17; color: Qt.alpha(Kit.ink, find.activeFocus ? 0.1 : 0.05); border { width: 1; color: find.activeFocus ? Qt.alpha(Kit.accent, 0.6) : "transparent" }
                Glyph { x: 12; code: 0xf0349; color: Kit.muted; font.pixelSize: 15; anchors.verticalCenter: parent.verticalCenter }
                TextInput {
                    id: find
                    anchors { fill: parent; leftMargin: 36; rightMargin: 12 } verticalAlignment: TextInput.AlignVCenter
                    color: Kit.ink; clip: true; selectByMouse: true; font { family: "Outfit"; pixelSize: 13 }
                    Label { visible: !find.text; anchors.verticalCenter: parent.verticalCenter; text: "Search"; color: Kit.muted }
                    Keys.onPressed: event => { if (event.key === Qt.Key_Escape) { if (text) text = ""; else body.forceActiveFocus(); } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Down) { if (root.shown.length) root.open(root.shown[0]); } else { root.keys(event); return; } event.accepted = true; }
                }
            }
            ListView {
                id: rows
                anchors { fill: parent; topMargin: 46; leftMargin: 10; rightMargin: 6; bottomMargin: 12 }
                clip: true; spacing: 2; boundsBehavior: Flickable.StopAtBounds
                model: root.shown
                delegate: Rectangle {
                    id: row
                    required property int modelData
                    readonly property var n: root.notes[modelData] ?? ({ title: "", body: "", time: 0 })
                    readonly property bool on: root.at === modelData
                    readonly property string head: (on ? title.text : n.title) || first(on ? body.text : n.body, 0) || "New note"
                    function first(t, k) { return (t.split("\n").filter(l => l.trim())[k] ?? "").replace(/^((?:[-*+] )?\[[ xX]\] |–··· |···– )/, ""); }
                    width: rows.width; height: 60; radius: 14; color: on ? Qt.alpha(Kit.accent, 0.16) : Qt.alpha(Kit.ink, tap.containsMouse ? 0.05 : 0)
                    Label { x: 14; y: 11; width: parent.width - 28; text: row.head; color: row.on ? Kit.strong : Kit.ink; font { pixelSize: 13; weight: Font.Medium } }
                    Label { x: 14; y: 32; width: parent.width - 28; color: Kit.muted; font.pixelSize: 12; text: root.when(row.n.time) + "   " + row.first(row.on ? body.text : row.n.body, (row.on ? title.text : row.n.title) ? 0 : 1) }
                    Tap { id: tap; onClicked: if (!row.on) root.open(row.modelData); else body.forceActiveFocus() }
                }
            }
            Label { visible: root.loaded && find.text !== "" && !root.shown.length; x: 24; y: 58; text: "Nothing found"; color: Kit.muted }
        }

        // ---- The sheet ----
        Item {
            id: desk
            anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom; leftMargin: 6; rightMargin: 18; bottomMargin: 18 }
            Column { visible: !root.note && root.loaded && !paperBall.visible; anchors.centerIn: parent; spacing: 14; Label { text: root.notes.length ? "Pick a note, or write a new one" : "Nothing here yet"; color: Kit.muted; font.pixelSize: 15 } Pill { anchors.horizontalCenter: parent.horizontalCenter; text: "New note"; strong: true; height: 38; onClicked: root.add() } }
            Rectangle {
                id: sheet
                anchors.fill: parent
                radius: 14
                visible: root.note !== null && !smooth.running || photo.wanted
                readonly property color paper: Qt.tint(Kit.bg, Qt.alpha(Kit.ink, 0.115))
                color: paper
                NumberAnimation { id: arrive; target: sheet; property: "scale"; from: 0.965; to: 1; duration: 320; easing { type: Easing.OutBack; overshoot: 1.4 } }
                TextInput {
                    id: title
                    x: 34; y: 26; width: parent.width - 68; height: 40
                    color: Kit.strong; clip: true; selectByMouse: true; selectionColor: Qt.alpha(Kit.accent, 0.35); selectedTextColor: Kit.strong
                    font { family: "Outfit"; pixelSize: 26; weight: Font.DemiBold }
                    onTextChanged: root.edited()
                    Label { visible: !title.text; text: "Title"; color: Kit.muted; opacity: 0.7; font: title.font }
                    Keys.onPressed: event => { if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Down].includes(event.key)) { body.forceActiveFocus(); if (event.key === Qt.Key_Down) body.cursorPosition = 0; event.accepted = true; } else if (event.text === " " && title.text === "-") {
                        // A list needs no title
                        title.text = ""; body.forceActiveFocus(); body.insert(0, body.open + (body.text ? "\n" : "")); body.cursorPosition = body.open.length; event.accepted = true;
                    } else if (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_Z && Kit.back) { Kit.undo(); event.accepted = true; } else root.keys(event); }
                }
                Flickable {
                    id: page
                    anchors { fill: parent; topMargin: 78; bottomMargin: 16 }
                    contentHeight: Math.max(height, body.height + 30); clip: true; boundsBehavior: Flickable.StopAtBounds
                    TextEdit {
                        id: body
                        x: 34; width: page.width - 68; height: Math.max(implicitHeight, page.height - 30)
                        color: Kit.ink; wrapMode: TextEdit.Wrap; selectByMouse: true; textFormat: TextEdit.PlainText; selectionColor: Qt.alpha(Kit.accent, 0.35); selectedTextColor: Kit.strong
                        font { family: "Outfit"; pixelSize: 18 }
                        cursorDelegate: Rectangle { width: 2; radius: 1; color: Kit.accent; visible: body.activeFocus; SequentialAnimation on opacity { running: body.activeFocus; loops: Animation.Infinite; PauseAnimation { duration: 500 } NumberAnimation { to: 0; duration: 120 } PauseAnimation { duration: 380 } NumberAnimation { to: 1; duration: 120 } } }
                        onTextChanged: {
                            if (/^(?:[-*+] )?\[[ xX]\] /m.test(text)) { let c = cursorPosition; text = root.pretty(text); cursorPosition = Math.min(length, c); return; }       // pasted from somewhere
                            root.edited(); marks.look();
                        }
                        onWidthChanged: marks.look()
                        onCursorRectangleChanged: { let r = cursorRectangle; if (r.y < page.contentY) page.contentY = r.y; else if (r.y + r.height + 24 > page.contentY + page.height) page.contentY = r.y + r.height + 24 - page.height; }
                        Label { visible: !body.text; width: body.width; wrapMode: Text.WordWrap; text: "Write something. 12 × 40 = works, and - makes a list"; color: Kit.muted; opacity: 0.8; font.pixelSize: 18 }
                        function line() { let s = text.lastIndexOf("\n", cursorPosition - 1) + 1, e = text.indexOf("\n", cursorPosition); return { s, e: e < 0 ? length : e, t: text.slice(s, e < 0 ? length : e) }; }
                        // While you write, a box is the same three signs in another order: both are equally wide, so nothing jumps.
                        // In the file it is - [ ] and - [x], as everywhere.
                        readonly property string open: "–··· "
                        readonly property string done: "···– "
                        readonly property var boxed: /^(–···|···–) /
                        function tick(s) { let was = text.slice(s, s + 4), c = cursorPosition; insert(s + 5, was === "···–" ? "–··· " : "···– "); remove(s, s + 5); cursorPosition = c; }
                        Keys.onPressed: event => {
                            let l = line(), ctrl = event.modifiers & Qt.ControlModifier;
                            // "- " becomes something you can tick off
                            if (event.text === " " && l.t === "-" && cursorPosition === l.e) { remove(l.s, l.e); insert(l.s, open); }
                            else if (event.text === " " && /^(–···|···–) \[[ xX]?\]$/.test(l.t) && cursorPosition === l.e) remove(l.s + 5, l.e);
                            else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && ctrl) { if (boxed.test(l.t)) tick(l.s); else insert(l.s, open); }
                            else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && boxed.test(l.t) && !selectedText && cursorPosition >= l.s + 5) { if (l.t.length === 5) remove(l.s, l.e); else insert(cursorPosition, "\n" + open); }
                            else if (event.key === Qt.Key_Backspace && !selectedText && boxed.test(l.t) && cursorPosition === l.s + 5) remove(l.s, l.s + 5);
                            // The cursor doesn't stop inside the box
                            else if (event.key === Qt.Key_Left && !event.modifiers && boxed.test(l.t) && cursorPosition === l.s + 5) cursorPosition = Math.max(0, l.s - 1);
                            else if (event.key === Qt.Key_Tab && marks.answerAt(l.s)) { let a = marks.answerAt(l.s); insert(l.e, " " + a); }
                            else if (ctrl && (event.key === Qt.Key_C || event.key === Qt.Key_X) && /(–···|···–) /.test(selectedText)) { Kit.copy(root.plain(selectedText.replace(/\u2029/g, "\n"))); if (event.key === Qt.Key_X) remove(selectionStart, selectionEnd); }
                            else if (event.key === Qt.Key_Up && l.s === 0 && cursorRectangle.y < 4) title.forceActiveFocus();
                            else if (ctrl && event.key === Qt.Key_Z && Kit.back) Kit.undo();
                            else { root.keys(event); return; }
                            event.accepted = true;
                        }
                        onCursorPositionChanged: if (!selectedText) { let l = line(); if (boxed.test(l.t) && cursorPosition < l.s + 5) cursorPosition = l.s + 5; }
                    }
                    // Boxes, lines through what is done, and answers, drawn over the plain text
                    Item {
                        id: marks
                        x: body.x; width: body.width; height: body.height
                        property var boxes: []
                        property var sums: []
                        function look() { Qt.callLater(now); }
                        function answerAt(s) { return sums.find(a => a.s === s)?.text ?? ""; }
                        function now() {
                            let b = [], a = [], at = 0, names = {};
                            for (let l of body.text.split("\n")) {
                                let m = l.match(/^(–···|···–) /);
                                if (m) b.push({ s: at, done: m[1] === "···–", r: body.positionToRectangle(at), from: body.positionToRectangle(at + 5), to: body.positionToRectangle(at + l.length), text: l.length > 5 });
                                let t = l.replace(/^(–···|···–) /, "");
                                if (/^\s*[a-zA-Z\u00c0-\uffff][\w\u00c0-\uffff]*\s*=\s*\S/.test(t)) { let r = Sums.work(t, { names }); if (r.v && r.name) names[r.name] = r.v; }
                                else if (/\S\s*=\s*$/.test(t)) {
                                    // Words before the sum are fine: "Dinner 84 / 3 ="
                                    let e = t.replace(/=\s*$/, ""), r = Sums.work(e, { names });
                                    if (!r.v) { let k = e.match(/[\d(#√].*$/); if (k) r = Sums.work(k[0], { names }); }
                                    if (r.v) a.push({ s: at, text: r.text, r: body.positionToRectangle(at + l.length) });
                                }
                                at += l.length + 1;
                            }
                            boxes = b; sums = a;
                        }
                        Repeater {
                            model: marks.boxes.length
                            Item {
                                id: box
                                required property int index
                                readonly property var m: marks.boxes[index] ?? null
                                visible: m !== null
                                Rectangle { x: (box.m?.r.x ?? 0) - 1; y: box.m?.r.y ?? 0; width: (box.m?.from.x ?? 0) - (box.m?.r.x ?? 0) + 1; height: box.m?.r.height ?? 0; color: sheet.paper }
                                Rectangle {
                                    x: box.m?.r.x ?? 0; y: (box.m?.r.y ?? 0) + ((box.m?.r.height ?? 0) - 16) / 2; width: 16; height: 16; radius: 8
                                    color: box.m?.done ? Kit.accent : "transparent"; border { width: 1.8; color: box.m?.done ? Kit.accent : Kit.muted }
                                    Behavior on color { ColorAnimation { duration: 140 } }
                                    Glyph { anchors.centerIn: parent; code: 0xf012c; color: sheet.paper; font.pixelSize: 12; scale: box.m?.done ? 1 : 0; Behavior on scale { NumberAnimation { duration: 220; easing { type: Easing.OutBack; overshoot: 2 } } } }
                                    Tap { anchors.margins: -5; onClicked: body.tick(box.m.s) }
                                }
                                // The line is drawn, like with a pen
                                Repeater {
                                    model: box.m?.text ? Math.min(12, Math.round((box.m.to.y - box.m.from.y) / box.m.r.height) + 1) : 0
                                    Rectangle {
                                        required property int index
                                        readonly property bool end: index === Math.round((box.m.to.y - box.m.from.y) / box.m.r.height)
                                        readonly property real full: (end ? box.m.to.x : body.width) - x
                                        x: index ? 0 : box.m.from.x; y: box.m.from.y + box.m.r.height * (index + 0.56); height: 1.8; radius: 1; color: Kit.muted
                                        width: box.m.done ? full : 0
                                        Behavior on width { enabled: !root.filling; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                                    }
                                }
                            }
                        }
                        Repeater { model: marks.sums; Label { required property var modelData; x: modelData.r.x + 7; y: modelData.r.y; text: modelData.text; color: Kit.accent; font { pixelSize: 18; weight: Font.DemiBold } Tap { onClicked: { Kit.copy(parent.modelData.text.replace(/,/g, "")); Kit.say(parent.modelData.text + " copied"); } } } }
                    }
                }
            }
            // The same sheet as a picture, to crumple
            ShaderEffectSource { id: photo; property bool wanted: false; sourceItem: sheet; live: false; visible: false; width: sheet.width; height: sheet.height }
            ShaderEffect {
                id: paperBall
                anchors.fill: sheet
                visible: false; z: 20
                mesh: GridMesh { resolution: Qt.size(90, 90) }
                property vector2d size: Qt.vector2d(width, height)
                property real fold: 0
                property real px: 0; property real py: 0
                property vector2d ball: Qt.vector2d(px, py)
                property real turn: 0
                property real radius: 58
                property var source: photo
                vertexShader: Qt.resolvedUrl("notes/paper.vert.qsb")
                fragmentShader: Qt.resolvedUrl("notes/paper.frag.qsb")
            }
            SequentialAnimation {
                id: toss
                PropertyAction { target: paperBall; properties: "px,py,turn"; value: 0 }
                PropertyAction { target: paperBall; property: "opacity"; value: 1 }
                NumberAnimation { target: paperBall; property: "fold"; from: 0; to: 1; duration: 620; easing.type: Easing.InOutQuad }
                PauseAnimation { duration: 90 }
                // Up first, then over the edge
                ParallelAnimation {
                    NumberAnimation { target: paperBall; property: "px"; to: desk.width * 0.62; duration: 640 }
                    SequentialAnimation { NumberAnimation { target: paperBall; property: "py"; to: -150; duration: 260; easing.type: Easing.OutQuad } NumberAnimation { target: paperBall; property: "py"; to: desk.height * 0.8; duration: 380; easing.type: Easing.InQuad } }
                    NumberAnimation { target: paperBall; property: "turn"; to: 7; duration: 640 }
                }
                PropertyAction { target: paperBall; property: "visible"; value: false }
                ScriptAction { script: if (root.at < 0 && root.notes.length) root.open(0) }
            }
            SequentialAnimation {
                id: smooth
                PropertyAction { target: paperBall; properties: "px"; value: 0 }
                PropertyAction { target: paperBall; properties: "py"; value: 0 }
                PropertyAction { target: paperBall; property: "turn"; value: 0 }
                PropertyAction { target: paperBall; property: "fold"; value: 1 }
                NumberAnimation { target: paperBall; property: "fold"; to: 0; duration: 560; easing.type: Easing.OutCubic }
                PropertyAction { target: paperBall; property: "visible"; value: false }
                ScriptAction { script: body.forceActiveFocus() }
            }
        }
    }
}
