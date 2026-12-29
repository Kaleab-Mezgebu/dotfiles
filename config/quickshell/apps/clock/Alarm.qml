import Quickshell
import QtQuick
import qs.kit
import "../calendar/dates.js" as D

// Alarms: pull the sun to the hour you want to get up. bell.py does the waiting, this window can be closed.
Item {
    id: page
    property var win
    readonly property var keys: [["Up  Down", "An hour later or earlier"], ["Left  Right", "Five minutes"], ["Space", "On or off"], ["Ctrl  N", "Another alarm"], ["Delete", "Remove it"]]
    property date now: new Date()
    property string here: ""                    // the alarm on show
    readonly property var list: kept.value?.list ?? []
    readonly property var it: list.find(a => a.id === here) ?? null
    property real at: 420                       // minutes, as the sun shows it
    Store { id: kept; name: "alarms"; onArrived: if (!page.it && page.list.length) page.pick(page.list[0].id) }
    Timer { interval: 1000; repeat: true; running: true; onTriggered: page.now = new Date() }
    Timer { id: soon; interval: 250; onTriggered: page.plan() }
    function plan() { Kit.run(["python3", Kit.here + "clock/bell.py", "plan"]); }
    Component.onDestruction: if (soon.running) plan()
    function save(l) { kept.put({ list: l }); soon.restart(); }
    function next(at, days) {          // the next time it is that late, on one of those days
        for (let d = 0; d < 9; d++) { let t = new Date(now.getFullYear(), now.getMonth(), now.getDate() + d, Math.floor(at / 60), at % 60); if (t > now && (!days.length || days.includes(t.getDay()))) return t; }
        return now;
    }
    function iso(d) { return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0"); }
    readonly property date today: D.day(now.getFullYear(), now.getMonth(), now.getDate())
    readonly property date morrow: D.day(now.getFullYear(), now.getMonth(), now.getDate() + 1)
    // When it rings: on its weekdays, on the day you chose, or the next time it is that late
    function moment(a) { if (!a.days.length && a.date) { let [y, m, d] = a.date.split("-"), t = new Date(+y, +m - 1, +d, Math.floor(a.at / 60), a.at % 60); if (t > now) return t; } return next(a.at, a.days); }
    function on(d) {                  // this one day
        let at = Math.round(it.at), t = new Date(d.getFullYear(), d.getMonth(), d.getDate(), Math.floor(at / 60), at % 60);
        if (t <= now) { let n = new Date(now.getTime() + 10 * 60000); at = Math.ceil((n.getHours() * 60 + n.getMinutes()) / 5) * 5; if (at > 1439) return Kit.say("Today is almost over"); Kit.say("That hour is over today, so now it's " + clock(at) + ". Change it as you like"); }
        change(here, { days: [], date: iso(d), at: at, on: true }); pick(here);
    }
    function change(id, what) { save(list.map(a => { if (a.id !== id) return a; let b = Object.assign({}, a, what); if (b.days.length) b.date = ""; let t = moment(b); if (b.date && iso(t) !== b.date) b.date = ""; b.once = b.days.length ? 0 : t.getTime(); return b; })); }
    function pick(id) { let a = list.find(x => x.id === id); if (!a) return; here = id; glide.stop(); glide.to = a.at; glide.start(); }
    function add() { let t = 420, a = { id: "a" + Date.now(), at: t, days: [], date: "", name: "", on: true, once: next(t, []).getTime() }; save(list.concat([a])); pick(a.id); }
    function remove(id) { let old = list, i = old.findIndex(a => a.id === id); save(old.filter(a => a.id !== id)); if (here === id) { let n = list[Math.max(0, i - 1)]; here = ""; if (n) pick(n.id); } Kit.say("Alarm removed", () => { page.save(old); page.pick(id); }); }
    function clock(m) { return String(Math.floor(m / 60)).padStart(2, "0") + ":" + String(Math.round(m) % 60).padStart(2, "0"); }
    function until(a) { let m = Math.max(1, Math.round((moment(a) - now) / 60000)), d = Math.floor(m / 1440), h = Math.floor(m / 60) % 24; return "in " + (d ? d + (d === 1 ? " day " : " days ") : "") + (h ? h + " h " : "") + (d ? "" : m % 60 + " min"); }
    function days(a) { let d = a.days; let t = moment(a); return !d.length ? (iso(t) === iso(today) ? "Today" : iso(t) === iso(morrow) ? "Tomorrow" : "Sun Mon Tue Wed Thu Fri Sat".split(" ")[t.getDay()] + " " + t.getDate() + " " + "Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec".split(" ")[t.getMonth()]) : d.length === 7 ? "Every day" : d.length === 5 && !d.includes(0) && !d.includes(6) ? "Weekdays" : d.length === 2 && d.includes(0) && d.includes(6) ? "Weekend" : [0, 1, 2, 3, 4, 5, 6].map(i => (i + Kit.weekStart) % 7).filter(i => d.includes(i)).map(i => "Sun Mon Tue Wed Thu Fri Sat".split(" ")[i]).join(" "); }
    function key(event) {
        if (month.open) { if (event.key === Qt.Key_Escape) { month.open = false; event.accepted = true; } return; }
        if (!it) { if (event.key === Qt.Key_Return || event.key === Qt.Key_Space) { add(); event.accepted = true; } return; }
        let d = { [Qt.Key_Right]: 5, [Qt.Key_Left]: -5, [Qt.Key_Up]: 60, [Qt.Key_Down]: -60 }[event.key];
        if (d) { let to = (it.at + d * (event.modifiers & Qt.ShiftModifier ? 0.2 : 1) + 1440) % 1440; change(here, { at: to, on: true }); glide.stop(); at = to; }
        else if (event.key === Qt.Key_Space) change(here, { on: !it.on });
        else if (event.key === Qt.Key_Delete) remove(here);
        else if (/^\d$/.test(event.text)) { hours.begin(); hours.first(event.text); }
        else if (event.key === Qt.Key_N && event.modifiers & Qt.ControlModifier) add();
        else return;
        event.accepted = true;
    }
    function set(to) { glide.stop(); at = to; change(here, { at: to, on: true }); }
    function typeInto(box, t) { box.start(t); }
    NumberAnimation { id: glide; target: page; property: "at"; duration: 700; easing.type: Easing.InOutCubic }

    // ---- The sky at that hour ----
    Sky {
        id: sky
        anchors { fill: parent }
        readonly property real a: (page.at / 1440 - 0.5) * 2 * Math.PI
        alt: Math.cos(a) * 0.92 + 0.02
        sun: Qt.vector2d(0.5 + (page.at / 1440 - 0.5) * 1.5, 0.57 - alt * 0.17)
        cloud: 0.3; wind: 0.1; moon: 0.36
    }
    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 250; gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 0.55; color: "#70000000" } GradientStop { position: 1; color: "#90000000" } } }
    Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 260; gradient: Gradient { GradientStop { position: 0; color: "#50000000" } GradientStop { position: 1; color: "transparent" } } }
    MouseArea {
        id: pull
        anchors { fill: parent; topMargin: 58; bottomMargin: 140 }
        enabled: page.it !== null
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        property real from; property real was
        onPressed: mouse => { page.win.focus(); glide.stop(); from = mouse.x; was = page.at; }
        onPositionChanged: mouse => page.at = (Math.round((was + (mouse.x - from) / (sky.width * 1.5) * 1440) / 5) * 5 + 1440 * 2) % 1440
        onReleased: if (page.at !== was) page.change(page.here, { at: page.at, on: true })
        onWheel: wheel => { let to = (Math.round(page.at) + (wheel.angleDelta.y > 0 ? 1 : -1) + 1440) % 1440; page.at = to; page.change(page.here, { at: to, on: true }); }
        // A ring says: you can hold this
        Rectangle { x: sky.sun.x * sky.width - width / 2; y: sky.sun.y * sky.height - 58 - height / 2; width: pull.pressed ? 96 : 84; height: width; radius: width / 2; color: "transparent"; border { width: 1.5; color: "white" } opacity: sky.alt > -0.12 ? (pull.pressed ? 0.8 : 0.4) : 0; Behavior on width { NumberAnimation { duration: 180 } } Behavior on opacity { NumberAnimation { duration: 200 } } }
    }
    Column {
        visible: page.it !== null
        anchors.horizontalCenter: parent.horizontalCenter
        y: 70; spacing: 2
        // Click a number to type it, scroll over it, or use its arrows
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            opacity: page.it?.on ? 1 : 0.6
            component Part: Spin { size: 84; weight: Font.Light; ink: "white"; still: pull.pressed || glide.running; function first(t) { page.typeInto(this, t); } }
            Part { id: hours; most: 23; value: Math.floor(Math.round(page.at) / 60) % 24; next: mins; onPicked: v => page.set(v * 60 + Math.round(page.at) % 60) }
            Label { text: ":"; color: "white"; font { pixelSize: 78; weight: Font.Light } leftPadding: 5; rightPadding: 5 }
            Part { id: mins; most: 59; value: Math.round(page.at) % 60; onPicked: v => page.set(Math.floor(Math.round(page.at) / 60) % 24 * 60 + v) }
        }
        Label { anchors.horizontalCenter: parent.horizontalCenter; opacity: month.open ? 0 : 1; topPadding: 6; color: "white"; font { pixelSize: 15; weight: Font.Medium } text: page.it ? page.it.on ? "Rings " + page.until(Object.assign({}, page.it, { at: Math.round(page.at) })) : "Off" : "" }
        Item {
            anchors.horizontalCenter: parent.horizontalCenter; visible: !month.open; width: Math.max(130, name.implicitWidth + 40); height: 38
            Rectangle { anchors { fill: parent; topMargin: 6 } radius: 16; color: Qt.rgba(0, 0, 0, name.activeFocus ? 0.42 : nameOver.hovered ? 0.34 : 0.24) }
            HoverHandler { id: nameOver; cursorShape: Qt.IBeamCursor }
            TextInput {
                id: name
                anchors { fill: parent; topMargin: 6; leftMargin: 16; rightMargin: 16 } verticalAlignment: TextInput.AlignVCenter; horizontalAlignment: TextInput.AlignHCenter
                color: "white"; clip: true; selectByMouse: true; maximumLength: 40; font { family: "Outfit"; pixelSize: 13 }
                text: page.it?.name ?? ""
                onEditingFinished: if (page.it && text !== page.it.name) page.change(page.here, { name: text })
                Keys.onPressed: event => { if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Escape].includes(event.key)) { page.win.focus(); event.accepted = true; } }
                Label { visible: !name.text; anchors.centerIn: parent; text: "What for?"; color: "white"; opacity: 0.8; font.pixelSize: 13 }
            }
        }
    }
    Column {
        visible: !page.it
        anchors.centerIn: parent; anchors.verticalCenterOffset: -50; spacing: 14
        Label { text: "When do you want to get up?"; color: "white"; font { pixelSize: 26; weight: Font.DemiBold } }
        Pill { anchors.horizontalCenter: parent.horizontalCenter; height: 42; strong: true; text: "Set an alarm"; onClicked: { page.add(); page.win.focus(); } }
    }
    // ---- On which day: once, or again and again ----
    Row {
        visible: page.it !== null
        anchors { horizontalCenter: parent.horizontalCenter; bottom: row.top; bottomMargin: 16 }
        spacing: 6
        component When: Rectangle {
            id: when
            property string text; property bool on: false; property int icon: 0
            signal clicked()
            width: words.implicitWidth + 30; height: 36; radius: 18; color: on ? Kit.accent : Qt.rgba(1, 1, 1, over.containsMouse ? 0.26 : 0.15)
            Behavior on color { ColorAnimation { duration: 160 } }
            Row { id: words; anchors.centerIn: parent; spacing: 7; Glyph { visible: when.icon > 0; code: when.icon; color: when.on ? Kit.bg : "white"; font.pixelSize: 15; anchors.verticalCenter: parent.verticalCenter } Label { anchors.verticalCenter: parent.verticalCenter; text: when.text; color: when.on ? Kit.bg : "white"; font.weight: Font.DemiBold } }
            Tap { id: over; onClicked: { when.clicked(); page.win.focus(); } }
        }
        readonly property string rings: page.it && !page.it.days.length ? page.iso(page.moment(page.it)) : ""
        readonly property bool other: rings !== "" && rings !== page.iso(page.today) && rings !== page.iso(page.morrow)
        When { text: "Today"; on: parent.rings === page.iso(page.today); onClicked: { month.open = false; page.on(page.today); } }
        When { text: "Tomorrow"; on: parent.rings === page.iso(page.morrow); onClicked: { month.open = false; page.on(page.morrow); } }
        When { id: another; icon: 0xf00ed; text: parent.other ? page.days(page.it) : "Another day"; on: parent.other || month.open; onClicked: month.open = !month.open }
        Label { height: 36; verticalAlignment: Text.AlignVCenter; leftPadding: 8; rightPadding: 4; text: "or every"; color: "white"; opacity: 0.85 }
        Repeater {
            model: 7
            Rectangle {
                required property int index
                readonly property int d: (index + Kit.weekStart) % 7
                readonly property bool on: page.it?.days.includes(d) ?? false
                width: 36; height: 36; radius: 18; color: on ? Kit.accent : Qt.rgba(1, 1, 1, t.containsMouse ? 0.26 : 0.15)
                Behavior on color { ColorAnimation { duration: 160 } }
                Label { anchors.centerIn: parent; text: "SMTWTFS"[parent.d]; color: parent.on ? Kit.bg : "white"; font.weight: Font.DemiBold }
                Tap { id: t; onClicked: { month.open = false; let l = page.it.days; page.change(page.here, { days: parent.on ? l.filter(x => x !== parent.d) : l.concat([parent.d]), on: true }); page.win.focus(); } }
            }
        }
    }
    MouseArea { anchors.fill: parent; visible: month.open; onClicked: month.open = false }
    Rectangle {
        id: month
        property bool open: false
        visible: opacity > 0; opacity: open ? 1 : 0; scale: open ? 1 : 0.95; transformOrigin: Item.Bottom
        Behavior on opacity { NumberAnimation { duration: 140 } }
        Behavior on scale { NumberAnimation { duration: 200; easing { type: Easing.OutBack; overshoot: 1.3 } } }
        anchors { horizontalCenter: parent.horizontalCenter; bottom: row.top; bottomMargin: 62 }
        width: 298; height: pickDay.implicitHeight + 28; radius: 18; color: Qt.tint(Kit.bg, Qt.alpha(Kit.ink, 0.1)); border { width: 1; color: Qt.alpha(Kit.ink, 0.13) }
        MouseArea { anchors.fill: parent }
        Days { id: pickDay; x: 16; y: 14; width: parent.width - 32; today: page.today; past: false; day: page.it && !page.it.days.length ? page.moment(page.it) : page.today; onPicked: d => { page.on(d); month.open = false; page.win.focus(); } }
    }
    // ---- All of them ----
    ListView {
        id: row
        visible: page.list.length > 0
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 18; rightMargin: 18; bottomMargin: 18 }
        height: 78; orientation: ListView.Horizontal; spacing: 10; clip: true; boundsBehavior: Flickable.StopAtBounds
        model: page.list
        delegate: Rectangle {
            id: card
            required property var modelData
            readonly property bool on: page.here === modelData.id
            width: 188; height: 78; radius: 16; color: Qt.rgba(1, 1, 1, on ? 0.2 : over.containsMouse ? 0.13 : 0.09); border { width: 1; color: Qt.rgba(1, 1, 1, on ? 0.42 : 0) }
            Tap { id: over; onClicked: { page.pick(card.modelData.id); page.win.focus(); } }
            Label { x: 15; y: 10; text: page.clock(card.on ? page.at : card.modelData.at); color: "white"; opacity: card.modelData.on ? 1 : 0.65; font { pixelSize: 26; weight: Font.Medium } }
            Label { x: 15; y: 48; width: 160; color: "white"; opacity: card.modelData.on ? 0.9 : 0.65; font.pixelSize: 13; text: (card.modelData.name ? card.modelData.name + ", " : "") + page.days(card.modelData) }
            Rectangle {
                anchors { right: parent.right; rightMargin: 14 } y: 15; width: 40; height: 24; radius: 12; color: card.modelData.on ? Kit.accent : Qt.rgba(1, 1, 1, 0.22)
                Behavior on color { ColorAnimation { duration: 160 } }
                Rectangle { x: card.modelData.on ? 19 : 3; y: 3; width: 18; height: 18; radius: 9; color: card.modelData.on ? Kit.bg : "white"; Behavior on x { NumberAnimation { duration: 220; easing { type: Easing.OutBack; overshoot: 1.2 } } } }
                Tap { anchors.margins: -6; onClicked: { page.change(card.modelData.id, { on: !card.modelData.on }); page.win.focus(); } }
            }
            Pill { visible: over.containsMouse || held; anchors { right: parent.right; bottom: parent.bottom; margins: 4 } width: 28; height: 28; quiet: true; ink: "white"; icon: 0xf0156; activeFocusOnTab: false; onClicked: page.remove(card.modelData.id) }
        }
        footer: Item { width: 74; height: 78; Rectangle { x: 10; width: 64; height: 78; radius: 16; color: Qt.rgba(1, 1, 1, plus.containsMouse ? 0.18 : 0.09); Glyph { anchors.centerIn: parent; code: 0xf0415; color: "white"; font.pixelSize: 22 } Tap { id: plus; onClicked: { page.add(); page.win.focus(); } } } }
    }
}
