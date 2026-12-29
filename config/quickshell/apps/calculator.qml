//@ pragma AppId desktop-calculator
import Quickshell
import QtQuick
import QtQuick.Shapes
import qs.kit
import "kit/sums.js" as Sums

// Calculator: a sheet of lines. Grab any number and pull it sideways, and every answer follows.
ShellRoot {
    id: root
    property var answers: []            // one for each line: { v, text, name, why }
    property var names: ({})
    property int here: 0                // the line you are on
    property bool pulling: false
    readonly property var line: sheet.itemAt(here)
    readonly property string now: line?.words ?? ""
    readonly property var curve: Sums.hasX(now) ? Sums.curve(now, { names, lines: answers.slice(0, here).map(a => a.v), today: new Date() }) : null

    // Something to play with the first time. Your first own sum takes its place, unless you use its numbers
    readonly property var sample: ["coffee = 3.50", "coffee × 22", "#2 × 12"]
    function tidy() {
        if (!kept.value?.example) return false;
        let own = lines.count === 4 ? lines.get(3).words.trim() : "", same = lines.count >= 3 && sample.every((s, i) => lines.get(i).words === s);
        if (same && !own && lines.count === 4) return false;
        let go = same && lines.count === 4 && !/coffee|#\s*\d/i.test(own);
        if (go) { lines.remove(0, 3); count(); }
        kept.put(Object.assign({}, kept.value, { example: false }));
        return go;
    }
    Store {
        id: kept
        name: "calculator"
        first: ({ lines: root.sample.concat([""]), pulled: false, example: true })
        onArrived: if (!lines.count) { for (let t of value.lines ?? []) lines.append({ words: t, chance: Math.random() }); if (!lines.count) lines.append({ words: "", chance: 0.5 }); root.count(); Qt.callLater(() => root.go(lines.count - 1)); }
    }
    ListModel { id: lines }
    Timer { id: saving; interval: 400; onTriggered: root.save() }
    function save() { let l = []; for (let i = 0; i < lines.count; i++) l.push(lines.get(i).words); kept.put({ lines: l, pulled: kept.value?.pulled ?? false, example: kept.value?.example ?? false }); }

    function count() {
        let all = [], n = {}, today = new Date();
        for (let i = 0; i < lines.count; i++) {
            let l = lines.get(i), a = Sums.work(l.words, { names: n, lines: all.map(x => x.v), today, chance: l.chance });
            if (a.name && a.v) n[a.name] = a.v;
            all.push(a);
        }
        names = n; answers = all;
        saving.restart();
    }
    function write(i, text) { if (lines.get(i).words === text) return; lines.setProperty(i, "words", text); lines.setProperty(i, "chance", Math.random()); count(); }
    function go(i) { i = Math.max(0, Math.min(lines.count - 1, i)); here = i; let it = sheet.itemAt(i); if (it) { it.take(); Qt.callLater(show); } }
    function show() { let it = sheet.itemAt(here); if (!it) return; let top = it.y, end = it.y + it.height; if (end > view.contentY + view.height) view.contentY = end - view.height; else if (top < view.contentY) view.contentY = top; }
    function enter() {
        if (lines.get(here).words.trim() && tidy()) here = 0;
        if (here === lines.count - 1) { if (!lines.get(here).words.trim()) return; lines.append({ words: "", chance: Math.random() }); count(); }
        let to = here + 1;
        Qt.callLater(() => go(to));
    }
    function remove(i) { if (lines.count === 1) return write(0, ""); lines.remove(i); count(); Qt.callLater(() => go(Math.max(0, i - 1))); }
    function clear() {
        let old = []; for (let i = 0; i < lines.count; i++) old.push(lines.get(i).words);
        if (old.length === 1 && !old[0]) return;
        lines.clear(); lines.append({ words: "", chance: 0.5 }); count(); Qt.callLater(() => go(0));
        Kit.say("A clean sheet", () => { lines.clear(); for (let t of old) lines.append({ words: t, chance: 0.5 }); count(); Qt.callLater(() => go(lines.count - 1)); });
    }
    // An answer you click goes into the last line, by its name or its number
    function use(i) {
        let a = answers[i]; if (!a?.v) return;
        if (here <= i) { if (lines.get(lines.count - 1).words.trim()) { here = lines.count - 1; if (here <= i || lines.get(here).words) { lines.append({ words: "", chance: 0.5 }); count(); } } here = lines.count - 1; }
        Qt.callLater(() => { go(here); type(a.name ?? "#" + (i + 1)); });
    }
    function type(c) { if (!line) return; line.insert(c); }
    function pressed(c) { let k = keys.model.findIndex(m => m[0] === c || m[1] === c); if (k >= 0) keys.itemAt(k)?.sink(); }

    Frame {
        id: win
        app: "calculator"; name: "Calculator"
        wide: 440; high: 690; least: Qt.size(340, 480)
        closing: () => { root.tidy(); root.save(); }
        keys: [["Enter", "Next line"], ["Up  Down", "Another line"], ["#2", "The answer of line 2"], ["tax = 15", "A name for a number"], ["x", "Draws a curve"], ["Ctrl  C", "Copy the answer"], ["Ctrl  L", "Clean sheet"]]
        onKey: event => { if (event.text && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier)) && event.text >= " ") { root.go(root.here); root.type(event.text); event.accepted = true; } }
        head: Pill { quiet: true; icon: 0xf01b4; hint: "Clean sheet, Ctrl + L"; onClicked: root.clear() }

        Flickable {
            id: view
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: low.top; bottomMargin: 10 }
            contentHeight: Math.max(height, column.height)
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height && !root.pulling
            Behavior on contentY { enabled: !view.moving; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            onHeightChanged: Qt.callLater(root.show)
            Column {
                id: column
                width: parent.width
                anchors.bottom: parent.bottom          // like paper coming out of a till: the newest line is at the bottom
                Repeater {
                    id: sheet
                    model: lines
                    Item {
                        id: row
                        required property string words
                        required property int index
                        readonly property bool now: root.here === index
                        readonly property var answer: root.answers[index]
                        readonly property bool graph: now && root.curve !== null
                        readonly property var bits: Sums.read(words)
                        width: column.width; height: now ? (graph ? 58 : 108) : 40
                        Behavior on height { enabled: Kit.settled; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                        onHeightChanged: if (now) root.show()
                        function take() { input.forceActiveFocus(); }
                        function insert(c) {
                            if (c === "back") { if (input.selectedText) input.remove(input.selectionStart, input.selectionEnd); else if (input.cursorPosition) input.remove(input.cursorPosition - 1, input.cursorPosition); return; }
                            if (input.selectedText) input.remove(input.selectionStart, input.selectionEnd);
                            let before = input.text.slice(0, input.cursorPosition);
                            // Starting with + goes on from the last answer
                            if (!before.trim() && "+-*/×÷−%^".includes(c) && c !== "-" && c !== "−" && row.index > 0) c = "#" + row.index + " " + c + " ";
                            else if ("+*/×÷−".includes(c)) c = (before.endsWith(" ") || !before ? "" : " ") + c + " ";
                            else if (/^#|^\w{2}/.test(c) && /[\w.)]$/.test(before)) c = " " + c;
                            input.insert(input.cursorPosition, c);
                        }
                        Rectangle { anchors { fill: parent; leftMargin: 12; rightMargin: 12 } radius: 14; color: Kit.surface; opacity: row.now ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 180 } } }
                        Label { x: 22; width: 16; y: input.y + (input.height - height) / 2; text: row.index + 1; color: Kit.muted; opacity: row.now ? 0.9 : 0.6; font.pixelSize: 12 }

                        TextInput {
                            id: input
                            x: 44; y: row.now ? 13 : 9
                            width: row.now ? row.width - 70 : row.width - 76 - result.width; height: 28
                            verticalAlignment: TextInput.AlignVCenter
                            color: "transparent"
                            clip: true
                            selectionColor: Qt.alpha(Kit.accent, 0.35); selectedTextColor: "transparent"
                            font { family: "Outfit"; pixelSize: row.now ? 21 : 17; kerning: false }
                            cursorDelegate: Rectangle { width: 2; radius: 1; color: Kit.accent; visible: input.activeFocus; SequentialAnimation on opacity { running: input.activeFocus; loops: Animation.Infinite; PauseAnimation { duration: 500 } NumberAnimation { to: 0; duration: 120 } PauseAnimation { duration: 380 } NumberAnimation { to: 1; duration: 120 } } }
                            Component.onCompleted: text = row.words
                            onTextChanged: {
                                // The signs you know from school
                                let nice = text.replace(/\*/g, "×").replace(/([\d)\s%])\/(?=[\d(\s]|$)/g, "$1÷");
                                if (nice !== text) { let at = cursorPosition; text = nice; cursorPosition = at; }
                                else if (text !== row.words) root.write(row.index, text);
                            }
                            onActiveFocusChanged: if (activeFocus) root.here = row.index
                            Connections { target: row; function onWordsChanged() { if (input.text !== row.words) input.text = row.words; } }
                            Keys.onPressed: event => {
                                let ctrl = event.modifiers & Qt.ControlModifier;
                                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { root.pressed("="); root.enter(); }
                                else if (event.key === Qt.Key_Up) root.go(row.index - 1);
                                else if (event.key === Qt.Key_Down) root.go(row.index + 1);
                                else if (event.key === Qt.Key_Backspace && !text && lines.count > 1) root.remove(row.index);
                                else if (ctrl && event.key === Qt.Key_L) root.clear();
                                else if (ctrl && event.key === Qt.Key_C && !selectedText && row.answer?.text) { Kit.copy(row.answer.text.replace(/,/g, "").replace("−", "-")); Kit.say(row.answer.text + " copied"); }
                                else if (ctrl && event.key === Qt.Key_Z && Kit.back) Kit.undo();
                                else if (!ctrl && event.text && "+*/^%".includes(event.text) && !text.trim() && row.index > 0) { root.pressed(event.text); row.insert(event.text); }
                                else { if (event.key === Qt.Key_Backspace) root.pressed("back"); else if (event.text && !ctrl) root.pressed(event.text); return; }
                                event.accepted = true;
                            }
                            // What you see: the same words in colours
                            Text {
                                x: { input.text; input.cursorPosition; input.width; return input.positionToRectangle(0).x; }
                                height: parent.height; verticalAlignment: Text.AlignVCenter
                                textFormat: Text.RichText
                                font: input.font
                                color: Kit.muted
                                text: {
                                    let s = "", at = 0, w = row.words, safe = t => t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/ /g, "&nbsp;");
                                    for (let b of row.bits) {
                                        s += safe(w.slice(at, b.s)); at = b.e;
                                        let known = b.t === "ref" || b.t === "word" && Object.keys(root.names).includes(b.text);
                                        let c = b.t === "num" ? Kit.strong : b.t === "op" ? Kit.accent : b.t === "x" ? Kit.accent : known ? Kit.accent2 : Kit.ink;
                                        s += '<span style="color:' + c + '">' + safe(w.slice(b.s, b.e)) + "</span>";
                                    }
                                    return s + safe(w.slice(at));
                                }
                            }
                            Label { visible: !input.text && row.now; anchors.verticalCenter: parent.verticalCenter; text: lines.count > 1 ? "" : "Try 15% off 80, or 5 km in miles"; color: Kit.muted; opacity: 0.8; font.pixelSize: 15 }

                            // Pulling a number
                            MouseArea {
                                id: grip
                                anchors.fill: parent
                                hoverEnabled: true
                                preventStealing: true
                                property var over: null
                                property var held: null
                                property real from
                                property bool moved
                                cursorShape: over || held ? Qt.SizeHorCursor : Qt.IBeamCursor
                                function find(x) { for (let b of row.bits) if (b.t === "num") { let a = input.positionToRectangle(b.s).x, e = input.positionToRectangle(b.e).x; if (x >= a - 2 && x <= e + 2) return { s: b.s, text: input.text.slice(b.s, b.e), x: a, w: e - a }; } return null; }
                                onPositionChanged: mouse => {
                                    if (!held) { over = find(mouse.x); return; }
                                    if (!moved && Math.abs(mouse.x - from) < 5) return;
                                    if (!moved) { moved = true; from += mouse.x > from ? 5 : -5; root.pulling = true; }
                                    let next = Sums.pull(held.text, Math.round((mouse.x - from) / 6), mouse.modifiers & Qt.ShiftModifier);
                                    let was = held.now ?? held.text;
                                    if (next === was) return;
                                    held.now = next;
                                    input.text = input.text.slice(0, held.s) + next + input.text.slice(held.s + was.length);
                                    over = { s: held.s, x: input.positionToRectangle(held.s).x, w: input.positionToRectangle(held.s + next.length).x - input.positionToRectangle(held.s).x };
                                }
                                onExited: over = null
                                onPressed: mouse => { root.here = row.index; input.forceActiveFocus(); held = find(mouse.x); from = mouse.x; moved = false; if (!held) input.cursorPosition = input.positionAt(mouse.x); }
                                onReleased: mouse => { if (!moved) input.cursorPosition = input.positionAt(mouse.x); else { input.cursorPosition = held.s + (held.now ?? held.text).length; if (!kept.value.pulled) kept.put({ lines: kept.value.lines, pulled: true }); saving.restart(); } held = null; root.pulling = false; }
                                onDoubleClicked: input.selectAll()
                                onWheel: wheel => { let b = find(wheel.x); if (!b) { wheel.accepted = false; return; } let n = Sums.pull(b.text, wheel.angleDelta.y > 0 ? 1 : -1, wheel.modifiers & Qt.ShiftModifier); input.text = input.text.slice(0, b.s) + n + input.text.slice(b.s + b.text.length); }
                                Rectangle { visible: grip.over !== null; x: grip.over?.x ?? 0; width: grip.over?.w ?? 0; y: parent.height - 2; height: 2; radius: 1; color: Kit.accent }
                            }
                        }

                        // The answer
                        Rolling {
                            id: result
                            readonly property real room: row.now ? row.width - 70 : row.width * 0.5
                            text: row.graph ? "" : row.answer?.text ?? ""
                            size: row.now ? 40 : 17
                            still: root.pulling || !row.now
                            color: row.now ? Kit.strong : Kit.accent
                            transformOrigin: Item.Right
                            scale: Math.min(1, room / Math.max(1, width))
                            anchors { right: parent.right; rightMargin: 26 }
                            y: row.now ? 46 : 9 + (28 - height) / 2
                            opacity: row.answer?.v ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 140 } }
                            Tap { onClicked: root.use(row.index) }
                        }
                        Label {      // why there is no answer, once you have written something whole
                            visible: row.now && !row.graph && (row.answer?.why ?? "").length > 2 && row.answer.why !== "x"
                            anchors { right: parent.right; rightMargin: 26 } y: 66
                            text: row.answer?.why ?? ""; color: Kit.muted
                        }
                    }
                }
            }
        }

        // ---------------- Keys, or the curve of a line with an x ----------------
        Item {
            id: low
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 16 }
            height: Math.min(330, win.window.height * 0.5)

            Label {
                id: hint
                width: parent.width; height: 24; horizontalAlignment: Text.AlignHCenter
                text: root.curve ? "Pull a number and the curve bends" : kept.value?.pulled ? "" : "Pull any number sideways, everything follows"
                color: Kit.muted; font.pixelSize: 13
            }
            Item {
                id: pad
                anchors { fill: parent; topMargin: hint.text ? 28 : 4 }
                opacity: root.curve ? 0 : 1; visible: opacity > 0
                scale: root.curve ? 0.94 : 1
                Behavior on opacity { NumberAnimation { duration: 200 } }
                Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                Repeater {
                    id: keys
                    model: [["7"], ["8"], ["9"], ["÷", "/"], ["back"], ["4"], ["5"], ["6"], ["×", "*"], ["("], ["1"], ["2"], ["3"], ["−", "-"], [")"], ["0"], ["."], ["%"], ["+"], ["="]]
                    Item {
                        id: key
                        required property var modelData
                        required property int index
                        readonly property string c: modelData[0]
                        readonly property bool sign: "÷×−+".includes(c)
                        width: (pad.width + 8) / 5; height: (pad.height + 8) / 4
                        x: index % 5 * width; y: Math.floor(index / 5) * height
                        function sink() { dip.restart(); }
                        SequentialAnimation { id: dip; NumberAnimation { target: cap; property: "down"; to: 1; duration: 50 } NumberAnimation { target: cap; property: "down"; to: 0; duration: 260; easing { type: Easing.OutBack; overshoot: 2 } } }
                        Rectangle {
                            id: cap
                            property real down: 0
                            width: parent.width - 8; height: parent.height - 8; radius: 15
                            color: key.c === "=" ? Kit.accent : Qt.alpha(Kit.ink, (key.sign ? 0.1 : key.index % 5 === 4 ? 0.03 : 0.055) + (tap.containsMouse ? 0.05 : 0) + down * 0.08)
                            scale: 1 - down * 0.07
                            Label { visible: key.c !== "back"; anchors.centerIn: parent; text: key.c; color: key.c === "=" ? Kit.bg : key.sign ? Kit.accent : Kit.strong; font { pixelSize: 26; weight: Font.Medium } }
                            Glyph { visible: key.c === "back"; anchors.centerIn: parent; code: 0xf0b5c; color: Kit.ink; font.pixelSize: 20 }
                        }
                        Tap {
                            id: tap
                            onPressed: cap.down = 1
                            onReleased: key.sink()
                            onClicked: { root.line?.take(); if (key.c === "=") root.enter(); else root.type(key.c); }
                            onPressAndHold: if (key.c === "back") root.clear()
                        }
                    }
                }
            }

            Rectangle {
                id: graph
                anchors { fill: parent; topMargin: 28 }
                radius: 16
                color: Kit.surface
                opacity: root.curve ? 1 : 0; visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 240 } }
                clip: true
                property real cx: 0
                property real cy: 0
                property real unit: 28          // pixels for 1
                property real look: -1          // where the pointer is
                onVisibleChanged: if (visible) { cx = cy = 0; unit = 28; }
                function every() { let s = 60 / unit, p = Math.pow(10, Math.floor(Math.log10(s))); return p * (s / p > 5 ? 10 : s / p > 2 ? 5 : s / p > 1 ? 2 : 1); }
                Canvas {
                    id: ink
                    anchors.fill: parent
                    property var f: root.curve
                    property var keep: null
                    readonly property var again: [graph.cx, graph.cy, graph.unit, graph.look, Kit.accent, Kit.ink, width, height]
                    onFChanged: { if (f) keep = f; requestPaint(); }
                    onAgainChanged: requestPaint()
                    onPaint: {
                        let c = getContext("2d"), w = width, h = height, g = graph, f = keep;
                        c.reset(); if (!f) return;
                        let X = x => w / 2 + (x - g.cx) * g.unit, Y = y => h / 2 - (y - g.cy) * g.unit, back = p => (p - w / 2) / g.unit + g.cx;
                        let e = g.every(), dim = Qt.alpha(Kit.ink, 0.07), text = Kit.muted;
                        c.font = '12px Outfit'; c.lineWidth = 1;
                        for (let x = Math.ceil(back(0) / e) * e; X(x) < w; x += e) { c.strokeStyle = Math.abs(x) < e / 2 ? Qt.alpha(Kit.ink, 0.3) : dim; c.beginPath(); c.moveTo(X(x), 0); c.lineTo(X(x), h); c.stroke(); if (Math.abs(x) > e / 2) { c.fillStyle = text; c.fillText(Sums.neat(x), X(x) + 4, Math.max(14, Math.min(h - 6, Y(0) + 14))); } }
                        for (let y = Math.ceil((g.cy - h / 2 / g.unit) / e) * e; Y(y) > 0; y += e) { c.strokeStyle = Math.abs(y) < e / 2 ? Qt.alpha(Kit.ink, 0.3) : dim; c.beginPath(); c.moveTo(0, Y(y)); c.lineTo(w, Y(y)); c.stroke(); if (Math.abs(y) > e / 2) { c.fillStyle = text; c.fillText(Sums.neat(y), Math.max(4, Math.min(w - 34, X(0) + 5)), Y(y) - 4); } }
                        c.strokeStyle = Kit.accent; c.lineWidth = 2.5; c.lineJoin = "round"; c.beginPath();
                        let up = false, last = 0;
                        for (let p = 0; p <= w; p += 1.5) {
                            let y = Y(f(back(p)));
                            if (!isFinite(y) || up && Math.abs(y - last) > h * 3) { up = false; continue; }
                            y = Math.max(-h * 4, Math.min(h * 5, y));
                            if (up) c.lineTo(p, y); else c.moveTo(p, y);
                            up = true; last = y;
                        }
                        c.stroke();
                        if (g.look >= 0) { let x = back(g.look), y = f(x); if (isFinite(y)) { c.fillStyle = Kit.strong; c.beginPath(); c.arc(g.look, Y(y), 5, 0, 7); c.fill(); } }
                    }
                }
                Rectangle {
                    readonly property real x0: (graph.look - graph.width / 2) / graph.unit + graph.cx
                    visible: graph.look >= 0 && root.curve !== null
                    anchors { top: parent.top; right: parent.right; margins: 10 }
                    width: at.implicitWidth + 22; height: 28; radius: 14; color: Qt.tint(Kit.bg, Qt.alpha(Kit.ink, 0.12))
                    Label { id: at; anchors.centerIn: parent; text: parent.visible ? "x " + Sums.neat(parent.x0, 2) + "    y " + (isFinite(root.curve(parent.x0)) ? Sums.neat(root.curve(parent.x0), 3) : "none") : "" }
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    property real px; property real py
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.CrossCursor
                    onPressed: mouse => { px = mouse.x; py = mouse.y; }
                    onPositionChanged: mouse => { graph.look = mouse.x; if (pressed) { graph.cx -= (mouse.x - px) / graph.unit; graph.cy += (mouse.y - py) / graph.unit; px = mouse.x; py = mouse.y; } }
                    onExited: graph.look = -1
                    onDoubleClicked: { graph.cx = graph.cy = 0; graph.unit = 28; }
                    onWheel: wheel => {
                        let z = Math.max(0.02, Math.min(4000, graph.unit * Math.pow(1.0016, wheel.angleDelta.y))), dx = (wheel.x - width / 2), dy = (height / 2 - wheel.y);
                        graph.cx += dx / graph.unit - dx / z; graph.cy += dy / graph.unit - dy / z; graph.unit = z;
                    }
                }
            }
        }
    }
}
