import Quickshell
import Quickshell.Io
import QtQuick
import qs.kit
import "../weather/sky.js" as W

Item {
    id: world
    property var win
    readonly property var keys: [["Left  Right", "Half an hour back or on"], ["Space", "Back to now"], ["Any letter", "Add a city"]]
    function more() { pick.open(); }
    property var places: []             // every town of the time zone list: { zone, name, land, lat, lon }
    property var hours: ({})            // zone -> minutes from UTC
    property real ahead: 0              // minutes you pulled the day by
    property date now: new Date()
    property string over: ""
    readonly property real view: now.getTime() + ahead * 60000
    readonly property var sun: W.sun(view, 0, 0)
    readonly property var chosen: (kept.value?.list ?? []).map(z => places.find(p => p.zone === z)).filter(p => p)
    Store { id: kept; name: "world"; onArrived: if (!value.list && Kit.zone) world.begin() }
    Connections { target: Kit; function onZoneChanged() { if (kept.ready && !kept.value.list) world.begin(); } }
    function begin() { let l = [Kit.zone]; for (let z of ["America/New_York", "Europe/London", "Asia/Dubai", "Asia/Tokyo"]) if (z !== Kit.zone) l.push(z); kept.put({ list: l }); }
    Timer { interval: 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: world.now = new Date() }
    FileView { id: lands; path: "/usr/share/zoneinfo/iso3166.tab"; blockLoading: true; printErrors: false }
    FileView {
        path: "/usr/share/zoneinfo/zone.tab"; blockLoading: true; printErrors: false
        onLoaded: {
            let land = {}; for (let l of lands.text().split("\n")) { let p = l.split("\t"); if (p[1]) land[p[0]] = p[1]; }
            let deg = t => { let s = t[0] === "-" ? -1 : 1, d = t.slice(1), w = d.length > 5 ? d.length - 4 : d.length - 2; return s * (+d.slice(0, w) + +d.slice(w, w + 2) / 60); };
            let all = [];
            for (let l of text().split("\n")) { if (!l || l[0] === "#") continue; let p = l.split("\t"), m = p[1].match(/^([+-]\d+)([+-]\d+)$/); if (m) all.push({ zone: p[2], name: p[2].split("/").pop().replace(/_/g, " "), land: land[p[0]] ?? "", lat: deg(m[1]), lon: deg(m[2]) }); }
            world.places = all;
        }
    }
    onChosenChanged: Qt.callLater(ask)
    function ask() { if (chosen.length) { zones.command = ["sh", "-c", 'for z in "$@"; do echo "$z $(TZ=$z date +%z)"; done', "sh", ...chosen.map(p => p.zone)]; zones.running = true; } }
    Process { id: zones; stdout: StdioCollector { onStreamFinished: { let h = {}; for (let l of text.trim().split("\n")) { let [z, o] = l.split(" "); if (o) h[z] = (o[0] === "-" ? -1 : 1) * (+o.slice(1, 3) * 60 + +o.slice(3, 5)); } world.hours = h; } } }
    Timer { interval: 600000; running: true; repeat: true; onTriggered: world.ask() }
    function there(zone, ms) { return new Date(ms + (hours[zone] ?? 0) * 60000); }
    function clock(d) { return String(d.getUTCHours()).padStart(2, "0") + ":" + String(d.getUTCMinutes()).padStart(2, "0"); }
    NumberAnimation { id: home; target: world; property: "ahead"; to: 0; duration: 700; easing.type: Easing.InOutCubic }
    function key(event) {
        if (pick.shown) return;
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) { home.stop(); ahead += event.key === Qt.Key_Right ? 30 : -30; }
        else if (event.key === Qt.Key_Home || event.key === Qt.Key_Space) home.restart();
        else if (event.text && /[a-z\u00c0-\uffff]/i.test(event.text) && !(event.modifiers & Qt.ControlModifier)) pick.open(event.text);
        else return;
        event.accepted = true;
    }

    // ---- The map: pull the daylight ----
    ShaderEffect {
        id: map
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 8; rightMargin: 8; topMargin: Math.max(0, (room - height) / 2) }
        readonly property real room: world.height - 190       // it stands in the middle of what is free above the towns
        height: Math.min(width * 81 / 216, room)
        property vector2d size: Qt.vector2d(width, height)
        property vector2d sun: Qt.vector2d(world.sun.lon, world.sun.dec)
        property color day: Kit.accent
        property color night: Kit.muted
        property color glow: "#ffcf8f"
        property real shift: 0
        property var land: Image { source: "land.png"; smooth: false; mipmap: false }
        fragmentShader: Qt.resolvedUrl("world.frag.qsb")
        MouseArea {
            anchors.fill: parent
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            property real from; property real was
            onPressed: mouse => { world.win.focus(); home.stop(); from = mouse.x; was = world.ahead; }
            // The light follows the hand: it moves west as time goes on
            onPositionChanged: mouse => { let m = was - (mouse.x - from) / map.width * 1440; world.ahead = Math.max(-1440, Math.min(1440, Math.round(m / 5) * 5)); }
            onWheel: wheel => { home.stop(); world.ahead = Math.max(-1440, Math.min(1440, world.ahead + (wheel.angleDelta.y > 0 ? -15 : 15))); }
        }
        Repeater {
            model: world.chosen
            Item {
                id: pin
                required property var modelData
                readonly property bool on: world.over === modelData.zone
                x: (modelData.lon + 180) / 360 * map.width; y: (79 - modelData.lat) / 135 * map.height
                Rectangle { anchors.centerIn: parent; width: pin.on ? 26 : 0; height: width; radius: 13; color: Qt.alpha(Kit.strong, 0.18); Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutBack } } }
                Rectangle { anchors.centerIn: parent; width: 10; height: 10; radius: 5; color: Kit.strong; border { width: 2; color: Kit.bg } }
                Rectangle {
                    readonly property bool flip: pin.x > map.width - 130
                    x: flip ? -width - 11 : 11; y: -12; width: tag.implicitWidth + 16; height: 24; radius: 12
                    color: Qt.alpha(Kit.bg, 0.78); opacity: pin.on ? 1 : 0; visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 140 } }
                    Label { id: tag; anchors.centerIn: parent; text: pin.modelData.name; color: Kit.strong; font.weight: Font.Medium }
                }
                MouseArea { anchors.centerIn: parent; width: 26; height: 26; hoverEnabled: true; acceptedButtons: Qt.NoButton; onEntered: world.over = pin.modelData.zone; onExited: world.over = "" }
            }
        }
    }
    // The moment on show
    Row {
        anchors { left: parent.left; leftMargin: 24; right: parent.right; bottom: cards.top; bottomMargin: 10 }
        spacing: 14; height: 32
        Label {
            anchors.verticalCenter: parent.verticalCenter
            readonly property int a: Math.abs(world.ahead)
            font.pixelSize: 15
            color: world.ahead ? Kit.strong : Kit.muted
            text: !world.ahead ? "Pull the daylight to see another hour" : (Math.floor(a / 60) ? Math.floor(a / 60) + " h " : "") + (a % 60 ? Math.floor(a % 60) + " min " : "") + (world.ahead > 0 ? "from now" : "ago") + awake
            readonly property string awake: { if (!world.chosen.length) return ""; let s = world.chosen.filter(p => { let h = world.there(p.zone, world.view).getUTCHours(); return h < 7 || h >= 22; }); return s.length === 0 ? ". Everyone is awake" : s.length === 1 ? ". " + s[0].name + " is asleep" : s.length === world.chosen.length ? ". Everyone is asleep" : ". " + s.length + " of them are asleep"; }
        }
        Pill { visible: world.ahead !== 0; text: "Now"; onClicked: home.restart() }
    }

    // ---- The towns ----
    ListView {
        id: cards
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 18; rightMargin: 18; bottomMargin: 18 }
        height: 118; spacing: 10; orientation: ListView.Horizontal; clip: true; boundsBehavior: Flickable.StopAtBounds
        model: world.chosen
        readonly property real each: Math.max(150, (width + 10) / Math.max(1, world.chosen.length) - 10)
        delegate: Rectangle {
            id: card
            required property var modelData
            required property int index
            readonly property date t: world.there(modelData.zone, world.view)
            readonly property real alt: W.sun(world.view, modelData.lat, modelData.lon).alt
            readonly property int gap: (world.hours[modelData.zone] ?? 0) - (world.hours[Kit.zone] ?? -world.now.getTimezoneOffset())
            readonly property int days: Math.floor((world.view + (world.hours[modelData.zone] ?? 0) * 60000) / 864e5) - Math.floor((world.now.getTime() - world.now.getTimezoneOffset() * 60000) / 864e5)
            width: cards.each; height: 118; radius: 16
            // As light as it is there
            color: Qt.tint(Kit.panel, Qt.alpha(Kit.accent, 0.05 + 0.17 * Math.max(0, Math.min(1, (alt + 0.1) / 0.5)))); border { width: 1; color: world.over === modelData.zone ? Qt.alpha(Kit.accent, 0.6) : Kit.hairline }
            Label { x: 14; y: 14; width: parent.width - 44; text: card.modelData.name; font { pixelSize: 15; weight: Font.Medium } }
            Glyph { anchors { right: parent.right; rightMargin: 12 } y: 11; code: card.alt > 0 ? 0xf0599 : 0xf0594; color: card.alt > 0 ? "#ffcf8f" : Kit.muted; font.pixelSize: 17; visible: !tap.containsMouse }
            Rolling { x: 13; y: 35; size: 32; still: Math.abs(world.ahead) > 0; text: world.hours[card.modelData.zone] === undefined ? "" : world.clock(card.t) }
            Label { x: 14; y: 87; width: parent.width - 24; color: Kit.muted; font.pixelSize: 12; text: (card.days === 0 ? "Today" : card.days === 1 ? "Tomorrow" : card.days === -1 ? "Yesterday" : Math.abs(card.days) + " days " + (card.days > 0 ? "ahead" : "back")) + (card.gap ? ", " + (Math.abs(card.gap) % 60 ? (Math.abs(card.gap) / 60).toFixed(2).replace(/0+$/, "") : Math.abs(card.gap) / 60) + " h " + (card.gap > 0 ? "ahead" : "behind") : ", here") }
            MouseArea { id: tap; anchors.fill: parent; hoverEnabled: true; onEntered: world.over = card.modelData.zone; onExited: world.over = "" }
            Pill { visible: tap.containsMouse || hovered; readonly property bool hovered: held; anchors { right: parent.right; top: parent.top; margins: 5 } width: 30; height: 30; quiet: true; icon: 0xf0156; activeFocusOnTab: false; onClicked: { let was = kept.value.list, n = card.modelData.name; kept.put({ list: was.filter(z => z !== card.modelData.zone) }); Kit.say(n + " removed", () => kept.put({ list: was })); } }
        }
    }
    Pill { visible: !world.chosen.length; anchors.centerIn: cards; height: 38; icon: 0xf0415; text: "Add a city"; onClicked: pick.open() }

    // ---- Add a town ----
    Rectangle {
        id: pick
        property bool shown: false
        property int at: 0
        readonly property var found: { let q = words.text.trim().toLowerCase(); if (!q) return []; let s = p => p.name.toLowerCase().startsWith(q) ? 0 : p.land.toLowerCase().startsWith(q) ? 1 : p.name.toLowerCase().includes(q) || p.land.toLowerCase().includes(q) ? 2 : 9; return world.places.map(p => [s(p), p]).filter(a => a[0] < 9).sort((a, b) => a[0] - b[0]).slice(0, 7).map(a => a[1]); }
        onFoundChanged: at = 0
        function open(first) { shown = true; words.text = first ?? ""; words.forceActiveFocus(); words.cursorPosition = words.text.length; }
        function close() { shown = false; world.win.focus(); }
        function take(p) { if (!p) return; close(); if (!kept.value.list.includes(p.zone)) kept.put({ list: kept.value.list.concat([p.zone]) }); Qt.callLater(() => cards.positionViewAtEnd()); }
        anchors.fill: parent; color: Qt.alpha(Kit.panel, 0.94)
        opacity: shown ? 1 : 0; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: pick.close(); onWheel: wheel => wheel.accepted = true }
        Column {
            anchors.horizontalCenter: parent.horizontalCenter; y: 40; width: 400; spacing: 12
            Rectangle {
                width: parent.width; height: 48; radius: 16; color: Qt.alpha(Kit.ink, 0.08); border { width: 1; color: Qt.alpha(Kit.accent, 0.6) }
                TextInput {
                    id: words
                    anchors { fill: parent; leftMargin: 18; rightMargin: 18 } verticalAlignment: TextInput.AlignVCenter
                    color: Kit.strong; font { family: "Outfit"; pixelSize: 18 } clip: true; selectByMouse: true
                    Label { visible: !words.text; anchors.verticalCenter: parent.verticalCenter; text: "A town or a country"; color: Kit.muted; font.pixelSize: 18 }
                    Keys.onPressed: event => { if (event.key === Qt.Key_Escape) pick.close(); else if (event.key === Qt.Key_Down) pick.at = Math.min(pick.found.length - 1, pick.at + 1); else if (event.key === Qt.Key_Up) pick.at = Math.max(0, pick.at - 1); else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) pick.take(pick.found[pick.at]); else return; event.accepted = true; }
                }
            }
            Column {
                width: parent.width
                Repeater {
                    model: pick.found
                    Rectangle {
                        required property var modelData
                        required property int index
                        width: parent.width; height: 42; radius: 12; color: pick.at === index ? Qt.alpha(Kit.accent, 0.18) : "transparent"
                        Label { id: town; x: 18; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData.name; color: Kit.strong; font { pixelSize: 15; weight: Font.Medium } }
                        Label { anchors { left: town.right; leftMargin: 10; verticalCenter: parent.verticalCenter } text: parent.modelData.land; color: Kit.muted }
                        Tap { onPositionChanged: pick.at = parent.index; onClicked: pick.take(parent.modelData) }
                    }
                }
            }
            Label { visible: words.text !== "" && !pick.found.length; x: 18; color: Kit.muted; font.pixelSize: 15; text: "Not in the list. Try the country, or a bigger town near it" }
        }
    }
}
