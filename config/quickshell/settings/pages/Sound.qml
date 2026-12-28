import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs
import "../parts"
Column {
    id: page
    width: parent?.width ?? 0
    spacing: 18
    readonly property var nodes: Pipewire.nodes?.values ?? []
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var mic: Pipewire.defaultAudioSource
    readonly property var sinks: nodes.filter(n => n.isSink && !n.isStream && n.audio)
    readonly property var mics: nodes.filter(n => !n.isSink && !n.isStream && n.audio)
    readonly property var streams: nodes.filter(n => n.isStream && n.audio && n.isSink)
    PwObjectTracker { objects: page.sinks.concat(page.mics, page.streams) }
    function called(n) { return n?.description || n?.nickname || n?.name || ""; }
    function sort(n) { let t = (called(n) + " " + (n?.name ?? "")).toLowerCase(); if (n && !n.isSink) return 0xf036c; return /head(phone|set)|bluez|airpod|buds/.test(t) ? 0xf02cb : /hdmi|displayport/.test(t) ? 0xf0379 : /usb/.test(t) ? 0xf0553 : 0xf04c3; }

    component Volume: Row {
        id: volume
        property var node
        property bool input: false
        readonly property bool quiet: node?.audio?.muted ?? true
        spacing: 12
        function nudge(n) { bar.nudge(n * 5); }
        Pill { quiet: true; icon: volume.input ? (volume.quiet ? 0xf036d : 0xf036c) : volume.quiet ? 0xf0581 : 0xf057e; anchors.verticalCenter: parent.verticalCenter; onClicked: if (volume.node?.audio) volume.node.audio.muted = !volume.node.audio.muted }
        Slide { id: bar; width: 200; opacity: volume.quiet ? 0.45 : 1; value: volume.node?.audio?.volume ?? 0; anchors.verticalCenter: parent.verticalCenter; onMoved: v => { if (!volume.node?.audio) return; volume.node.audio.muted = false; volume.node.audio.volume = v; } }
        Label { width: 40; horizontalAlignment: Text.AlignRight; text: volume.quiet ? "Off" : Math.round(bar.value * 100) + "%"; color: App.muted; font { pixelSize: 12; features: { "tnum": 1 } } anchors.verticalCenter: parent.verticalCenter }
    }
    component Choose: Column {
        id: choose
        property var list: []
        property var now
        signal picked(var n)
        width: parent?.width ?? 0
        Repeater {
            model: choose.list
            Item {
                id: one
                required property var modelData
                readonly property bool on: choose.now === modelData
                width: choose.width; height: 44
                Rectangle { anchors { fill: parent; margins: 4; topMargin: 1; bottomMargin: 1 } radius: 12; color: one.on ? Qt.alpha(App.accent, 0.13) : Qt.alpha(App.ink, tap.containsMouse ? 0.06 : 0); Behavior on color { ColorAnimation { duration: 160 } } }
                Glyph { x: 18; code: page.sort(one.modelData); color: one.on ? App.accent : App.muted; anchors.verticalCenter: parent.verticalCenter }
                Label { x: 48; width: parent.width - 90; text: page.called(one.modelData); font.weight: one.on ? Font.DemiBold : Font.Normal; anchors.verticalCenter: parent.verticalCenter }
                Glyph { visible: one.on; anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter } code: 0xf012c; color: App.accent }
                Tap { id: tap; onClicked: choose.picked(one.modelData) }
            }
        }
        Item { width: 1; height: 4 }
    }

    Group {
        title: "Output"
        Line { first: true; title: "Volume"; visible: !!page.sink; Volume { node: page.sink } }
        Choose { list: page.sinks; now: page.sink; onPicked: n => Pipewire.preferredDefaultAudioSink = n }
        Line { visible: !page.sinks.length; first: true; title: "Nothing to play sound on"; detail: "Plug something in, or connect it with Bluetooth" }
    }
    Group {
        title: "Microphone"
        Line { first: true; title: "Volume"; visible: !!page.mic; Volume { node: page.mic; input: true } }
        // Speak, and see if it hears you
        Item {
            visible: !!page.mic
            width: parent.width; height: 40
            PwNodePeakMonitor { id: hears; node: page.mic; enabled: page.visible && !!page.mic && !(page.mic?.audio?.muted ?? true) }
            Row {
                id: bars
                anchors { left: parent.left; leftMargin: 18; right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                spacing: 4
                readonly property int many: 48
                readonly property real level: Math.min(1, Math.sqrt(hears.peak || 0) * 1.15)
                property real shown: 0
                Behavior on shown { NumberAnimation { duration: 120 } }
                onLevelChanged: shown = level
                Repeater {
                    model: bars.many
                    Rectangle { required property int index; readonly property bool lit: bars.shown * bars.many > index + 0.4; width: (bars.width - (bars.many - 1) * bars.spacing) / bars.many; height: 12; radius: 2; color: lit ? (index > bars.many * 0.9 ? App.red : App.accent) : Qt.alpha(App.ink, 0.1); Behavior on color { ColorAnimation { duration: 120 } } }
                }
            }
        }
        Choose { list: page.mics; now: page.mic; onPicked: n => Pipewire.preferredDefaultAudioSource = n }
        Line { visible: !page.mics.length; first: true; title: "No microphone" }
    }
    Group {
        title: "Volume of each app"
        Repeater {
            model: page.streams
            Line {
                required property var modelData
                required property int index
                first: index === 0
                title: modelData.properties?.["application.name"] || page.called(modelData)
                detail: { let t = modelData.properties?.["media.name"] ?? ""; return t === title || /^(audio-src|playback|audiostream|audio stream.*)$/i.test(t) ? "" : t; }
                Volume { node: modelData }
            }
        }
        Line { visible: !page.streams.length; first: true; title: "Nothing is playing"; detail: "Apps show up here while they make sound" }
    }
}
