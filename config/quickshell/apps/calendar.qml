//@ pragma AppId desktop-calendar
import Quickshell
import QtQuick
import qs.kit
import "calendar/dates.js" as D
import "calendar/when.js" as When
import "weather/sky.js" as W

// Calendar: one calendar you can zoom, from the year to the week. Type a plan the way you would say it.
ShellRoot {
    id: root
    property date today: D.day(new Date().getFullYear(), new Date().getMonth(), new Date().getDate())
    property date day: today                    // the day you are at
    property int level: 1                       // 0 year, 1 month, 2 week
    readonly property var events: kept.value?.events ?? []
    // A new plan lies on its day from the first letter on, typed below or filled in at the side
    property var fresh: null
    readonly property var draft: { if (fresh) return fresh; if (!words.text.trim()) return null; let r = When.read(words.text, today, D.same(day, today) && level !== 2 ? null : day); return Object.assign(r, { id: "draft", not: [], tint: 0, note: "" }); }
    property var open: null                     // { id, day } the plan at the side; the id of a new one is "draft"
    readonly property var shown: open ? open.id === "draft" ? fresh : events.find(x => x.id === open.id) ?? null : null
    onOpenChanged: if (open?.id !== "draft") fresh = null
    readonly property bool roomy: win.window.width >= 980
    // Colours for plans, as bright as the colour of the theme
    readonly property var tones: { let a = Kit.accent, s = Math.max(0.42, Math.min(0.8, a.hslSaturation + 0.1)), l = a.hslLightness; return [a].concat([0.02, 0.115, 0.46, 0.585, 0.78].map(h => Qt.hsla(h, s, l, 1))); }
    function tone(e) { return tones[e?.tint ?? 0] ?? Kit.accent; }
    function begin(d, start, end) {             // a new plan at the side
        if (start === undefined) { let n = new Date(), h = D.same(d, today) ? Math.min(22, n.getHours() + 1) : 9; start = h * 60; end = start + 60; }
        words.text = ""; day = d; open = { id: "draft", day: When.iso(d) }; fresh = { id: "draft", name: "", day: When.iso(d), start: start, end: end, again: "", early: 10, tint: 0, note: "", not: [] }; side.fill(true);
    }
    function look(e, d) { day = d; open = { id: e.id, day: When.iso(d) }; side.fill(false); }
    function edit(what) { if (open?.id === "draft") { fresh = Object.assign({}, fresh, what); if (what.day) day = When.day(what.day); } else if (open) { change(open.id, what); if (what.day) { day = When.day(what.day); open = { id: open.id, day: what.day }; } } }
    function finish() { if (fresh) { let e = Object.assign({}, fresh, { id: "e" + Date.now(), name: fresh.name.trim() || "Plan" }); open = null; save(events.concat([e]), e.name + ", " + say(e)); } else { if (shown && !shown.name.trim()) change(shown.id, { name: "Plan" }); open = null; } win.focus(); }
    // The next times something happens
    function coming(max) { let out = []; for (let k = 0; k < 90 && out.length < max; k++) { let d = D.day(today.getFullYear(), today.getMonth(), today.getDate() + k); for (let e of events.filter(e => When.on(e, d)).sort((a, b) => (a.start ?? -1) - (b.start ?? -1))) if (out.length < max && (k > 0 || e.start !== null && e.start > clock.getHours() * 60 + clock.getMinutes()) && !out.some(o => o.e.id === e.id)) out.push({ e: e, d: d }); } return out; }
    function soonIs(d, e) { let n = D.number(d) - D.number(today); if (n === 0 && e.start !== null) { let m = e.start - clock.getHours() * 60 - clock.getMinutes(); return m < 60 ? "in " + m + " min" : "in " + Math.round(m / 60) + " h"; } return n === 0 ? "today" : n === 1 ? "tomorrow" : "in " + n + " days"; }
    function hunt(q) { q = q.trim().toLowerCase(); if (!q) return []; let out = []; for (let e of events) { if (!((e.name + " " + (e.note ?? "")).toLowerCase().includes(q))) continue; let d = When.day(e.day); if (e.again && D.number(d) < D.number(today)) for (let k = 0; k < 370; k++) { let x = D.day(today.getFullYear(), today.getMonth(), today.getDate() + k); if (When.on(e, x)) { d = x; break; } } out.push({ e: e, d: d }); } return out.sort((a, b) => Math.abs(D.number(a.d) - D.number(today)) - Math.abs(D.number(b.d) - D.number(today))).slice(0, 40); }
    // The forecast the Weather app already has: which day, how warm, what kind
    Store { id: sky; name: "weather" }
    readonly property var weather: { let out = {}, l = sky.value?.last; if (!l?.h || Date.now() - (sky.value.got ?? 0) > 3 * 864e5) return out; let warm = sky.value.unit ? sky.value.unit === "f" : Qt.locale().measurementSystem === Locale.ImperialUSSystem; for (let i = 0; i < l.h.time.length; i++) { let t = l.h.temperature_2m[i]; if (t === null) continue; let d = new Date((l.h.time[i] + l.offset) * 1000), k = d.toISOString().slice(0, 10), o = out[k] ?? (out[k] = { high: -99, low: 99, codes: [] }); if (warm) t = t * 1.8 + 32; o.high = Math.max(o.high, t); o.low = Math.min(o.low, t); let h = d.getUTCHours(); if (h >= 9 && h <= 18) o.codes.push(W.kind(l.h.weather_code[i] ?? 0)); } for (let k in out) { let c = out[k].codes; out[k].kind = ["storm", "snow", "rain"].find(x => c.filter(y => y === x).length >= 2) ?? c.sort((a, b) => c.filter(y => y === b).length - c.filter(y => y === a).length)[0] ?? "cloud"; } return out; }
    function weatherGlyph(kind) { return ({ storm: 0xf0593, snow: 0xf0598, rain: 0xf0597, fog: 0xf0591, clear: 0xf0599, sun: 0xf0599, sunny: 0xf0599, part: 0xf0595, partly: 0xf0595 })[kind] ?? 0xf0590; }
    readonly property var dayNames: "Sunday Monday Tuesday Wednesday Thursday Friday Saturday".split(" ")
    readonly property var monthNames: "January February March April May June July August September October November December".split(" ")
    Store { id: kept; name: "calendar" }
    Timer { interval: 20000; running: true; repeat: true; onTriggered: { root.clock = new Date(); let t = D.day(root.clock.getFullYear(), root.clock.getMonth(), root.clock.getDate()); if (!D.same(t, root.today)) root.today = t; } }
    property date clock: new Date()
    Timer { id: soon; interval: 300; onTriggered: root.plan() }
    function plan() { soon.stop(); Kit.run(["python3", Kit.here + "clock/bell.py", "plan"]); }
    function save(l, text) { let was = events; kept.put({ events: l }); soon.restart(); if (text) Kit.say(text, () => { kept.put({ events: was }); soon.restart(); }); }
    function on(d) { let l = events.filter(e => When.on(e, d)); if (draft && When.on(draft, d)) l = l.concat([draft]); return l.sort((a, b) => (a.start ?? -1) - (b.start ?? -1)); }
    function add() {
        if (!draft) return;
        let e = Object.assign({}, draft, { id: "e" + Date.now(), name: draft.name || "Plan" }); delete e.found;
        words.text = ""; day = When.day(e.day); save(events.concat([e]), e.name + ", " + say(e));
    }
    function say(e) { let d = When.day(e.day), n = D.number(d) - D.number(today); return (e.again ? "every " + ({ day: "day", week: dayNames[d.getDay()], month: "month on the " + d.getDate() + (["st", "nd", "rd"][d.getDate() % 10 - 1] && Math.floor(d.getDate() / 10) !== 1 ? ["st", "nd", "rd"][d.getDate() % 10 - 1] : "th"), year: d.getDate() + " " + monthNames[d.getMonth()] })[e.again] : n === 0 ? "today" : n === 1 ? "tomorrow" : dayNames[d.getDay()] + " " + d.getDate() + " " + monthNames[d.getMonth()] + (d.getFullYear() !== today.getFullYear() && n > 300 ? " " + d.getFullYear() : "")) + (e.start !== null ? ", " + When.clock(e.start) + " to " + When.clock(e.end) : ""); }
    function change(id, what) { save(events.map(e => e.id === id ? Object.assign({}, e, what) : e)); }
    // Moving one day of a repeating plan moves all of them
    function move(e, by, start) { let d = When.day(e.day), n = { day: When.iso(D.day(d.getFullYear(), d.getMonth(), d.getDate() + by)) }; if (start !== undefined && e.start !== null) { n.start = start; n.end = start + e.end - e.start; } let was = events; kept.put({ events: events.map(x => x.id === e.id ? Object.assign({}, x, n) : x) }); soon.restart(); Kit.say(e.name + " is now " + say(Object.assign({}, e, n)), () => { kept.put({ events: was }); soon.restart(); }); }
    function remove(id, only) { let e = events.find(x => x.id === id); root.open = null; if (only && e.again) save(events.map(x => x.id === id ? Object.assign({}, x, { not: (x.not ?? []).concat([only]) }) : x), e.name + " skipped once"); else save(events.filter(x => x.id !== id), e.name + " removed"); }

    // ---- Moving in time, and zooming ----
    function monday(d) { return D.day(d.getFullYear(), d.getMonth(), d.getDate() - (d.getDay() - Kit.weekStart + 7) % 7); }
    function step(n) { root.open = null; day = level === 0 ? D.addMonths(day, 12 * n) : level === 1 ? D.addMonths(day, n) : D.day(day.getFullYear(), day.getMonth(), day.getDate() + 7 * n); slide.dir = n; slide.restart(); }
    function zoom(to) {
        if (to < 0 || to > 2 || to === level || travel.running) return;
        root.open = null;
        let inward = to > level, small = inward ? views[level].spot() : views[to].spot();
        ghost.level = level; level = to; ghost.inward = inward; ghost.small = small; travel.restart();
    }
    QtObject { id: ghost; property int level: -1; property bool inward; property rect small: Qt.rect(0, 0, 1, 1); property real t: 1 }
    NumberAnimation { id: travel; target: ghost; property: "t"; from: 0; to: 1; duration: 420; easing.type: Easing.InOutCubic; onFinished: ghost.level = -1 }
    NumberAnimation { id: slide; property real dir: 1; target: area; property: "slip"; from: 34 * dir; to: 0; duration: 260; easing.type: Easing.OutCubic }
    readonly property var views: [year, month, week]

    Frame {
        id: win
        app: "calendar"; name: ""
        wide: 1180; high: 680; least: Qt.size(720, 500)
        closing: () => { if (soon.running) root.plan(); }
        onCalled: what => { if (/^\d{4}-\d\d-\d\d$/.test(what)) { root.day = When.day(what); root.level = 2; } else words.text = what; }
        head: [
            Pill { strong: true; text: "New plan"; icon: 0xf0415; hint: "Ctrl + N"; activeFocusOnTab: false; onClicked: root.begin(root.day) },
            Pill { quiet: true; icon: 0xf0349; hint: "Find a plan, Ctrl + F"; activeFocusOnTab: false; onClicked: side.search() },
            Pill { visible: !D.same(root.day, root.today) || root.level === 0 && root.day.getFullYear() !== root.today.getFullYear(); text: "Today"; activeFocusOnTab: false; onClicked: { root.day = root.today; } },
            Pill { quiet: true; icon: 0xf0141; hint: "Earlier"; activeFocusOnTab: false; onClicked: root.step(-1) },
            Pill { quiet: true; icon: 0xf0142; hint: "Later"; activeFocusOnTab: false; onClicked: root.step(1) }
        ]
        onKey: event => {
            let c = event.modifiers & Qt.ControlModifier;
            if (event.key === Qt.Key_Escape && side.hunting) side.stop();
            else if (event.key === Qt.Key_Escape && root.open) root.open = null;
            else if (c && event.key === Qt.Key_N) root.begin(root.day);
            else if (c && event.key === Qt.Key_F) side.search();
            else if (event.key === Qt.Key_Delete && root.open && root.open.id !== "draft") root.remove(root.open.id);
            else if (event.key === Qt.Key_Escape && root.level !== 1 && !c) root.zoom(1);
            else if (event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown) root.step(event.key === Qt.Key_PageUp ? -1 : 1);
            else if (event.key === Qt.Key_Home) root.day = root.today;
            else if ([Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].includes(event.key) && !c) { let n = { [Qt.Key_Left]: -1, [Qt.Key_Right]: 1, [Qt.Key_Up]: -7, [Qt.Key_Down]: 7 }[event.key]; if (root.level === 0) root.day = D.addMonths(root.day, n === 7 ? 4 : n === -7 ? -4 : n); else root.day = D.day(root.day.getFullYear(), root.day.getMonth(), root.day.getDate() + n); }
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || c && (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal)) root.zoom(root.level + 1);
            else if (event.key === Qt.Key_Backspace || c && event.key === Qt.Key_Minus) root.zoom(root.level - 1);
            else if (event.text && !c && event.text > " ") { words.forceActiveFocus(); words.insert(words.length, event.text); }
            else return;
            event.accepted = true;
        }
    }
    Item {
        parent: win.stage
        anchors.fill: parent
        // ---- Where you are ----
        Row {
            x: 24; y: 14; spacing: 12; height: 32
            Label { anchors.verticalCenter: parent.verticalCenter; color: Kit.strong; font { pixelSize: 21; weight: Font.DemiBold } text: root.level === 0 ? root.day.getFullYear() : root.monthNames[root.day.getMonth()] + " " + root.day.getFullYear() }
            Label { anchors { verticalCenter: parent.verticalCenter; verticalCenterOffset: 2 } visible: Kit.ethiopian && win.window.width > 1100; color: Kit.muted; font.pixelSize: 14; text: { let a = D.ethiopian(root.level === 2 ? root.monday(root.day) : D.day(root.day.getFullYear(), root.level === 0 ? 0 : root.day.getMonth(), 1)).split(" "), z = D.ethiopian(root.level === 0 ? D.day(root.day.getFullYear(), 11, 31) : root.level === 1 ? D.day(root.day.getFullYear(), root.day.getMonth() + 1, 0) : D.day(root.day.getFullYear(), root.day.getMonth(), root.monday(root.day).getDate() + 6)).split(" "); return root.level === 0 ? a[2] + " and " + z[2] : a[1] === z[1] ? a[1] + " " + a[2] : a[1] + " and " + z[1] + " " + z[2]; } }
        }
        Tabs { anchors.horizontalCenter: parent.horizontalCenter; anchors.horizontalCenterOffset: root.roomy ? -40 : 0; y: 12; names: ["Year", "Month", "Week"]; at: root.level; onPicked: i => { root.zoom(i); win.focus(); } }

        Item {
            id: area
            anchors { fill: parent; topMargin: 62; bottomMargin: 74; leftMargin: 18; rightMargin: root.roomy ? 324 : 18 }
            clip: true
            property real slip: 0
            // Scrolling zooms, at the place you point to
            WheelHandler {
                property real sum: 0
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => { sum += event.angleDelta.y; quiet.restart(); if (Math.abs(sum) < 100 || travel.running) return; let up = sum > 0; sum = 0; if (up) { let v = root.views[root.level], p = v.dayAt(event.x, event.y); if (p) root.day = p; root.zoom(root.level + 1); } else root.zoom(root.level - 1); }
                property Timer quiet: Timer { interval: 300; onTriggered: parent.sum = 0 }
            }
            component Level: Item {
                id: lv
                required property int n
                width: area.width; height: area.height
                readonly property bool now: root.level === n
                readonly property bool leaving: ghost.level === n
                visible: now || leaving
                enabled: now && !travel.running
                // The small one lives in a corner of the big one: both follow the same camera
                readonly property bool outer: root.level === n ? !ghost.inward : ghost.inward           // shows more time than the other
                readonly property real k: !travel.running ? 0 : outer ? (ghost.inward ? ghost.t : 1 - ghost.t) : (ghost.inward ? 1 - ghost.t : ghost.t)
                readonly property rect s: ghost.small
                opacity: travel.running ? (outer ? 1 - Math.min(1, k * 1.5) : 1 - Math.max(0, k * 1.4 - 0.4)) : 1
                transform: [
                    Scale { xScale: lv.outer ? 1 + (area.width / lv.s.width - 1) * lv.k : 1 + (lv.s.width / area.width - 1) * lv.k; yScale: lv.outer ? 1 + (area.height / lv.s.height - 1) * lv.k : 1 + (lv.s.height / area.height - 1) * lv.k },
                    Translate { x: (lv.outer ? -lv.s.x * area.width / lv.s.width : lv.s.x) * lv.k + (lv.now ? area.slip : 0); y: (lv.outer ? -lv.s.y * area.height / lv.s.height : lv.s.y) * lv.k }
                ]
            }

            // ---------------- The year ----------------
            Level {
                id: year
                n: 0
                readonly property real cw: width / 4
                readonly property real ch: height / 3
                function spot() { let m = root.day.getMonth(); return Qt.rect(m % 4 * cw, Math.floor(m / 4) * ch, cw, ch); }
                function dayAt(x, y) { let m = Math.max(0, Math.min(11, Math.floor(x / cw) + 4 * Math.floor(y / ch))); return m === root.day.getMonth() ? null : D.day(root.day.getFullYear(), m, 1); }
                Repeater {
                    model: 12
                    Item {
                        id: mini
                        required property int index
                        readonly property bool on: root.day.getMonth() === index
                        x: index % 4 * year.cw; y: Math.floor(index / 4) * year.ch; width: year.cw; height: year.ch
                        Rectangle { anchors { fill: parent; margins: 3 } radius: 14; color: Qt.alpha(Kit.ink, over.containsMouse ? 0.07 : mini.on ? 0.04 : 0); Behavior on color { ColorAnimation { duration: 120 } } }
                        Label { x: 16; y: 9; text: root.monthNames[mini.index]; color: mini.index === root.today.getMonth() && root.day.getFullYear() === root.today.getFullYear() ? Kit.accent : Kit.strong; font { pixelSize: 14; weight: Font.DemiBold } }
                        Grid {
                            x: 12; y: 31; columns: 7
                            readonly property real w: (mini.width - 24) / 7
                            readonly property real h: (mini.height - 38) / 6
                            Repeater {
                                model: year.visible ? D.grid(root.day.getFullYear(), mini.index, Kit.weekStart) : []
                                Item {
                                    required property var modelData
                                    readonly property bool mine: modelData.getMonth() === mini.index
                                    readonly property int busy: mine ? root.on(modelData).length : 0
                                    readonly property bool today: mine && D.same(modelData, root.today)
                                    width: parent.w; height: parent.h
                                    // The more plans, the brighter
                                    Rectangle { anchors.centerIn: parent; width: Math.min(parent.width, parent.height) + 2; height: width; radius: width / 2; color: parent.today ? Kit.accent : Qt.alpha(Kit.accent, Math.min(0.55, parent.busy * 0.2)) }
                                    Label { anchors.centerIn: parent; visible: parent.mine; text: parent.modelData.getDate(); font { pixelSize: 12; weight: parent.today ? Font.DemiBold : Font.Normal } color: parent.today ? Kit.bg : parent.busy ? Kit.strong : Kit.muted }
                                }
                            }
                        }
                        Tap { id: over; onClicked: { if (!mini.on) root.day = D.day(root.day.getFullYear(), mini.index, 1); root.zoom(1); win.focus(); } }
                    }
                }
            }

            // ---------------- The month ----------------
            Level {
                id: month
                n: 1
                readonly property var days: D.grid(root.day.getFullYear(), root.day.getMonth(), Kit.weekStart)
                readonly property int rows: days[35].getMonth() === root.day.getMonth() ? 6 : 5
                readonly property real cw: width / 7
                readonly property real ch: (height - 24) / rows
                readonly property int fit: Math.max(1, Math.floor((ch - 34) / 21))
                function row() { return Math.max(0, Math.floor(days.findIndex(d => D.same(d, root.day)) / 7)); }
                function spot() { return Qt.rect(0, 24 + row() * ch, width, ch); }
                function dayAt(x, y) { return days[Math.max(0, Math.min(6, Math.floor(x / cw))) + 7 * Math.max(0, Math.min(rows - 1, Math.floor((y - 24) / ch)))]; }
                Repeater { model: 7; Label { required property int index; x: index * month.cw + 10; y: 0; text: root.dayNames[(index + Kit.weekStart) % 7].slice(0, 3); color: Kit.muted; font.pixelSize: 12 } }
                Repeater {
                    model: month.visible ? month.rows * 7 : 0
                    Rectangle {
                        id: cell
                        required property int index
                        readonly property date d: month.days[index]
                        readonly property bool mine: d.getMonth() === root.day.getMonth()
                        readonly property bool now: D.same(d, root.today)
                        readonly property bool picked: D.same(d, root.day)
                        readonly property var list: root.on(d)
                        x: index % 7 * month.cw + 2; y: 24 + Math.floor(index / 7) * month.ch + 2; width: month.cw - 4; height: month.ch - 4; radius: 12
                        color: drop.at === index ? Qt.alpha(Kit.accent, 0.22) : Qt.alpha(Kit.ink, (mine ? 0.045 : 0.015) + (over.containsMouse ? 0.035 : 0))
                        border { width: picked ? 1.5 : 0; color: Qt.alpha(Kit.accent, 0.55) }
                        Behavior on color { ColorAnimation { duration: 120 } }
                        Rectangle { visible: cell.now; x: 6; y: 5; width: 24; height: 24; radius: 12; color: Kit.accent }
                        Label { x: 6; y: 5; width: 24; height: 24; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: cell.d.getDate(); color: cell.now ? Kit.bg : cell.mine ? Kit.strong : Kit.muted; opacity: cell.mine ? 1 : 0.7; font { pixelSize: 14; weight: cell.now ? Font.DemiBold : Font.Medium } }
                        Label { visible: Kit.ethiopian; anchors { right: parent.right; rightMargin: 9 } y: 9; color: Kit.muted; opacity: cell.mine ? 0.9 : 0.55; font.pixelSize: 12; text: { let p = D.ethiopian(cell.d).split(" "); return p[0] === "1" ? p[1].slice(0, 3) + " 1" : p[0]; } }
                        Tap { id: over; cursorShape: Qt.ArrowCursor; onClicked: { root.open = null; root.day = cell.d; win.focus(); } onDoubleClicked: root.begin(cell.d) }
                        // A plan for this day
                        Rectangle { visible: over.containsMouse || plus.containsMouse; anchors { right: parent.right; bottom: parent.bottom; margins: 5 } z: 3; width: 24; height: 24; radius: 12; color: plus.containsMouse ? Kit.accent : Qt.tint(Kit.panel, Qt.alpha(Kit.ink, 0.2)); Glyph { anchors.centerIn: parent; code: 0xf0415; color: plus.containsMouse ? Kit.bg : Kit.ink; font.pixelSize: 15 } Tap { id: plus; onClicked: { root.begin(cell.d); } } }
                        Column {
                            x: 5; y: 32; width: parent.width - 10; spacing: 2
                            Repeater {
                                model: cell.list.length > month.fit ? cell.list.slice(0, month.fit - 1).concat([{ more: cell.list.length - month.fit + 1 }]) : cell.list
                                Rectangle {
                                    id: chip
                                    required property var modelData
                                    readonly property bool draft: modelData.id === "draft"
                                    width: parent.width; height: 19; radius: 6
                                    color: modelData.more ? "transparent" : draft ? root.tone(modelData) : Qt.alpha(root.tone(modelData), grab.containsMouse || root.open?.id === modelData.id ? 0.4 : 0.22)
                                    opacity: drop.e?.id === modelData.id && drop.active ? 0.35 : 1
                                    // While you type, the plan already lies on its day
                                    SequentialAnimation on scale { running: chip.draft; NumberAnimation { from: 0.8; to: 1; duration: 260; easing { type: Easing.OutBack; overshoot: 2 } } }
                                    Label { x: 6; width: parent.width - 10; anchors.verticalCenter: parent.verticalCenter; font { pixelSize: 12; weight: Font.Medium } color: chip.draft ? Kit.bg : chip.modelData.more ? Kit.muted : Kit.strong; text: chip.modelData.more ? chip.modelData.more + (month.fit < 2 ? " plans" : " more") : (chip.modelData.start !== null ? When.clock(chip.modelData.start) + " " : "") + (chip.modelData.name || "...") }
                                    MouseArea {
                                        id: grab
                                        anchors.fill: parent; hoverEnabled: true; enabled: !chip.draft; cursorShape: Qt.PointingHandCursor; preventStealing: true
                                        property point from
                                        onPressed: mouse => from = Qt.point(mouse.x, mouse.y)
                                        onPositionChanged: mouse => { if (!pressed || chip.modelData.more) return; if (!drop.active && Math.hypot(mouse.x - from.x, mouse.y - from.y) > 6) { root.open = null; drop.e = chip.modelData; drop.from = cell.index; drop.active = true; } if (drop.active) { let p = mapToItem(month, mouse.x, mouse.y); drop.x = p.x - drop.width / 2; drop.y = p.y - 11; drop.at = Math.max(0, Math.min(6, Math.floor(p.x / month.cw))) + 7 * Math.max(0, Math.min(month.rows - 1, Math.floor((p.y - 24) / month.ch))); } }
                                        onReleased: { if (drop.active) { let by = drop.at - drop.from; drop.active = false; drop.at = -1; if (by) root.move(chip.modelData, by); return; } root.day = cell.d; if (chip.modelData.more) return root.zoom(2); root.look(chip.modelData, cell.d); }
                                    }
                                }
                            }
                        }
                    }
                }
                Rectangle { id: drop; property var e: null; property bool active: false; property int at: -1; property int from; visible: active; z: 5; width: month.cw - 14; height: 23; radius: 7; color: root.tone(e); rotation: -2; Label { x: 8; width: parent.width - 14; anchors.verticalCenter: parent.verticalCenter; text: drop.e?.name ?? ""; color: Kit.bg; font { pixelSize: 12; weight: Font.DemiBold } } }
            }

            // ---------------- The week ----------------
            Level {
                id: week
                n: 2
                readonly property date first: root.monday(root.day)
                readonly property real x0: 46
                readonly property real cw: (width - x0) / 7
                readonly property real y0: 74
                readonly property real hour: (height - y0 - 6) / 21          // the night takes half the room
                function py(m) { return y0 + (m < 360 ? m / 120 : 3 + (m - 360) / 60) * hour; }
                function at(y) { let h = (y - y0) / hour; return Math.max(0, Math.min(1439, Math.round((h < 3 ? h * 120 : 360 + (h - 3) * 60) / 15) * 15)); }
                function spot() { return Qt.rect(0, 0, width, height); }
                function dayAt(x, y) { return null; }
                Repeater { model: [0, 6, 9, 12, 15, 18, 21]; Item { required property int modelData; y: week.py(modelData * 60); width: week.width; Rectangle { x: week.x0; width: parent.width - x; height: 1; color: Kit.hairline } Label { x: 0; width: 36; horizontalAlignment: Text.AlignRight; y: -8; text: When.clock(parent.modelData * 60); color: Kit.muted; font.pixelSize: 12 } } }
                Repeater {
                    model: week.visible ? 7 : 0
                    Item {
                        id: col
                        required property int index
                        readonly property date d: D.day(week.first.getFullYear(), week.first.getMonth(), week.first.getDate() + index)
                        readonly property bool now: D.same(d, root.today)
                        readonly property var all: root.on(d)
                        // Plans at the same time stand next to each other
                        readonly property var placed: { let l = all.filter(e => e.start !== null).map(e => ({ e, lane: 0, lanes: 1 })), group = [], end = -1; for (let p of l) { if (p.e.start >= end) { group.forEach(g => g.lanes = Math.max(...group.map(q => q.lane)) + 1); group = []; } let used = group.filter(g => g.e.end > p.e.start).map(g => g.lane), k = 0; while (used.includes(k)) k++; p.lane = k; group.push(p); end = Math.max(end, p.e.end); } group.forEach(g => g.lanes = Math.max(...group.map(q => q.lane)) + 1); return l; }
                        x: week.x0 + index * week.cw; width: week.cw; height: week.height
                        Rectangle { anchors { fill: parent; leftMargin: 2; rightMargin: 2 } radius: 12; color: Qt.alpha(col.now ? Kit.accent : Kit.ink, col.now ? 0.07 : D.same(col.d, root.day) ? 0.045 : 0.02) }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; y: 5; text: root.dayNames[col.d.getDay()].slice(0, 3) + (Kit.ethiopian ? "  " + D.ethiopian(col.d).split(" ")[0] : ""); color: Kit.muted; font.pixelSize: 12 }
                        Glyph { readonly property var w: root.weather[When.iso(col.d)] ?? null; visible: w !== null && col.width > 74; anchors { right: parent.right; rightMargin: 9 } y: 26; code: root.weatherGlyph(w?.kind); color: Kit.muted; font.pixelSize: 16 }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; y: 20; text: col.d.getDate(); color: col.now ? Kit.accent : Kit.strong; font { pixelSize: 21; weight: Font.DemiBold } }
                        // Empty time: pull a new plan there
                        MouseArea {
                            id: empty
                            y: week.y0; width: parent.width; height: parent.height - y
                            property int a; property int b
                            readonly property bool drawing: pressed && Math.abs(b - a) >= 15
                            onPressed: mouse => { root.open = null; root.day = col.d; win.focus(); a = b = week.at(mouse.y + week.y0); }
                            onPositionChanged: mouse => b = week.at(mouse.y + week.y0)
                            onReleased: if (Math.abs(b - a) >= 15) { root.begin(col.d, Math.min(a, b), Math.max(a, b)); }
                            onDoubleClicked: root.begin(col.d, Math.min(1380, a), Math.min(1440, a + 60))
                        }
                        Rectangle { visible: empty.drawing; x: 4; width: parent.width - 8; y: week.py(Math.min(empty.a, empty.b)); height: week.py(Math.max(empty.a, empty.b)) - y; radius: 8; color: Qt.alpha(Kit.accent, 0.5); Label { x: 8; y: 4; text: When.clock(Math.min(empty.a, empty.b)) + " to " + When.clock(Math.max(empty.a, empty.b)); color: Kit.strong; font.pixelSize: 12 } }
                        // For the whole day
                        Column { x: 5; y: 49; width: parent.width - 10; Repeater { model: col.all.filter(e => e.start === null).slice(0, 1); Rectangle { required property var modelData; width: parent.width; height: 19; radius: 6; color: modelData.id === "draft" ? root.tone(modelData) : Qt.alpha(root.tone(modelData), 0.24); Label { x: 6; width: parent.width - 10; anchors.verticalCenter: parent.verticalCenter; text: (parent.modelData.name || "...") + (col.all.filter(e => e.start === null).length > 1 ? " +" + (col.all.filter(e => e.start === null).length - 1) : ""); color: parent.modelData.id === "draft" ? Kit.bg : Kit.strong; font { pixelSize: 12; weight: Font.Medium } } Tap { onClicked: if (parent.modelData.id !== "draft") root.look(parent.modelData, col.d) } } } }
                        Repeater {
                            model: col.placed
                            Rectangle {
                                id: block
                                required property var modelData
                                readonly property var e: modelData.e
                                readonly property bool draft: e.id === "draft"
                                property int by: 0; property int s: e.start; property int f: e.end
                                x: 4 + modelData.lane * (col.width - 8) / modelData.lanes + by * week.cw; width: (col.width - 8) / modelData.lanes - (modelData.lane < modelData.lanes - 1 ? 2 : 0)
                                y: week.py(s) + 1; height: Math.max(18, week.py(f) - week.py(s) - 2); z: hold.pressed ? 9 : 1; radius: 8
                                color: draft ? root.tone(e) : Qt.tint(Kit.panel, Qt.alpha(root.tone(e), hold.pressed ? 0.6 : hold.containsMouse ? 0.42 : 0.32))
                                scale: hold.pressed && hold.moved ? 1.03 : 1; Behavior on scale { NumberAnimation { duration: 120 } }
                                SequentialAnimation on opacity { running: block.draft; NumberAnimation { from: 0.3; to: 1; duration: 200 } }
                                Label { x: 8; y: block.height < 34 ? (block.height - height) / 2 : 5; width: parent.width - 12; text: (block.e.name || (block.draft ? "..." : "New plan")); color: block.draft ? Kit.bg : Kit.strong; font { pixelSize: 12; weight: Font.DemiBold } }
                                Label { visible: block.height >= 34; x: 8; y: 20; width: parent.width - 12; text: When.clock(block.s) + " to " + When.clock(block.f); color: block.draft ? Kit.bg : Kit.ink; font.pixelSize: 12 }
                                MouseArea {
                                    id: hold
                                    anchors.fill: parent; hoverEnabled: true; enabled: !block.draft; preventStealing: true
                                    readonly property bool edge: mouseY > height - 7 && height > 20
                                    property bool stretch: false; property bool moved: false; property point from; property int s0; property int f0
                                    cursorShape: (pressed ? stretch : edge) ? Qt.SizeVerCursor : Qt.PointingHandCursor
                                    onPressed: mouse => { stretch = edge; moved = false; from = mapToItem(week, mouse.x, mouse.y); s0 = block.s; f0 = block.f; }
                                    onPositionChanged: mouse => { if (!pressed) return; let p = mapToItem(week, mouse.x, mouse.y); if (!moved && Math.hypot(p.x - from.x, p.y - from.y) < 5) return; moved = true; root.open = null; if (stretch) block.f = Math.max(s0 + 15, week.at(p.y)); else { let n = Math.max(0, Math.min(1440 - f0 + s0, week.at(week.py(s0) + p.y - from.y))); block.s = n; block.f = n + f0 - s0; block.by = Math.max(-col.index, Math.min(6 - col.index, Math.round((p.x - from.x) / week.cw))); } }
                                    onReleased: { if (!moved) return root.look(block.e, col.d); if (stretch) root.change(block.e.id, { end: block.f }); else root.move(block.e, block.by, block.s); }
                                }
                            }
                        }
                        Rectangle { visible: col.now; x: 2; width: parent.width - 4; height: 2; radius: 1; y: week.py(root.clock.getHours() * 60 + root.clock.getMinutes()); color: Kit.accent; z: 3; Rectangle { x: -4; y: -3; width: 8; height: 8; radius: 4; color: Kit.accent } }
                    }
                }
            }

        }

        // ---------------- At the side: one plan, or the day ----------------
        Rectangle {
            id: side
            property bool hunting: false
            readonly property var e: root.shown
            property var was: null; onEChanged: if (e) was = e         // stays readable while it leaves
            readonly property bool form: root.open !== null && e !== null
            property bool picking: false
            function fill(focus) { hunting = false; picking = false; name.text = e?.name ?? ""; note.text = e?.note ?? ""; sheet.contentY = 0; if (focus) Qt.callLater(() => name.forceActiveFocus()); else win.focus(); }
            function search() { root.open = null; hunting = true; Qt.callLater(() => find.forceActiveFocus()); }
            function stop() { hunting = false; find.text = ""; win.focus(); }
            visible: opacity > 0; opacity: root.roomy || form || hunting ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 140 } }
            anchors { top: parent.top; topMargin: 62; bottom: parent.bottom; bottomMargin: root.roomy ? 18 : 74; right: parent.right; rightMargin: 18 }
            width: 292; radius: 18; color: root.roomy ? Qt.alpha(Kit.ink, 0.045) : Qt.tint(Kit.bg, Qt.alpha(Kit.ink, 0.13)); border { width: root.roomy ? 0 : 1; color: Qt.alpha(Kit.ink, 0.13) }
            MouseArea { anchors.fill: parent; onPressed: win.focus() }
            component Head: Label { color: Kit.muted; font { pixelSize: 13; weight: Font.Medium } }
            component Line: Rectangle {                       // one plan in a list
                id: line
                property var p; property date d; property string at
                width: parent?.width ?? 0; height: 46; radius: 11; color: Qt.alpha(Kit.ink, lineOver.containsMouse ? 0.07 : 0)
                Rectangle { x: 8; y: 9; width: 4; height: 28; radius: 2; color: root.tone(line.p) }
                Label { x: 22; y: 5; width: parent.width - 32; text: line.p?.name || "Plan"; color: Kit.strong; font { pixelSize: 14; weight: Font.Medium } }
                Label { x: 22; y: 25; width: parent.width - 32; text: line.at + (line.p?.note ? "    " + line.p.note.split("\n")[0] : ""); color: Kit.muted; font.pixelSize: 12 }
                Tap { id: lineOver; onClicked: root.look(line.p, line.d) }
            }

            // ---- The day you are at, and what comes ----
            Flickable {
                anchors { fill: parent; margins: 16; rightMargin: 12 } contentHeight: agenda.height; clip: true; boundsBehavior: Flickable.StopAtBounds
                visible: !side.form && !side.hunting
                Column {
                    id: agenda
                    width: parent.width - 4; spacing: 4
                    Label { width: parent.width; color: Kit.strong; font { pixelSize: 20; weight: Font.DemiBold } text: { let n = D.number(root.day) - D.number(root.today); return n === 0 ? "Today" : n === 1 ? "Tomorrow" : n === -1 ? "Yesterday" : root.dayNames[root.day.getDay()]; } }
                    Head { width: parent.width; text: { let n = D.number(root.day) - D.number(root.today); return (Math.abs(n) < 2 ? root.dayNames[root.day.getDay()] + " " : "") + root.day.getDate() + " " + root.monthNames[root.day.getMonth()] + (Math.abs(n) > 1 ? ", " + D.distance(root.day, root.today).toLowerCase() : ""); } }
                    Row {
                        readonly property var w: root.weather[When.iso(root.day)] ?? null
                        visible: w !== null; spacing: 8; topPadding: 6
                        Glyph { code: root.weatherGlyph(parent.w?.kind); color: Kit.accent; font.pixelSize: 19 }
                        Label { height: 20; verticalAlignment: Text.AlignVCenter; text: parent.w ? Math.round(parent.w.high) + "° and " + Math.round(parent.w.low) + "° at night" : ""; color: Kit.ink }
                    }
                    Item { width: 1; height: 8 }
                    Repeater { model: root.on(root.day).filter(e => e.id !== "draft"); Line { required property var modelData; p: modelData; d: root.day; at: modelData.start === null ? "All day" : When.clock(modelData.start) + " to " + When.clock(modelData.end) } }
                    Label { visible: !root.on(root.day).length; text: "Nothing planned"; color: Kit.muted; topPadding: 4; bottomPadding: 8 }
                    Pill { text: "Add a plan"; icon: 0xf0415; onClicked: root.begin(root.day) }
                    Item { width: 1; height: 16 }
                    Head { visible: next.count > 0; text: "Coming up"; bottomPadding: 2 }
                    Repeater { id: next; model: root.coming(5); Line { required property var modelData; p: modelData.e; d: modelData.d; at: { let s = root.soonIs(modelData.d, modelData.e); return s[0].toUpperCase() + s.slice(1) + (modelData.e.start !== null ? ", " + When.clock(modelData.e.start) : ""); } } }
                }
            }

            // ---- Finding a plan ----
            Column {
                anchors { fill: parent; margins: 14 } visible: side.hunting && !side.form; spacing: 10
                Rectangle {
                    width: parent.width; height: 38; radius: 19; color: Qt.alpha(Kit.ink, 0.08); border { width: 1; color: find.activeFocus ? Qt.alpha(Kit.accent, 0.6) : "transparent" }
                    Glyph { x: 13; anchors.verticalCenter: parent.verticalCenter; code: 0xf0349; color: Kit.muted; font.pixelSize: 16 }
                    TextInput { id: find; anchors { left: parent.left; leftMargin: 38; right: parent.right; rightMargin: 36; verticalCenter: parent.verticalCenter } color: Kit.strong; clip: true; selectByMouse: true; font { family: "Outfit"; pixelSize: 14 } Label { visible: !find.text; text: "Find a plan"; color: Kit.muted } Keys.onPressed: event => { if (event.key === Qt.Key_Escape) side.stop(); else if ([Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { let f = found.model[0]; if (f) root.look(f.e, f.d); } else return; event.accepted = true; } }
                    Pill { anchors { right: parent.right; rightMargin: 3; verticalCenter: parent.verticalCenter } quiet: true; icon: 0xf0156; onClicked: side.stop() }
                }
                Label { visible: find.text.trim() !== "" && !found.count; x: 8; text: "No plan with that"; color: Kit.muted }
                ListView { id: found; width: parent.width; height: parent.height - 48; clip: true; model: root.hunt(find.text); boundsBehavior: Flickable.StopAtBounds; delegate: Line { required property var modelData; width: found.width; p: modelData.e; d: modelData.d; at: modelData.d.getDate() + " " + root.monthNames[modelData.d.getMonth()] + (modelData.d.getFullYear() !== root.today.getFullYear() ? " " + modelData.d.getFullYear() : "") + (modelData.e.start !== null ? ", " + When.clock(modelData.e.start) : "") } }
            }

            // ---- One plan ----
            Flickable {
                id: sheet
                anchors { fill: parent; topMargin: 14; bottomMargin: 62 } contentHeight: inner.height + 8; clip: true; boundsBehavior: Flickable.StopAtBounds; visible: side.form
                Column {
                    id: inner
                    x: 16; width: parent.width - 32; spacing: 7
                    component Gap: Item { width: 1; height: 2 }
                    Head { text: root.open?.id === "draft" ? "New plan" : "Plan" }
                    Rectangle {
                        width: parent.width; height: 42; radius: 12; color: Qt.alpha(Kit.ink, 0.07); border { width: 1.5; color: name.activeFocus ? Qt.alpha(Kit.accent, 0.7) : "transparent" }
                        TextInput {
                            id: name
                            anchors { fill: parent; leftMargin: 13; rightMargin: 13 } verticalAlignment: TextInput.AlignVCenter; color: Kit.strong; clip: true; selectByMouse: true; selectionColor: Qt.alpha(Kit.accent, 0.4); font { family: "Outfit"; pixelSize: 16; weight: Font.DemiBold }
                            onTextEdited: root.edit({ name: text })
                            Keys.onPressed: event => { if ([Qt.Key_Return, Qt.Key_Enter].includes(event.key)) root.finish(); else if (event.key === Qt.Key_Escape) { root.open = null; win.focus(); } else return; event.accepted = true; }
                            Label { visible: !name.text; anchors.verticalCenter: parent.verticalCenter; text: "What is it?"; color: Kit.muted; font.pixelSize: 16 }
                        }
                    }
                    Gap { }
                    Head { text: (side.was?.again ?? "") !== "" ? "First day" : "Day" }
                    Rectangle {
                        width: parent.width; height: 38; radius: 12; color: Qt.alpha(Kit.ink, dayOver.containsMouse || side.picking ? 0.11 : 0.07)
                        Glyph { x: 13; anchors.verticalCenter: parent.verticalCenter; code: 0xf00ed; color: Kit.accent; font.pixelSize: 17 }
                        Label { x: 40; width: parent.width - 66; anchors.verticalCenter: parent.verticalCenter; color: Kit.strong; font.weight: Font.Medium; text: { if (!side.was) return ""; let d = When.day(side.was.day); return root.dayNames[d.getDay()] + " " + d.getDate() + " " + root.monthNames[d.getMonth()] + (d.getFullYear() !== root.today.getFullYear() ? " " + d.getFullYear() : ""); } }
                        Glyph { anchors { right: parent.right; rightMargin: 11; verticalCenter: parent.verticalCenter } code: side.picking ? 0xf0143 : 0xf0140; color: Kit.muted; font.pixelSize: 17 }
                        Tap { id: dayOver; onClicked: side.picking = !side.picking }
                    }
                    Days { visible: side.picking; width: parent.width; today: root.today; day: side.was ? When.day(side.was.day) : root.today; busy: d => root.events.some(e => When.on(e, d)); onPicked: d => { side.picking = false; root.edit({ day: When.iso(d) }); } }
                    Gap { }
                    Item {
                        width: parent.width; height: 20
                        Head { text: "Time" }
                        Row {
                            anchors.right: parent.right; spacing: 8
                            readonly property bool on: side.was?.start === null
                            Head { text: "All day"; height: 20; verticalAlignment: Text.AlignVCenter }
                            Rectangle { width: 36; height: 20; radius: 10; color: parent.on ? Kit.accent : Qt.alpha(Kit.ink, 0.2); Behavior on color { ColorAnimation { duration: 140 } } Rectangle { x: parent.parent.on ? 18 : 2; y: 2; width: 16; height: 16; radius: 8; color: parent.parent.on ? Kit.bg : Kit.strong; Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } } } Tap { anchors.margins: -6; onClicked: root.edit(parent.parent.on ? { start: 540, end: 600 } : { start: null, end: null }) } }
                        }
                    }
                    Rectangle {
                        width: parent.width; height: 62; radius: 12; color: Qt.alpha(Kit.ink, 0.07); visible: side.was?.start !== null
                        Row {
                            id: times
                            anchors.centerIn: parent
                            readonly property int a: side.was?.start ?? 540
                            readonly property int b: side.was?.end ?? 600
                            function from(v) { let l = b - a; v = Math.max(0, Math.min(1425, v)); root.edit({ start: v, end: Math.min(1440, v + l) }); }
                            function to(v) { root.edit(v > a ? { end: Math.min(1440, v) } : { end: v, start: Math.max(0, v - (b - a)) }); }
                            component N: Spin { size: 25; anchors.verticalCenter: parent.verticalCenter }
                            component T: Label { anchors.verticalCenter: parent.verticalCenter; color: Kit.muted; font.pixelSize: 22; leftPadding: 7; rightPadding: 7 }
                            N { most: 23; value: Math.floor(times.a / 60); next: am; onPicked: v => times.from(v * 60 + times.a % 60) }
                            T { text: ":" }
                            N { id: am; step: 5; value: times.a % 60; next: bh; onPicked: v => times.from(Math.floor(times.a / 60) * 60 + v) }
                            T { text: "to"; font.pixelSize: 14; leftPadding: 16; rightPadding: 16 }
                            N { id: bh; most: 23; value: Math.floor(times.b / 60) % 24; next: bm; onPicked: v => times.to((v || (times.b % 60 ? 0 : 24)) * 60 + times.b % 60) }
                            T { text: ":" }
                            N { id: bm; step: 5; value: times.b % 60; onPicked: v => times.to(Math.floor(times.b / 60) * 60 + v) }
                        }
                    }
                    Gap { }
                    component Choice: Pill { property bool on; height: 28; implicitWidth: 0; width: Math.max(32, text.length * 6.7 + 15); color: on ? Qt.alpha(Kit.accent, 0.32) : Qt.alpha(Kit.ink, held ? 0.14 : 0.07) }
                    Head { text: "Repeat every" }
                    Flow { width: parent.width + 6; spacing: 4; Repeater { model: [["No", ""], ["Day", "day"], ["Week", "week"], ["Month", "month"], ["Year", "year"]]; Choice { required property var modelData; text: modelData[0]; on: (side.was?.again ?? "") === modelData[1]; onClicked: root.edit({ again: modelData[1] }) } } }
                    Gap { }
                    Head { text: "Remind me"; visible: side.was?.start !== null }
                    Flow { visible: side.was?.start !== null; width: parent.width + 6; spacing: 4; Repeater { model: [["No", -1], ["On time", 0], ["10 min", 10], ["1 h", 60], ["1 day", 1440]]; Choice { required property var modelData; text: modelData[0]; on: (side.was?.early ?? 10) === modelData[1]; onClicked: root.edit({ early: modelData[1] }) } } }
                    Gap { }
                    Head { text: "Colour" }
                    Row { spacing: 9; topPadding: 2; Repeater { model: root.tones; Rectangle { required property var modelData; required property int index; readonly property bool on: (side.was?.tint ?? 0) === index; width: 28; height: 28; radius: 14; color: "transparent"; border { width: on ? 2 : 0; color: Kit.strong } Rectangle { anchors.centerIn: parent; width: parent.on ? 18 : 22; height: width; radius: width / 2; color: parent.modelData; Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutBack } } } Tap { onClicked: root.edit({ tint: parent.index }) } } } }
                    Gap { }
                    Head { text: "Note" }
                    Rectangle {
                        width: parent.width; height: Math.max(58, note.contentHeight + 22); radius: 12; color: Qt.alpha(Kit.ink, 0.07); border { width: 1.5; color: note.activeFocus ? Qt.alpha(Kit.accent, 0.7) : "transparent" }
                        TextEdit { id: note; anchors { fill: parent; margins: 11 } color: Kit.ink; wrapMode: TextEdit.Wrap; selectByMouse: true; selectionColor: Qt.alpha(Kit.accent, 0.4); font { family: "Outfit"; pixelSize: 14 } onTextChanged: if (activeFocus) root.edit({ note: text }); Keys.onPressed: event => { if (event.key === Qt.Key_Escape) { win.focus(); event.accepted = true; } } Label { visible: !note.text; text: "Place, link or anything else"; color: Kit.muted } }
                    }
                    Pill { readonly property string link: (side.was?.note ?? "").match(/https?:\/\/\S+/)?.[0] ?? ""; visible: link !== ""; text: "Open the link"; icon: 0xf03cc; onClicked: Qt.openUrlExternally(link) }
                }
            }
            Row {
                visible: side.form; anchors { left: parent.left; bottom: parent.bottom; margins: 14 } spacing: 6
                Pill { height: 36; strong: true; text: root.open?.id === "draft" ? "Add plan" : "Done"; onClicked: root.finish() }
                Pill { height: 36; visible: root.open?.id === "draft"; quiet: true; text: "Cancel"; onClicked: { root.open = null; win.focus(); } }
                Pill { height: 36; width: 36; visible: root.open?.id !== "draft"; quiet: true; icon: 0xf018f; hint: "The same once more"; onClicked: { let e = Object.assign({}, side.e); root.begin(When.day(root.open.day)); root.fresh = Object.assign(e, { id: "draft", day: root.open.day, not: [], again: "" }); side.fill(true); } }
                Pill { height: 36; width: 36; visible: root.open?.id !== "draft"; quiet: true; icon: 0xf01b4; hint: side.was?.again ? "Remove all of them, Delete" : "Remove, Delete"; onClicked: { root.remove(side.e.id); win.focus(); } }
                Pill { height: 36; visible: root.open?.id !== "draft" && (side.was?.again ?? "") !== ""; quiet: true; text: "Skip this day"; onClicked: { root.remove(side.e.id, root.open.day); win.focus(); } }
            }
        }

        // ---- Type a plan ----
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 20; bottomMargin: 18; rightMargin: root.roomy ? 326 : 20 }
            height: 44; radius: 22; color: Qt.alpha(Kit.ink, words.activeFocus ? 0.1 : 0.06); border { width: 1; color: words.activeFocus ? Qt.alpha(Kit.accent, 0.6) : "transparent" }
            visible: opacity > 0; opacity: Kit.message ? 0 : 1; Behavior on opacity { NumberAnimation { duration: 160 } }
            Glyph { x: 17; anchors.verticalCenter: parent.verticalCenter; code: 0xf0415; color: words.activeFocus ? Kit.accent : Kit.muted }
            TextInput {
                id: words
                anchors { left: parent.left; leftMargin: 44; right: answer.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                color: Kit.strong; clip: true; selectByMouse: true; selectionColor: Qt.alpha(Kit.accent, 0.4); font { family: "Outfit"; pixelSize: 16 }
                // The calendar follows what you write
                onTextChanged: { if (text) root.open = null; follow(); }
                function follow() { if (root.draft?.found && !travel.running) { let d = When.day(root.draft.day); if (!D.same(d, root.day)) root.day = d; } }
                Label { visible: !words.text; text: "Or just write it: Lunch with Sara friday 13:00"; color: Kit.muted; font.pixelSize: 16 }
                Keys.onPressed: event => { if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.add(); else if (event.key === Qt.Key_Escape) { if (text) { text = ""; root.day = root.today; } else win.focus(); } else if (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_Z && Kit.back) Kit.undo(); else return; event.accepted = true; }
            }
            Row {
                id: answer
                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                spacing: 12; visible: words.text !== "" && root.draft !== null
                Label { anchors.verticalCenter: parent.verticalCenter; color: Kit.accent; font { pixelSize: 14; weight: Font.Medium } text: { if (!root.draft) return ""; let s = root.say(root.draft); return s[0].toUpperCase() + s.slice(1); } }
                Pill { strong: true; text: "Add"; onClicked: { root.add(); words.forceActiveFocus(); } }
            }
        }
    }
}
