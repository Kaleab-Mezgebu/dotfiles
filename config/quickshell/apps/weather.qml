//@ pragma AppId desktop-weather
import Quickshell
import QtQuick
import qs.kit
import "weather/sky.js" as W

// Weather: a window with the real sky behind it. Pull the week along the bottom, wipe the glass, breathe on it.
ShellRoot {
    id: root
    property var place: kept.value?.place ?? null       // { name, country, lat, lon }
    property var hours: []                              // { at, temp, feels, rain, chance, code, cloud, wind, hum, snow }
    property real offset: 0                             // the clock there, seconds from UTC
    property double got: 0
    property bool busy: false
    property int asked: 0
    property bool failed: false
    readonly property bool warm: W.warm(kept.value, Qt.locale().measurementSystem === Locale.ImperialUSSystem)
    function degrees(c) { return Math.round(warm ? c * 1.8 + 32 : c); }

    Store {
        id: kept
        name: "weather"
        onArrived: { if (value.last && !root.hours.length) root.take(value.last, value.got); if (root.place) root.fetch(); else choose.open(); }
    }
    function keep(change) { kept.put(Object.assign({}, kept.value, change)); }

    // ---- The forecast, from Open-Meteo: free, no account. It only learns which town you look at. ----
    function get(url, then) {
        let r = new XMLHttpRequest();
        r.onreadystatechange = () => { if (r.readyState !== XMLHttpRequest.DONE) return; let d = null; try { d = JSON.parse(r.responseText); } catch (e) { } then(r.status === 200 ? d : null); };
        r.open("GET", url); r.send();
    }
    function fetch() {
        if (!place) return;
        let p = place, mine = ++asked; busy = true;
        get("https://api.open-meteo.com/v1/forecast?latitude=" + p.lat + "&longitude=" + p.lon + "&timezone=auto&timeformat=unixtime&forecast_days=7&hourly=temperature_2m,apparent_temperature,precipitation,precipitation_probability,weather_code,cloud_cover,wind_speed_10m,relative_humidity_2m,snowfall", d => {
            if (mine !== asked) return;         // another town was chosen meanwhile
            busy = false; failed = !d?.hourly;
            if (failed) return;
            let small = { offset: d.utc_offset_seconds, h: d.hourly };
            take(small, Date.now()); keep({ last: small, got: Date.now() });
        });
    }
    function take(d, when) {
        let h = d.h, all = [];
        for (let i = 0; i < h.time.length; i++) if (h.temperature_2m[i] !== null) all.push({ at: h.time[i] * 1000, temp: h.temperature_2m[i], feels: h.apparent_temperature[i], rain: h.precipitation[i] ?? 0, chance: h.precipitation_probability[i] ?? 0, code: h.weather_code[i] ?? 0, cloud: h.cloud_cover[i] ?? 0, wind: h.wind_speed_10m[i] ?? 0, hum: h.relative_humidity_2m[i] ?? 50, snow: h.snowfall[i] ?? 0 });
        offset = d.offset; got = when; hours = all;
        if (following) view = Date.now();
    }
    Timer { interval: 60000; running: true; repeat: true; onTriggered: { root.beat++; if (root.following) root.view = Date.now(); if (Date.now() - root.got > 1800000) root.fetch(); } }
    property int beat: 0
    Timer { interval: 15000; running: root.busy; onTriggered: { root.asked++; root.busy = false; root.failed = true; } }

    // ---- The moment on show ----
    property real view: Date.now()
    property bool following: true
    readonly property real spot: hours.length ? Math.max(0, Math.min(hours.length - 1.001, (view - hours[0].at) / 3600000)) : 0
    readonly property int at: Math.floor(spot)
    readonly property var now: hours[Math.min(hours.length - 1, Math.round(spot))] ?? null
    function mix(key) { let a = hours[at], b = hours[at + 1] ?? a; return a ? a[key] + (b[key] - a[key]) * (spot - at) : 0; }
    function part(f) { let a = hours[at], b = hours[at + 1] ?? a; return a ? f(a) + (f(b) - f(a)) * (spot - at) : 0; }
    readonly property var sunNow: W.sun(view, place?.lat ?? 20, place?.lon ?? 0)
    readonly property bool dark: sunNow.alt < -0.02
    function there(ms) { return new Date(ms + offset * 1000); }       // read it with the UTC functions
    function clock(ms) { let d = there(ms); return String(d.getUTCHours()).padStart(2, "0") + ":" + String(d.getUTCMinutes()).padStart(2, "0"); }
    readonly property var dayNames: ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    NumberAnimation { id: travel; target: root; property: "view"; easing.type: Easing.InOutCubic; onFinished: if (root.goingBack) { root.goingBack = false; root.following = true; } }
    property bool goingBack: false
    function go(ms, back) { following = false; goingBack = back ?? false; travel.stop(); travel.from = view; travel.to = ms; travel.duration = Math.min(2200, 500 + Math.abs(ms - view) / 3600000 * 22); travel.start(); }

    Frame {
        id: win
        app: "weather"; name: root.place?.name ?? "Weather"
        wide: 940; high: 620; least: Qt.size(640, 460)
        bare: true; pen: "white"
        head: [
            Pill { visible: !root.following && root.hours.length > 0; ink: "white"; text: "Now"; icon: 0xf0450; onClicked: root.go(Date.now(), true) },
            Pill { quiet: true; ink: "white"; icon: 0xf034e; hint: "Another town"; onClicked: choose.open() }
        ]
        keys: [["Left  Right", "Three hours back or on"], ["Shift  Right", "A whole day on"], ["Space", "Back to now"], ["Any letter", "Look for another town"]]
        onKey: event => {
            if (choose.shown) return;
            if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) root.go(Math.max(root.hours[0]?.at ?? 0, Math.min(root.hours[root.hours.length - 1]?.at ?? 0, (travel.running ? travel.to : root.view) + (event.key === Qt.Key_Right ? 1 : -1) * (event.modifiers & Qt.ShiftModifier ? 24 : 3) * 3600000)));
            else if (event.key === Qt.Key_Home || event.key === Qt.Key_Space) root.go(Date.now(), true);
            else if (event.text && /[a-z\u00c0-\uffff]/i.test(event.text) && !(event.modifiers & Qt.ControlModifier)) choose.open(event.text);
            else return;
            event.accepted = true;
        }

        Sky {
            id: sky
            anchors.fill: parent
            alt: root.sunNow.alt
            sun: Qt.vector2d(0.5 + root.sunNow.ha / Math.PI * 0.72, 0.60 - root.sunNow.alt * 0.52)
            cloud: root.part(h => Math.min(1, h.cloud / 100 * 0.92 + (W.wet(h) ? 0.15 : 0)))
            rain: root.part(h => ["rain", "storm"].includes(W.kind(h.code)) ? Math.min(1, 0.35 + h.rain * 0.22) : 0)
            snow: root.part(h => W.kind(h.code) === "snow" ? Math.min(1, 0.45 + h.snow * 0.5) : 0)
            fog: root.part(h => W.kind(h.code) === "fog" ? 0.85 : Math.max(0, h.hum - 88) / 12 * 0.35)
            wind: root.mix("wind") / 50
            mist: root.part(h => Math.max(0, Math.min(0.92, Math.max((7 - h.temp) / 16, (h.hum - 84) / 26, W.kind(h.code) === "rain" ? 0.34 : 0))))
            moon: W.moon(root.view)
            wipe: wiped; breath: blown
            property bool stormy: root.now ? W.kind(root.now.code) === "storm" : false
            Timer { interval: 3600 + Math.random() * 5000; repeat: true; running: sky.stormy && sky.Window.active; onTriggered: { interval = 2600 + Math.random() * 8000; lightning.restart(); } }
            SequentialAnimation { id: lightning; NumberAnimation { target: sky; property: "flash"; to: 0.8; duration: 40 } NumberAnimation { target: sky; property: "flash"; to: 0.15; duration: 90 } NumberAnimation { target: sky; property: "flash"; to: 0.65; duration: 40 } NumberAnimation { target: sky; property: "flash"; to: 0; duration: 500 } }
        }

        // ---- The glass: a finger wipes it, holding still breathes on it ----
        Canvas {
            id: finger
            width: Math.round(sky.width / 2); height: Math.round(sky.height / 2); visible: false
            property var strokes: []
            property bool fade: false
            onPaint: {
                let c = getContext("2d");
                if (fade) { c.globalCompositeOperation = "destination-out"; c.fillStyle = "rgba(0,0,0,0.05)"; c.fillRect(0, 0, width, height); fade = false; c.globalCompositeOperation = "source-over"; }
                c.lineCap = "round"; c.lineJoin = "round";
                for (let s of strokes) for (let [w, a] of [[17, 0.35], [12, 1]]) { c.strokeStyle = "rgba(255,255,255," + a + ")"; c.lineWidth = w; c.beginPath(); c.moveTo(s[0], s[1]); c.lineTo(s[2] + 0.01, s[3]); c.stroke(); }
                strokes = [];
                // New breath covers what was wiped before
                c.globalCompositeOperation = "destination-out";
                for (let p of cover) { let g = c.createRadialGradient(p[0], p[1], 1, p[0], p[1], p[2]); g.addColorStop(0, "rgba(0,0,0,0.22)"); g.addColorStop(0.6, "rgba(0,0,0,0.12)"); g.addColorStop(1, "rgba(0,0,0,0)"); c.fillStyle = g; c.fillRect(p[0] - p[2], p[1] - p[2], p[2] * 2, p[2] * 2); }
                c.globalCompositeOperation = "source-over"; cover = [];
                // The water you pushed together runs down
                c.fillStyle = "white"; c.strokeStyle = "rgba(255,255,255,0.9)";
                for (let d of drips) { let to = d.y + d.v; c.lineWidth = d.w; c.beginPath(); c.moveTo(d.x, d.y); d.x += Math.sin(to * 0.11 + d.s) * 0.14; c.lineTo(d.x, to); c.stroke(); d.y = to; d.left -= d.v; d.v *= d.left < 12 ? 0.9 : 1; }
                if (drips.some(d => d.left <= 0 || d.v < 0.05)) drips = drips.filter(d => d.left > 0 && d.v >= 0.05);
            }
            property var cover: []
            property var drips: []
            property real wet: 0
            Timer { interval: 40; repeat: true; running: finger.drips.length > 0 && sky.Window.active; onTriggered: finger.requestPaint() }
        }
        Canvas {
            id: breathing
            width: Math.round(sky.width / 4); height: Math.round(sky.height / 4); visible: false
            property var puffs: []
            property bool fade: false
            onPaint: {
                let c = getContext("2d");
                if (fade) { c.globalCompositeOperation = "destination-out"; c.fillStyle = "rgba(0,0,0,0.022)"; c.fillRect(0, 0, width, height); fade = false; c.globalCompositeOperation = "source-over"; }
                for (let p of puffs) { let g = c.createRadialGradient(p[0], p[1], 2, p[0], p[1], p[2]); g.addColorStop(0, "rgba(255,255,255,0.16)"); g.addColorStop(0.55, "rgba(255,255,255,0.10)"); g.addColorStop(1, "rgba(255,255,255,0)"); c.fillStyle = g; c.fillRect(0, 0, width, height); }
                puffs = [];
            }
        }
        ShaderEffectSource { id: wiped; sourceItem: finger; hideSource: true; visible: false }
        ShaderEffectSource { id: blown; sourceItem: breathing; hideSource: true; visible: false }
        Timer { interval: 700; repeat: true; running: sky.Window.active && Date.now() - glass.used < 60000 && !glass.pressed; onTriggered: { finger.fade = true; finger.requestPaint(); breathing.fade = true; breathing.requestPaint(); } }
        MouseArea {
            id: glass
            anchors { fill: parent; topMargin: 58 }
            property real lx; property real ly; property bool still: true
            property double used: 0
            function touch(x, y) { finger.strokes = finger.strokes.concat([[lx / 2, (ly + 58) / 2, x / 2, (y + 58) / 2]]); finger.wet += Math.hypot(x - lx, y - ly); if (finger.wet > 95 + Math.random() * 130) { finger.wet = 0; if (finger.drips.length < 14) finger.drips = finger.drips.concat([{ x: x / 2, y: (y + 58) / 2 + 4, v: 0.35 + Math.random() * 0.7, left: 18 + Math.random() * 70, w: 2.2 + Math.random() * 1.4, s: Math.random() * 9 }]); } finger.requestPaint(); lx = x; ly = y; used = Date.now(); if (!kept.value?.wiped) root.keep({ wiped: true }); }
            onPressed: mouse => { win.focus(); lx = mouse.x; ly = mouse.y; still = true; }
            onPositionChanged: mouse => { if (still && Math.hypot(mouse.x - lx, mouse.y - ly) < 6) return; still = false; touch(mouse.x, mouse.y); }
            Timer { interval: 40; repeat: true; running: glass.pressed && glass.still; property int n: 0; onRunningChanged: n = 0; onTriggered: if (++n > 6 && n < 60) { glass.used = Date.now(); breathing.puffs = breathing.puffs.concat([[glass.lx / 4, (glass.ly + 58) / 4, 26 + n * 0.9]]); breathing.requestPaint(); finger.cover = finger.cover.concat([[glass.lx / 2, (glass.ly + 58) / 2, 46 + n * 1.6]]); finger.requestPaint(); } }
        }
        Rectangle { anchors { left: parent.left; top: parent.top; bottom: parent.bottom } width: parent.width * 0.62; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#66000000" } GradientStop { position: 1; color: "transparent" } } }
        Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 230; gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 0.5; color: "#66000000" } GradientStop { position: 1; color: "#80000000" } } }

        // ---- Words ----
        Column {
            visible: root.hours.length > 0
            x: 26; y: 74; spacing: 2
            Row {
                Rolling { id: big; size: 92;  weight: Font.Light; color: "white"; still: strip.pressed || travel.running; text: String(root.hours.length ? root.degrees(root.mix("temp")) : 0).replace("-", "−") }
                // Both are there, so you see there is a choice
                Row {
                    id: units
                    y: 17; leftPadding: 6; activeFocusOnTab: true
                    Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { root.keep({ unit: root.warm ? "c" : "f" }); event.accepted = true; } }
                    Repeater {
                        model: ["c", "f"]
                        Item {
                            id: unit
                            required property string modelData
                            readonly property bool on: root.warm === (modelData === "f")
                            width: 34; height: 32
                            Label { anchors.centerIn: parent; text: "°" + unit.modelData.toUpperCase(); color: "white"; opacity: unit.on ? 1 : unitOver.containsMouse ? 0.85 : 0.5; font { pixelSize: 20; weight: unit.on ? Font.Medium : Font.Normal } Behavior on opacity { NumberAnimation { duration: 140 } } }
                            Rectangle { visible: units.activeFocus && unit.on; anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter; width: 22; height: 2; radius: 1; color: Kit.accent }
                            Tap { id: unitOver; onGo: { root.keep({ unit: unit.modelData }); win.focus(); } }
                        }
                    }
                }
            }
            Label { text: root.now ? W.word(root.now, root.dark) : ""; color: "white"; font { pixelSize: 26; weight: Font.Medium } }
            Item { width: 1; height: 4 }
            Label { width: Math.min(400, win.stage.width * 0.55); wrapMode: Text.WordWrap; elide: Text.ElideNone; color: "white"; opacity: 0.92; font.pixelSize: 15; text: root.hours.length ? W.advice(root.hours, Math.round(root.spot), root.clock) : "" }
            Item { width: 1; height: 6 }
            Label { color: "white"; opacity: 0.8; font.pixelSize: 13; text: root.now ? "Feels like " + root.degrees(root.mix("feels")) + "°     Wind " + Math.round(root.mix("wind") * (root.warm ? 0.621371 : 1)) + (root.warm ? " mph" : " km/h") + "     Humidity " + Math.round(root.mix("hum")) + "%" : "" }
        }
        Label {
            anchors { right: parent.right; rightMargin: 26; bottom: strip.top; bottomMargin: 14 }
            visible: root.hours.length > 0
            color: "white"; font { pixelSize: 15; weight: Font.Medium }
            text: root.following ? (kept.value?.wiped ? "" : "Wipe the glass, or press and hold to breathe on it") : root.dayNames[root.there(root.view).getUTCDay()] + "  " + root.clock(root.view)
        }

        // ---- The week: pull along it ----
        MouseArea {
            id: strip
            visible: root.hours.length > 0
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14; bottomMargin: 28 }
            height: 122
            hoverEnabled: true
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
            readonly property real first: root.hours[0]?.at ?? 0
            readonly property real span: Math.max(1, (root.hours.length - 1) * 3600000)
            readonly property real low: Math.min(...root.hours.map(h => h.temp), 99)
            readonly property real high: Math.max(...root.hours.map(h => h.temp), low + 4)
            function px(ms) { return (ms - first) / span * width; }
            function py(t) { return 82 - (t - low) / (high - low) * 50; }
            function pull(x) { root.following = false; root.goingBack = false; travel.stop(); root.view = first + Math.max(0, Math.min(1, x / width)) * span; }
            onPressed: mouse => { win.focus(); root.go(first + Math.max(0, Math.min(1, mouse.x / width)) * span); }
            onPositionChanged: mouse => { if (pressed && (!travel.running || Math.abs(px(travel.to) - mouse.x) > 4)) pull(mouse.x); }
            onWheel: wheel => pull(px(root.view) + (wheel.angleDelta.y > 0 ? -1 : 1) * width / 168)
            Canvas {
                id: line
                anchors.fill: parent
                readonly property var again: [root.hours, width, height, root.warm, Kit.accent]
                onAgainChanged: requestPaint()
                onPaint: {
                    let c = getContext("2d"), h = root.hours; c.reset(); if (!h.length) return;
                    let lat = root.place.lat, lon = root.place.lon;
                    // Nights are a little darker
                    c.fillStyle = "rgba(0,0,0,0.2)";
                    for (let i = 0; i < h.length - 1; i++) if (W.sun(h[i].at + 1800000, lat, lon).alt < 0) c.fillRect(strip.px(h[i].at), 24, strip.width / (h.length - 1) + 0.5, 66);
                    c.fillStyle = Qt.alpha(Kit.accent, 0.8);
                    for (let p of h) if (p.rain >= 0.1) { let t = Math.min(26, 3 + p.rain * 6); c.fillRect(strip.px(p.at) - 1.5, 90 - t, 3, t); }
                    c.strokeStyle = "white"; c.lineWidth = 2; c.lineJoin = "round"; c.beginPath();
                    for (let i = 0; i < h.length - 1; i++) { let x = strip.px(h[i].at), y = strip.py(h[i].temp), x2 = strip.px(h[i + 1].at), y2 = strip.py(h[i + 1].temp); if (!i) c.moveTo(x, y); c.quadraticCurveTo(x, y, (x + x2) / 2, (y + y2) / 2); }
                    c.stroke();
                }
            }
            Repeater {
                model: {
                    let days = [];
                    for (let h of root.hours) { let d = root.there(h.at), k = d.getUTCDate(), l = days[days.length - 1]; if (!l || l.k !== k) days.push(l = { k, day: d.getUTCDay(), from: h.at, to: h.at, low: h.temp, high: h.temp }); l.to = h.at; l.low = Math.min(l.low, h.temp); l.high = Math.max(l.high, h.temp); }
                    return days.filter(d => d.to - d.from > 6 * 3600000);
                }
                Item {
                    required property var modelData
                    required property int index
                    readonly property bool on: root.view >= modelData.from && root.view < modelData.to + 3600000
                    x: strip.px(modelData.from); width: strip.px(modelData.to) - x; height: strip.height
                    Label { anchors.horizontalCenter: parent.horizontalCenter; y: 0; color: "white"; opacity: parent.on ? 1 : 0.8; font { pixelSize: 13; weight: parent.on ? Font.DemiBold : Font.Normal } text: root.there(Date.now() + root.beat * 0).getUTCDate() === parent.modelData.k ? "Today" : root.dayNames[parent.modelData.day].slice(0, 3) }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter; y: 98; spacing: 8
                        Label { color: "white"; font { pixelSize: 13; weight: Font.Medium } text: root.degrees(parent.parent.modelData.high).toString().replace("-", "−") + "°" }
                        Label { color: "white"; opacity: 0.7; font.pixelSize: 13; text: root.degrees(parent.parent.modelData.low).toString().replace("-", "−") + "°" }
                    }
                }
            }
            Rectangle { x: strip.px(root.view) - 1; y: 24; width: 2; height: 66; radius: 1; color: Qt.alpha("white", 0.55) }
            Rectangle { x: strip.px(root.view) - 7; y: root.hours.length ? strip.py(root.mix("temp")) - 7 : 0; width: 14; height: 14; radius: 7; color: Kit.accent; border { width: 2.5; color: "white" } scale: strip.pressed ? 1.3 : 1; Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } } }
        }
        Label {
            anchors { right: parent.right; rightMargin: 20; bottom: parent.bottom; bottomMargin: 8 }
            visible: root.hours.length > 0
            color: "white"; opacity: 0.6; font.pixelSize: 12
            text: (Date.now() + root.beat * 0 - root.got > 5400000 ? "No connection. From " + Math.round((Date.now() - root.got) / 3600000) + " h ago.   " : "") + "Weather data by Open-Meteo.com"
        }
        Label { anchors.centerIn: parent; text: "Looking outside"; color: "white"; font { pixelSize: 20; weight: Font.Medium } opacity: root.busy && !root.hours.length && !choose.shown ? 0.9 : 0; Behavior on opacity { SequentialAnimation { PauseAnimation { duration: 350 } NumberAnimation { duration: 250 } } } }
        Column {
            anchors.centerIn: parent; spacing: 12
            visible: !root.busy && !root.hours.length && !choose.shown && root.failed
            Label { text: "The weather can't be reached"; color: "white"; font { pixelSize: 20; weight: Font.Medium } }
            Pill { anchors.horizontalCenter: parent.horizontalCenter; ink: "white"; text: "Try again"; onClicked: root.fetch() }
        }

        // ---- Which town ----
        Rectangle {
            id: choose
            property bool shown: false
            property var found: []
            property int at: 0
            property bool none: false
            function open(first) { shown = true; words.text = first ?? ""; found = []; none = false; words.forceActiveFocus(); if (first) words.cursorPosition = first.length; }
            function close() { shown = false; win.focus(); }
            function pick(p) { if (!p) return; close(); root.hours = []; root.following = true; root.view = Date.now(); root.keep({ place: { name: p.name, country: p.country ?? "", lat: p.latitude, lon: p.longitude }, last: null }); root.fetch(); }
            anchors.fill: parent
            color: Qt.alpha(Kit.bg, 0.72)
            opacity: shown ? 1 : 0; visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
            MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: if (root.place) choose.close(); onWheel: wheel => wheel.accepted = true }
            Timer { id: soon; interval: 300; onTriggered: { let q = words.text.trim(); if (q.length < 2) { choose.found = []; return; } root.get("https://geocoding-api.open-meteo.com/v1/search?count=6&name=" + encodeURIComponent(q), d => { if (q !== words.text.trim()) return; choose.found = d?.results ?? []; choose.none = !choose.found.length; choose.at = 0; root.failed = !d; }); } }
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height * 0.24; width: 400; spacing: 14
                Label { text: "Which town?"; color: Kit.strong; font { pixelSize: 26; weight: Font.DemiBold } }
                Rectangle {
                    width: parent.width; height: 48; radius: 16; color: Qt.alpha(Kit.ink, 0.1); border { width: 1; color: Qt.alpha(Kit.accent, 0.6) }
                    TextInput {
                        id: words
                        anchors { fill: parent; leftMargin: 18; rightMargin: 18 }
                        verticalAlignment: TextInput.AlignVCenter
                        color: Kit.strong; font { family: "Outfit"; pixelSize: 18 } clip: true; selectByMouse: true
                        onTextChanged: { choose.none = false; soon.restart(); }
                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Escape) { if (root.place) choose.close(); else win.close(); }
                            else if (event.key === Qt.Key_Down) choose.at = Math.min(choose.found.length - 1, choose.at + 1);
                            else if (event.key === Qt.Key_Up) choose.at = Math.max(0, choose.at - 1);
                            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) choose.pick(choose.found[choose.at]);
                            else return;
                            event.accepted = true;
                        }
                        Label { visible: !words.text; anchors.verticalCenter: parent.verticalCenter; text: "Type its name"; color: Kit.muted; font.pixelSize: 18 }
                    }
                }
                Column {
                    width: parent.width
                    Repeater {
                        model: choose.found
                        Rectangle {
                            required property var modelData
                            required property int index
                            width: parent.width; height: 42; radius: 12; color: choose.at === index ? Qt.alpha(Kit.accent, 0.18) : "transparent"
                            Label { id: town; x: 18; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData.name; color: Kit.strong; font { pixelSize: 15; weight: Font.Medium } }
                            Label { anchors { left: town.right; leftMargin: 10; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: [parent.modelData.admin1, parent.modelData.country].filter(t => t && t !== parent.modelData.name).join(", "); color: Kit.muted }
                            Tap { onPositionChanged: choose.at = parent.index; onClicked: choose.pick(parent.modelData) }
                        }
                    }
                }
                Label { visible: choose.none; x: 18; text: root.failed ? "No connection" : "No town with that name"; color: Kit.muted; font.pixelSize: 15 }
                Label { visible: !words.text; x: 4; width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone; color: Kit.muted; text: "The forecast comes from Open-Meteo.com. It learns the town you type here, nothing else about you." }
            }
        }
    }
}
