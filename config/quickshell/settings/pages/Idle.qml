import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs
import "../parts"
import "../catalog.js" as Catalog
// What happens when you leave: one line of time, with four things to drag along it.
Column {
    id: page
    width: parent?.width ?? 0
    spacing: 18
    readonly property var view: { let p = page.parent; while (p && p.contentItem === undefined) p = p.parent; return p; }
    readonly property var stops: [1, 2, 3, 5, 10, 15, 20, 30, 45, 60, 90, 120, 0]        // 0 is never
    function near(m) { if (!m) return stops.length - 1; let best = 0; stops.forEach((s, i) => { if (s && Math.abs(s - m) < Math.abs(stops[best] - m)) best = i; }); return best; }
    // In between stops too: 11 minutes is just past 10
    function place(m) {
        if (!m) return stops.length - 1;
        for (let i = 0; i < stops.length - 2; i++) if (m <= stops[i + 1]) return m <= stops[0] ? 0 : i + (m - stops[i]) / (stops[i + 1] - stops[i]);
        return stops.length - 2;
    }

    Card {
        id: line
        width: parent.width; height: 214
        readonly property real inset: 52
        readonly property real gap: (width - 2 * inset) / (page.stops.length - 1)
        readonly property real axis: 122
        // Steps that sit close together take turns: above and below the line
        readonly property var steps: [
            { key: "idle.saver", name: "Idle screen", icon: 0xf0594 }, { key: "idle.lock", name: "Lock", icon: 0xf033e },
            { key: "idle.off", name: "Screen off", icon: 0xf0379 }, { key: "idle.sleep", name: "Sleep", icon: 0xf04b2 }]
        readonly property var where: steps.map(s => page.place(App.value(s.key)) * gap)

        Rectangle { x: line.inset; y: line.axis - 1; width: line.gap * (page.stops.length - 2); height: 2; radius: 1; color: Qt.alpha(App.ink, 0.15) }
        Rectangle { x: line.inset; y: line.axis - 1; height: 2; radius: 1; color: Qt.alpha(App.accent, 0.8); width: Math.min(line.gap * (page.stops.length - 2), Math.max(...line.steps.map((s, i) => App.value(s.key) ? line.where[i] : 0))); Behavior on width { NumberAnimation { duration: 200 } } }
        Repeater {
            model: page.stops
            Item {
                required property int modelData
                required property int index
                x: line.inset + index * line.gap; y: line.axis
                Rectangle { x: -1.5; y: -1.5; width: 3; height: 3; radius: 2; color: Qt.alpha(App.ink, 0.4) }
                Label { x: -width / 2; y: 70; text: parent.modelData ? (parent.modelData < 60 ? parent.modelData : parent.modelData / 60 + " h") : "Never"; color: App.muted; font { pixelSize: 10; features: { "tnum": 1 } } }
            }
        }
        Label { x: 18; y: 14; text: "Minutes after you last touched it"; color: App.muted; font.pixelSize: 11 }
        Repeater {
            model: line.steps
            Item {
                id: mark
                required property var modelData
                required property int index
                readonly property int minutes: App.value(modelData.key) ?? 0
                readonly property bool above: index % 2 === 0
                readonly property bool warm: grab.pressed || grab.containsMouse
                // The other one on this side of the line: close together, they step aside for each other
                readonly property real apart: line.where[index] - line.where[(index + 2) % 4]
                readonly property int away: Math.abs(apart) > 104 ? 0 : apart < 0 || apart === 0 && index < 2 ? -1 : 1
                property real aside: Math.abs(apart) < 34 ? away * (34 - Math.abs(apart)) / 2 : 0
                Behavior on aside { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                x: line.inset + line.where[index]; y: line.axis
                z: grab.pressed ? 2 : 1
                Behavior on x { enabled: !grab.pressed; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Rectangle { x: -0.5; y: mark.above ? -24 : 0; width: 1; height: 24; color: Qt.alpha(App.accent, 0.6) }
                Rectangle {
                    x: -15 + mark.aside; y: mark.above ? -50 : 20; width: 30; height: 30; radius: 15
                    color: mark.minutes ? App.accent : Qt.tint(App.bg, Qt.alpha(App.ink, 0.25))
                    scale: grab.pressed ? 1.2 : mark.warm ? 1.08 : 1
                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                    Behavior on color { ColorAnimation { duration: 160 } }
                    Glyph { anchors.centerIn: parent; code: mark.modelData.icon; color: App.bg; font.pixelSize: 15 }
                }
                Label {
                    // The name, or the time while you drag
                    readonly property bool room: mark.away < 0 ? mark.x > width + 30 : mark.x < line.width - width - 30
                    x: !mark.away || !room ? -width / 2 + mark.aside : mark.away < 0 ? mark.aside - width - 21 : mark.aside + 21
                    y: mark.away && room ? (mark.above ? -43 : 27) : mark.above ? -72 : 52
                    text: mark.warm ? Catalog.wait(mark.minutes) : mark.modelData.name
                    color: mark.warm ? App.accent : App.ink
                    font { pixelSize: 12; weight: Font.DemiBold }
                }
                MouseArea {
                    id: grab
                    x: -22 + mark.aside; y: mark.above ? -56 : -4; width: 44; height: 60
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onPositionChanged: mouse => { if (!pressed) return; let i = Math.round((mapToItem(line, mouse.x, 0).x - line.inset) / line.gap); App.set(mark.modelData.key, page.stops[Math.max(0, Math.min(page.stops.length - 1, i))]); }
                }
            }
        }
    }
    Label {
        readonly property int lock: App.value("idle.lock") ?? 0
        readonly property int off: App.value("idle.off") ?? 0
        visible: !lock || off && off < lock
        width: parent.width - 8; x: 4
        wrapMode: Text.Wrap
        color: App.yellow
        font.pixelSize: 12
        text: !lock ? "It never locks by itself: anyone who passes by can use it. It still locks before it sleeps." : "The screen goes dark before it locks. For " + (lock - off) + " min anyone can still wake it and use it."
    }
    Group {
        page: "idle"; name: ""
        Line { title: "Lock now"; first: !App.computer?.battery; Pill { text: "Lock"; onClicked: App.open("lock-now") } }
    }

    // ---- The idle screen, live ----
    // Its files are in quickshell/idle, outside this app, so they are loaded by their full address
    readonly property string studio: "file://" + App.here + "idle/"
    property var live: null
    Component.onCompleted: {
        let made = Qt.createComponent(studio + "Live.qml");
        if (made.status === Component.Ready) live = made.createObject(page); else console.warn(made.errorString());
    }
    Binding { target: page.live; when: page.live !== null; property: "fps"; value: show.item?.fps ?? 30 }
    Binding { target: page.live; when: page.live !== null; property: "running"; value: onStage.visible && onStage.inView && onStage.Window.active }
    FileView { id: choice; property string name: ""; path: App.here + "idle/choice"; printErrors: false; watchChanges: true; onFileChanged: reload(); onLoaded: name = text().trim() }
    Process { id: use; onExited: choice.reload() }
    property string seen: ""            // the one shown large; the one in use unless you click another
    readonly property string shown: seen || choice.name || "Strings"
    readonly property var designs: [["Strings", "Strings"], ["Hairline", "Hairline"], ["Drums", "Drums"], ["In Words", "InWords"], ["Ruler", "Ruler"], ["Orbit", "Orbit"],
        ["Sundial", "Sundial"], ["Silk", "Silk"], ["Eclipse", "Eclipse"], ["First Light", "FirstLight"], ["Breath", "Breath"], ["Contours", "Contours"], ["Pendulum", "Pendulum"],
        ["Aurora", "Aurora"], ["Moonpath", "Moonpath"], ["Star Trails", "StarTrails"], ["Dunes", "Dunes"], ["Slow Cinema", "SlowCinema"], ["Gallery", "Gallery"], ["Nightfall", "Nightfall"]]
    Column {
        width: parent.width
        spacing: 7
        Label { x: 4; text: "Idle screen"; color: App.muted; font { pixelSize: 12; weight: Font.Medium } }
        ClippingRectangle {
            id: onStage
            // Only draws while you can see it
            readonly property bool inView: { let v = page.view; return !v || mapToItem(v.contentItem, 0, 0).y < v.contentY + v.height && v.contentY >= 0; }
            width: parent.width; height: Math.round(width * 9 / 16)
            radius: 16
            color: "black"
            Item {
                // Drawn as on a full screen and made smaller, so thin lines look right
                width: 1366; height: 768
                scale: parent.width / width; transformOrigin: Item.TopLeft
                layer { enabled: true; smooth: true }
                Loader { id: show; anchors.fill: parent; opacity: status === Loader.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 500 } } }
            }
            function start() { if (page.live?.ready && page.shown) show.setSource(page.studio + "designs/" + page.shown + ".qml", { s: page.live.now }); }
            Connections { target: page; function onShownChanged() { onStage.start(); } }
            Connections { target: page.live; function onReadyChanged() { onStage.start(); } }
            Component.onCompleted: start()
            Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 70; gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: "#a0000000" } } }
            Label { anchors { left: parent.left; bottom: parent.bottom; margins: 18 } text: page.designs.find(d => d[1] === page.shown)?.[0] ?? page.shown; color: "white"; font { pixelSize: 15; weight: Font.DemiBold } }
            Row {
                anchors { right: parent.right; bottom: parent.bottom; margins: 14 }
                spacing: 8
                Pill { text: "See it full screen"; color: Qt.alpha(App.bg, 0.7); onClicked: App.run(["env", "IDLE_DESIGN=" + page.shown, "QS_DISABLE_CRASH_HANDLER=1", "qs", "-n", "-p", App.here + "idle/saver.qml"]) }
                Pill { visible: page.shown !== choice.name; strong: true; text: "Use this one"; onClicked: { use.command = [App.here + "idle/use.sh", page.shown]; use.running = true; } }
            }
        }
        Flow {
            width: parent.width
            topPadding: 4
            spacing: 6
            Repeater {
                model: page.designs
                Pill { required property var modelData; text: modelData[0]; strong: page.shown === modelData[1]; icon: choice.name === modelData[1] ? 0xf012c : 0; onClicked: page.seen = modelData[1] }
            }
        }
    }
}
