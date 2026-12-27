import QtQuick
import qs
import "../parts"
import "../catalog.js" as Catalog
// A day, from noon to noon, so the night is in the middle. Drag its two ends.
Column {
    id: page
    readonly property bool half: App.value("clock.hours") === 12
    width: parent?.width ?? 0
    spacing: 18
    Component.onCompleted: App.ask("sun")
    readonly property var sun: App.facts.sun ?? null
    onSunChanged: if (sun) { App.known("night.from", sun.from); App.known("night.to", sun.to); App.known("night.warmth", sun.warmth); }
    readonly property string mode: App.value("night.mode")
    readonly property bool follows: mode === "sun" && !!sun && sun.set !== null
    readonly property int begin: follows ? sun.set : App.value("night.from") ?? 1200
    readonly property int end: follows ? sun.rise : App.value("night.to") ?? 420
    readonly property int warmth: App.value("night.warmth") ?? 4500
    readonly property bool off: mode === "off"
    property date now: new Date()
    Timer { interval: 20000; running: true; repeat: true; onTriggered: page.now = new Date() }

    // The colour of white paper at this warmth
    function kelvin(k) {
        let t = k / 100, c = v => Math.max(0, Math.min(255, v)) / 255;
        return Qt.rgba(1, c(99.47 * Math.log(t) - 161.12), t <= 19 ? 0 : c(138.52 * Math.log(t - 10) - 305.04), 1);
    }
    readonly property color warm: kelvin(warmth)

    // While you drag the warmth, the screen shows it at once
    Timer {
        id: preview
        interval: 40
        onTriggered: App.run(["hyprctl", "hyprsunset", "temperature", String(page.warmth)])
    }
    // Holding it is enough to see it; letting go puts the time of day back
    Connections { target: App; property bool shown: false; function onHoldingChanged() { if (App.holding === "night.warmth") { shown = true; preview.start(); } else if (shown) { shown = false; App.soon("night"); } } }
    onWarmthChanged: if (App.lastKey === "night.warmth" && !preview.running) preview.start()

    Card {
        id: sky
        width: parent.width; height: 236
        clip: true
        readonly property real inset: 34
        readonly property real ground: 168
        function at(m) { return inset + ((m + 720) % 1440) / 1440 * (width - 2 * inset); }
        function minute(x) { let p = Math.max(0, Math.min(1, (x - inset) / (width - 2 * inset))); return (Math.round(p * 1440 / 5) * 5 + 720) % 1440; }
        function high(m) { return 104 - Math.cos((m - 720) / 1440 * 2 * Math.PI) * 58; }     // the sun's height

        Canvas {
            id: day
            anchors.fill: parent
            opacity: page.off ? 0.35 : 1
            Behavior on opacity { NumberAnimation { duration: 250 } }
            property var watch: [page.begin, page.end, page.warm, App.accent, App.ink, page.now, width]
            onWatchChanged: requestPaint()
            onPaint: {
                let g = getContext("2d");
                g.clearRect(0, 0, width, height);
                let from = (page.begin + 720) % 1440, to = (page.end + 720) % 1440;
                let warmAt = m => {     // 0 normal, 1 warm, fading over 40 minutes before and after
                    let into = (m - from + 1440) % 1440, long = (to - from + 1440) % 1440;
                    return into <= long ? 1 : into > 1400 ? (into - 1400) / 40 : into - long < 40 ? 1 - (into - long) / 40 : 0;
                };
                for (let x = Math.ceil(sky.inset); x < width - sky.inset; x++) {
                    let m = (x - sky.inset) / (width - 2 * sky.inset) * 1440, y = sky.high(m + 720), h = warmAt(m);
                    let shade = g.createLinearGradient(0, y, 0, sky.ground);
                    let c = Qt.tint(Qt.alpha(App.ink, 1), Qt.alpha(page.warm, h));
                    shade.addColorStop(0, Qt.alpha(c, 0.1 + 0.42 * h));
                    shade.addColorStop(1, Qt.alpha(c, 0.02));
                    g.fillStyle = shade;
                    g.fillRect(x, y, 1, sky.ground - y);
                }
                g.beginPath();
                for (let m = 0; m <= 1440; m += 10) { let x = sky.inset + m / 1440 * (width - 2 * sky.inset), y = sky.high(m + 720); m ? g.lineTo(x, y) : g.moveTo(x, y); }
                g.lineWidth = 2; g.strokeStyle = Qt.alpha(App.ink, 0.35); g.stroke();
                g.beginPath(); g.moveTo(sky.inset, sky.ground + 0.5); g.lineTo(width - sky.inset, sky.ground + 0.5); g.lineWidth = 1; g.strokeStyle = Qt.alpha(App.ink, 0.13); g.stroke();
            }
        }
        Repeater {
            model: [720, 1080, 0, 360, 719]
            Label { required property int modelData; x: sky.at(modelData) - width / 2; y: sky.ground + 7; text: Catalog.hour(modelData === 719 ? 720 : modelData, page.half); color: App.muted; font { pixelSize: 10; features: { "tnum": 1 } } }
        }
        // Now
        Item {
            readonly property int m: page.now.getHours() * 60 + page.now.getMinutes()
            x: sky.at(m); y: sky.high(m)
            Rectangle { x: -0.5; width: 1; height: sky.ground - parent.y; color: Qt.alpha(App.strong, 0.5) }
            Rectangle { x: -5; y: -5; width: 10; height: 10; radius: 5; color: App.strong }
            Label { x: -width / 2; y: parent.m > 480 && parent.m < 960 ? 10 : -24; visible: Math.abs(sky.at(parent.m) - sky.at(page.begin)) > 40 && Math.abs(sky.at(parent.m) - sky.at(page.end)) > 40; text: "Now"; color: App.strong; font { pixelSize: 11; weight: Font.DemiBold } }
        }
        component End: Item {
            id: end
            property int m
            property string key
            property int icon
            x: sky.at(m); y: sky.high(m)
            opacity: page.off ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 200 } }
            Behavior on x { enabled: !grab.pressed; NumberAnimation { duration: 420; easing.type: Easing.InOutCubic } }
            Behavior on y { enabled: !grab.pressed; NumberAnimation { duration: 420; easing.type: Easing.InOutCubic } }
            Rectangle {
                x: -15; y: -15; width: 30; height: 30; radius: 15
                color: page.warm
                scale: grab.pressed ? 1.18 : grab.containsMouse ? 1.08 : 1
                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                Glyph { anchors.centerIn: parent; code: end.icon; color: "#33210f"; font.pixelSize: 16 }
            }
            Label { x: -width / 2; y: -42; text: Catalog.hour(end.m, page.half); color: App.strong; font { pixelSize: 15; weight: Font.DemiBold; features: { "tnum": 1 } } }
            MouseArea {
                id: grab
                x: -22; y: -22; width: 44; height: 44
                enabled: !page.follows && !page.off
                hoverEnabled: true
                preventStealing: true
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                onPositionChanged: mouse => { if (pressed) App.set(end.key, sky.minute(mapToItem(sky, mouse.x, 0).x)); }
            }
        }
        End { m: page.begin; key: "night.from"; icon: 0xf059a }
        End { m: page.end; key: "night.to"; icon: 0xf059c }
        Label {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 14 }
            color: App.muted
            font.pixelSize: 11
            text: page.off ? "Off" : page.follows ? "Sunset and sunrise in " + page.sun.place + ", worked out on this computer"
                : page.mode === "sun" && page.sun ? (page.sun.place ? "The sun doesn't rise or set in " + page.sun.place + " today, so your own times are used" : "Your time zone doesn't say where you are, so your own times are used") : "Drag the two ends. It fades in slowly, so you never notice"
        }
    }
    Group { page: "night"; name: "" }
}
