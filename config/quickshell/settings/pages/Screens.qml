import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Widgets
import qs
import "../parts"
// Your screens, as they stand on the desk. Anything that could leave you without a picture is only
// tried for 15 seconds, and goes back by itself; Hyprland counts, so it works even if this app is gone.
Column {
    id: page
    width: parent?.width ?? 0
    spacing: 18

    property var screens: []            // [{ id, name, label, w, h, hz, scale, turn, x, y, on, modes }]
    property string picked: ""
    readonly property var now: screens.find(s => s.id === picked) ?? screens[0] ?? null
    readonly property bool several: screens.length > 1

    Process {
        id: look
        running: true
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector { onStreamFinished: page.read(App.parse(text)) }
    }
    Timer { id: soon; interval: 350; onTriggered: look.running = true }
    Connections { target: Hyprland; function onRawEvent(event) { if (/^(monitoradded|monitorremoved|configreloaded)$/.test(event.name)) soon.restart(); } }

    // Two of the same screen, or one that says nothing about itself, go by the socket they are in
    property var same: []
    function known(m) { return m.description && !same.includes(m.description) ? m.description : "socket " + m.name; }
    function read(list) {
        if (!Array.isArray(list)) return;
        let old = screens, all = list.map(m => m.description);
        same = all.filter((d, i) => all.indexOf(d) !== i);
        screens = list.map(m => {
            // No size while it is off: use what it had, or its own
            let was = old.find(o => o.id === page.known(m)), off = m.disabled || !m.width;
            let modes = [];
            for (let t of m.availableModes) {
                let p = t.match(/^(\d+)x(\d+)@([\d.]+)Hz$/);
                if (p && !modes.some(o => o.w == p[1] && o.h == p[2] && Math.abs(o.hz - p[3]) < 0.02)) modes.push({ w: +p[1], h: +p[2], hz: +p[3] });
            }
            let own = off ? (was && was.w ? was : { w: modes[0]?.w ?? 1920, h: modes[0]?.h ?? 1080, hz: modes[0]?.hz ?? 60, scale: 1, turn: 0, x: 0, y: 0 }) : { w: m.width, h: m.height, hz: m.refreshRate, scale: m.scale, turn: m.transform, x: m.x, y: m.y };
            let laptop = /^(eDP|LVDS|DSI)/.test(m.name);
            return { id: page.known(m), name: m.name, laptop: laptop, label: laptop ? "Laptop" : m.model || m.name, maker: m.make,
                w: own.w, h: own.h, hz: own.hz, scale: own.scale, turn: own.turn, x: own.x, y: own.y, on: !off, modes: modes, inches: Math.round(Math.hypot(m.physicalWidth, m.physicalHeight) / 25.4) };
        });
        if (!now || !screens.some(s => s.id === picked)) { let first = list.find(m => m.focused) ?? list[0]; picked = first ? known(first) : ""; }
        plan.settle();
        if (!placed) calm.start();
    }
    property bool placed: false         // at first they are just there; later they glide
    Timer { id: calm; interval: 60; onTriggered: page.placed = true }
    // Size on the desktop, after scale and turning
    function wide(s) { return Math.round((s.turn % 2 ? s.h : s.w) / s.scale); }
    function tall(s) { return Math.round((s.turn % 2 ? s.w : s.h) / s.scale); }
    function spec(s) { return s.w + "x" + s.h + "@" + s.hz.toFixed(2) + "|" + Math.round(s.x) + "x" + Math.round(s.y) + "|" + Number(s.scale.toFixed(6)) + "|" + s.turn + "|" + (s.on ? "on" : "off"); }

    // ---- Changing them ----
    property var trying: null           // { id: spec } while it is only tried
    property int seconds: 0
    function change(id, what, risky) {
        let s = screens.find(s => s.id === id), next = screens.map(o => o.id === id ? Object.assign({}, o, what) : o), me = next.find(o => o.id === id);
        // It grew or shrank: the ones beside it make room
        let dx = wide(me) - wide(s), dy = tall(me) - tall(s);
        for (let o of next) if (o !== me && o.on) {
            if (o.x >= s.x + wide(s) - 1) o.x += dx;
            else if (o.y >= s.y + tall(s) - 1) o.y += dy;
        }
        put(next, risky);
    }
    function put(next, risky) {
        let on = next.filter(s => s.on), left = Math.min(...on.map(s => s.x)), top = Math.min(...on.map(s => s.y));
        next = next.map(s => Object.assign({}, s, { x: s.x - left, y: s.y - top }));
        let specs = {};
        for (let s of next) specs[s.id] = spec(s);
        let lua = "{" + Object.keys(specs).map(k => "[" + JSON.stringify(k) + "]=" + JSON.stringify(specs[k])).join(",") + "}";
        App.hypr("require('settings').try(15," + lua + ")");
        screens = next;
        trying = specs;
        if (risky) { seconds = 15; count.restart(); keep.forceActiveFocus(); } else accept();
        soon.restart();
    }
    function accept() {
        if (!trying) return;
        count.stop();
        App.hypr("require('settings').keep()");
        // Already in place, so only remember it
        let c = Object.assign({}, App.chosen);
        for (let k in trying) c["screen " + k] = trying[k];
        App.chosen = c;
        App.save();
        trying = null;
        seconds = 0;
    }
    function goBack() {
        if (!trying) return;
        count.stop(); trying = null; seconds = 0;
        App.hypr("require('settings').keep()");
        App.run(["hyprctl", "reload"]);
        soon.restart();
    }
    Component.onDestruction: goBack()
    Timer { id: count; interval: 1000; repeat: true; onTriggered: if (--page.seconds <= 0) page.goBack() }
    readonly property bool mine: Object.keys(App.chosen).some(k => k.startsWith("screen "))
    function forget() {
        let c = Object.assign({}, App.chosen);
        for (let k in c) if (k.startsWith("screen ")) delete c[k];
        App.chosen = c;
        App.save();
        App.run(["hyprctl", "reload"]);
        soon.restart();
    }

    // Something better this screen can do
    readonly property var tip: {
        if (trying) return null;
        for (let s of now ? [now].concat(screens.filter(o => o !== now)) : []) {
            let t = better(s);
            if (t) return { id: s.id, mode: t.mode, text: (s === now ? "" : s.label + ": ") + t.text };
        }
        return null;
    }
    function better(s) {
        if (!s.on) return null;
        let same = s.modes.filter(m => m.w === s.w && m.h === s.h && m.hz > s.hz + 5).sort((a, b) => b.hz - a.hz)[0];
        if (same) return { mode: same, text: "It can do " + Math.round(same.hz) + " Hz at this size, which looks smoother." };
        if (s.hz >= 50) return null;
        let other = s.modes.filter(m => m.hz >= 59 && m.w * m.h >= 1280 * 720).sort((a, b) => b.w * b.h - a.w * a.h || b.hz - a.hz)[0];
        return other ? { mode: other, text: "At " + Math.round(s.hz) + " Hz everything moves a little choppy. " + other.w + " × " + other.h + " runs at " + Math.round(other.hz) + " Hz." } : null;
    }
    // Sizes that fit this many dots exactly; Hyprland refuses the others
    function scales(s) {
        let list = [];
        for (let k = 120; k <= 360; k++) if (s.w * 120 % k === 0 && s.h * 120 % k === 0 && s.h * 120 / k >= 600) list.push(k / 120);
        if (!list.some(v => Math.abs(v - s.scale) < 0.004)) list.push(s.scale);
        return list.sort((a, b) => a - b);
    }
    // A new mode may not go with the old scale: take the nearest that does
    function mode(m) {
        let s = Object.assign({}, now, m), keep = Math.min(...scales(Object.assign({}, s, { scale: 1 })).map(v => Math.abs(v - now.scale))) < 0.004;
        change(now.id, { w: m.w, h: m.h, hz: m.hz, scale: keep ? now.scale : scales(Object.assign({}, s, { scale: 1 })).reduce((a, v) => Math.abs(v - now.scale) < Math.abs(a - now.scale) ? v : a, 1) }, true);
    }

    // ---------------- The desk ----------------
    Card {
        id: plan
        width: parent.width; height: 236
        clip: true
        property real k: 0.1            // how much smaller than real
        property real ox: 0
        property real oy: 0
        function settle() {
            let on = page.screens.filter(s => s.on);
            if (!on.length) return;
            let r = Math.max(...on.map(s => s.x + page.wide(s))), b = Math.max(...on.map(s => s.y + page.tall(s))), l = Math.min(...on.map(s => s.x)), t = Math.min(...on.map(s => s.y));
            k = Math.min((width - 90) / (r - l), 168 / (b - t), 0.16);
            ox = (width - (r - l) * k) / 2 - l * k;
            oy = (height - 22 - (b - t) * k) / 2 - t * k;
        }
        onWidthChanged: settle()
        // The nearest place where it touches another screen and covers none
        function snap(s, x, y) {
            let w = page.wide(s), h = page.tall(s), others = page.screens.filter(o => o.on && o.id !== s.id), best = null;
            let clear = (x, y) => !others.some(o => x < o.x + page.wide(o) - 1 && x + w > o.x + 1 && y < o.y + page.tall(o) - 1 && y + h > o.y + 1);
            for (let o of others) {
                let W = page.wide(o), H = page.tall(o);
                let slideY = v => { v = Math.max(o.y - h + 80, Math.min(o.y + H - 80, v)); for (let e of [o.y, o.y + H - h, o.y + (H - h) / 2]) if (Math.abs(v - e) < 70) return e; return v; };
                let slideX = v => { v = Math.max(o.x - w + 80, Math.min(o.x + W - 80, v)); for (let e of [o.x, o.x + W - w, o.x + (W - w) / 2]) if (Math.abs(v - e) < 70) return e; return v; };
                for (let [px, py] of [[o.x - w, slideY(y)], [o.x + W, slideY(y)], [slideX(x), o.y - h], [slideX(x), o.y + H]]) {
                    let far = Math.hypot(px - x, py - y);
                    if (clear(px, py) && (!best || far < best.far)) best = { x: Math.round(px), y: Math.round(py), far: far };
                }
            }
            return best ?? s;
        }
        Repeater {
            model: ScriptModel { values: page.screens.filter(s => s.on); objectProp: "id" }
            Item {
                id: one
                required property var modelData
                readonly property bool now: page.now?.id === modelData.id
                property bool lifted: false
                property real liftX
                property real liftY
                x: lifted ? liftX : plan.ox + modelData.x * plan.k
                y: lifted ? liftY : plan.oy + modelData.y * plan.k
                width: page.wide(modelData) * plan.k; height: page.tall(modelData) * plan.k
                z: lifted ? 2 : now ? 1 : 0
                scale: lifted ? 1.03 : 1
                Behavior on x { enabled: page.placed && !one.lifted; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: page.placed && !one.lifted; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: page.placed; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: page.placed; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                ClippingRectangle {
                    anchors { fill: parent; margins: 2 }
                    radius: 9
                    color: App.bg
                    Image { anchors.fill: parent; source: App.wallpaper ? "file://" + App.wallpaper : ""; sourceSize.width: 500; fillMode: Image.PreserveAspectCrop; asynchronous: true; opacity: one.now ? 1 : 0.6; Behavior on opacity { NumberAnimation { duration: 160 } } }
                    Rectangle { anchors.fill: parent; color: Qt.alpha(App.bg, 0.42) }
                    Column {
                        anchors.centerIn: parent
                        spacing: 1
                        Label { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, one.width - 14); text: one.modelData.label; color: App.strong; font { pixelSize: 14; weight: Font.DemiBold } }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; visible: one.width > 110; text: one.modelData.w + " × " + one.modelData.h; font.pixelSize: 12; opacity: 0.85 }
                    }
                }
                Rectangle { anchors { fill: parent; margins: 1 } radius: 10; color: "transparent"; border { width: 2; color: one.now ? App.accent : Qt.alpha(App.ink, 0.25) } Behavior on border.color { ColorAnimation { duration: 160 } } }
                MouseArea {
                    anchors.fill: parent
                    property real sx
                    property real sy
                    cursorShape: page.several ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor
                    preventStealing: true
                    onPressed: mouse => { page.picked = one.modelData.id; let p = mapToItem(plan, mouse.x, mouse.y); sx = p.x - one.x; sy = p.y - one.y; }
                    onPositionChanged: mouse => {
                        if (!pressed || !page.several || page.trying) return;
                        let p = mapToItem(plan, mouse.x, mouse.y), x = p.x - sx, y = p.y - sy;
                        if (!one.lifted && Math.hypot(x - one.x, y - one.y) < 5) return;
                        one.liftX = x; one.liftY = y; one.lifted = true;
                    }
                    onReleased: {
                        if (!one.lifted) return;
                        let to = plan.snap(one.modelData, (one.x - plan.ox) / plan.k, (one.y - plan.oy) / plan.k), was = one.modelData;
                        one.lifted = false;
                        if (to.x === was.x && to.y === was.y) return;
                        page.put(page.screens.map(s => s.id === was.id ? Object.assign({}, s, { x: to.x, y: to.y }) : s), false);
                    }
                }
            }
        }
        Row {
            anchors { bottom: parent.bottom; left: parent.left; margins: 12 }
            spacing: 6
            Repeater {
                model: page.screens.filter(s => !s.on)
                Pill { required property var modelData; text: modelData.label + " is off"; icon: 0xf0379; onClicked: page.picked = modelData.id; border { width: page.now?.id === modelData.id ? 1.5 : 0; color: App.accent } }
            }
        }
        Label { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 12 } visible: page.screens.filter(s => s.on).length > 1; text: "Drag them to where they stand on your desk"; color: App.muted; font.pixelSize: 12 }
        Pill { anchors { right: parent.right; bottom: parent.bottom; margins: 8 } visible: page.mine && !page.trying; quiet: true; icon: 0xf054d; text: "Put back"; onClicked: page.forget() }
    }

    // ---------------- Is this fine? ----------------
    Rectangle {
        width: parent.width; height: 64; radius: 16
        visible: page.seconds > 0
        color: Qt.alpha(App.accent, 0.16)
        border { width: 1; color: Qt.alpha(App.accent, 0.5) }
        Column {
            anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
            Label { text: "Does it look right?"; font { pixelSize: 14; weight: Font.DemiBold } }
            Label { text: "It goes back by itself in " + page.seconds + (page.seconds === 1 ? " second" : " seconds"); color: App.muted; font { pixelSize: 12; features: { "tnum": 1 } } }
        }
        Row {
            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            spacing: 8
            Pill { text: "Go back"; onClicked: page.goBack() }
            Pill { id: keep; text: "Keep it"; strong: true; onClicked: page.accept() }
        }
    }
    Rectangle {
        width: parent.width; height: 58; radius: 16
        visible: page.tip !== null
        color: Qt.alpha(App.yellow, 0.1)
        border { width: 1; color: Qt.alpha(App.yellow, 0.3) }
        Glyph { x: 18; code: 0xf0335; color: App.yellow; font.pixelSize: 18; anchors.verticalCenter: parent.verticalCenter }
        Label { x: 48; width: parent.width - 48 - use.width - 34; wrapMode: Text.Wrap; maximumLineCount: 2; text: page.tip?.text ?? ""; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 12 }
        Pill { id: use; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } text: "Try it"; onClicked: { let t = page.tip; page.picked = t.id; page.mode(t.mode); } }
    }

    Group {
        title: page.now ? page.now.label + (page.now.maker && !page.now.laptop && !page.now.label.startsWith(page.now.maker.split(" ")[0]) ? "  ·  " + page.now.maker : "") + (page.now.inches > 5 ? "  ·  " + page.now.inches + " inch" : "") : ""
        Line { first: true; title: "In use"; visible: page.several; Toggle { on: page.now?.on ?? true; enabled: !page.trying && (!on || page.screens.filter(s => s.on).length > 1); opacity: enabled ? 1 : 0.4; onToggled: page.now.on ? page.change(page.now.id, { on: false }, true) : page.change(page.now.id, { on: true, x: Math.max(...page.screens.filter(s => s.on).map(s => s.x + page.wide(s))), y: 0 }, true) } }
        Line {
            first: !page.several
            title: "Resolution"
            detail: page.now && page.now.modes[0] && page.now.w === page.now.modes[0].w && page.now.h === page.now.modes[0].h ? "" : "Its own is " + (page.now?.modes[0] ? page.now.modes[0].w + " × " + page.now.modes[0].h : "")
            enabled: !!page.now?.on && !page.trying
            Drop {
                readonly property var sizes: { let seen = []; for (let m of page.now?.modes ?? []) if (!seen.some(o => o.w === m.w && o.h === m.h)) seen.push(m); return seen.sort((a, b) => b.w * b.h - a.w * a.h); }
                options: sizes.map(m => [m.w + "x" + m.h, m.w + " × " + m.h])
                value: page.now ? page.now.w + "x" + page.now.h : ""
                onPicked: v => { let best = page.now.modes.filter(m => m.w + "x" + m.h === v).sort((a, b) => b.hz - a.hz)[0]; if (v !== value) page.mode(best); }
            }
        }
        Line {
            title: "Refresh rate"
            enabled: !!page.now?.on && !page.trying
            Drop {
                options: (page.now?.modes ?? []).filter(m => m.w === page.now.w && m.h === page.now.h).sort((a, b) => b.hz - a.hz).map(m => [m.hz, Number(m.hz.toFixed(2)) + " Hz"])
                value: options.reduce((a, o) => Math.abs(o[0] - page.now.hz) < Math.abs(a - page.now.hz) ? o[0] : a, options[0]?.[0] ?? 0)
                onPicked: v => { if (v !== value) page.mode({ w: page.now.w, h: page.now.h, hz: v }); }
            }
        }
        Line {
            title: "Scale"
            detail: "How big everything is"
            enabled: !!page.now?.on && !page.trying
            Drop {
                options: page.now ? page.scales(page.now).map(v => [Number(v.toFixed(4)), Math.round(v * 100) + "%" + (Math.abs(v - 1) < 0.004 ? "" : "   like " + Math.round(page.now.w / v) + " × " + Math.round(page.now.h / v))]) : []
                value: options.reduce((a, o) => Math.abs(o[0] - page.now.scale) < Math.abs(a - page.now.scale) ? o[0] : a, 1)
                onPicked: v => { if (v !== value) page.change(page.now.id, { scale: v }, false); }
            }
        }
        Line { title: "Rotation"; enabled: !!page.now?.on && !page.trying; Choice { options: [[0, "Normal"], [1, "Left"], [2, "Upside down"], [3, "Right"]]; value: page.now?.turn ?? 0; onPicked: v => { if (v !== value) page.change(page.now.id, { turn: v }, true); } } }
        Line {
            visible: !!page.now?.laptop && !!App.computer?.light
            title: "Brightness"
            Slide {
                id: light
                width: 220
                from: 0.05; to: 1; step: 0.01
                onMoved: v => { value = v; if (!dim.running) dim.start(); }
                Timer { id: dim; interval: 60; onTriggered: App.run(["brightnessctl", "-c", "backlight", "-q", "-e2", "-n1200", "set", Math.round(light.value * 100) + "%"]) }
                Process { running: true; command: ["brightnessctl", "-c", "backlight", "-e2", "-m"]; stdout: StdioCollector { onStreamFinished: light.value = parseInt(text.split("\n")[0].split(",")[3]) / 100 || 1 } }
            }
        }
    }
}
