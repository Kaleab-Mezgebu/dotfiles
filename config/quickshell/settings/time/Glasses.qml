import QtQuick
import Quickshell.Widgets
import qs
import "../parts"
// A row of glasses. It only pours; the page decides what is in them.
// A group is { key, name, icon, time, words, tip, parts: [{ tone, time }], limit, strong }
Item {
    id: glasses
    property var groups: []
    property int places: groups.length  // how many glasses stand there, also empty ones
    property bool exact: false          // the replay pours by itself
    property string now: ""             // and this one is being filled
    property bool names: true
    property bool small: false
    property string over: ""            // the one that is pointed at, here or in the list
    property bool hands: true           // it can be pointed at
    signal picked(var group)
    signal pointed(string key)
    readonly property real most: {      // what a full glass is; a limit that isn't far away fits in as well
        let most = Math.max(180, ...groups.map(g => g.full ?? g.time));
        return Math.max(most, ...groups.map(g => g.limit && g.limit < most * 2 ? g.limit : 0)) / 0.9;
    }
    readonly property real slot: width / Math.max(1, places)
    readonly property real rim: Math.min(small ? 31 : 41, slot * 0.33)
    readonly property real mouth: 46    // room above, for what is poured
    readonly property real foot: height - (small ? 58 : 68)
    readonly property bool known: groups.some(g => g.key === over)
    property bool fresh: true           // the first time they are filled one after the other
    Timer { id: settled; interval: 1600; running: glasses.groups.length > 0 && glasses.visible; onTriggered: glasses.fresh = false }
    function empty() { for (let i = 0; i < all.count; i++) all.itemAt(i).empty(); fresh = true; settled.restart(); }

    Repeater {
        id: all
        model: glasses.places
        Item {
            id: glass
            required property int index
            readonly property var group: glasses.groups[index] ?? null
            readonly property real goal: group && group.time > 0 ? Math.max(0.035, Math.min(1, group.time / glasses.most)) : 0
            readonly property bool here: !!group && glasses.over === group.key
            property real level: 0
            property real sway: 0
            property real flow: 0
            x: index * glasses.slot; width: glasses.slot; height: glasses.height

            function empty() { filling.stop(); level = 0; sway = 0; flow = 0; pour(); }
            function swirl(much) { if (much > sway) { sway = much; calm.restart(); } }
            function pour() {
                if (glasses.exact) { filling.stop(); level = goal; return; }
                filling.stop();             // also one on its way to an older goal
                if (Math.abs(goal - level) < 0.0005) { level = goal; if (flow) flow = 0; return; }
                rise.duration = 350 + 1250 * Math.abs(goal - level);
                filling.start();
            }
            onGoalChanged: pour()
            Component.onCompleted: pour()
            onHereChanged: if (here) swirl(0.8)
            Connections { target: glasses; function onExactChanged() { if (!glasses.exact) glass.flow = 0; glass.pour(); } }
            // While the day is replayed, it flows into the one that was used
            Binding { target: glass; property: "flow"; when: glasses.exact; value: glass.group && glasses.now === glass.group.key ? 1 : 0; restoreMode: Binding.RestoreNone }
            SequentialAnimation {
                id: filling
                PauseAnimation { duration: glasses.fresh ? 130 + glass.index * (glasses.small ? 80 : 130) : 0 }
                NumberAnimation { target: glass; property: "flow"; to: glass.goal > glass.level + 0.02 ? 1 : 0; duration: 160 }
                NumberAnimation { id: rise; target: glass; property: "level"; to: glass.goal; easing.type: Easing.InOutSine }
                ScriptAction { script: glass.swirl(Math.min(0.7, rise.duration / 1400)) }
                NumberAnimation { target: glass; property: "flow"; to: 0; duration: 240 }
                ScriptAction { script: if (Math.abs(glass.goal - glass.level) > 0.002) Qt.callLater(glass.pour) }
            }
            NumberAnimation { id: calm; target: glass; property: "sway"; to: 0; duration: 2400; easing.type: Easing.OutQuad }
            FrameAnimation { running: glass.visible && (glass.sway > 0.004 || glass.flow > 0.004); onTriggered: look.time = (look.time + Math.min(0.05, frameTime)) % 1000 }

            ShaderEffect {
                id: look
                readonly property var parts: glass.group?.parts ?? []
                function end(n) { let sum = parts.reduce((s, p) => s + p.time, 0), up = 0; for (let i = 0; i <= n && i < parts.length; i++) up += parts[i].time; return n >= parts.length - 1 || !sum ? 1 : up / sum; }
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(glasses.slot, glasses.rim * 4); height: glasses.foot + 24
                fragmentShader: "glass.frag.qsb"
                property real time: glass.index * 1.7
                property size res: Qt.size(width, height)
                property color bg: App.bg
                property color ink: App.ink
                property color c0: parts[0]?.tone ?? App.accent
                property color c1: parts[1]?.tone ?? c0
                property color c2: parts[2]?.tone ?? c1
                property color c3: parts[3]?.tone ?? c2
                property color c4: parts[4]?.tone ?? c3
                Behavior on c0 { ColorAnimation { duration: 320 } }
                property vector4d tops: Qt.vector4d(end(0), end(1), end(2), end(3))
                property vector4d shape: Qt.vector4d(glasses.mouth, glasses.foot, glasses.rim, glasses.rim * 0.8)
                property real dim: glasses.known && !glass.here ? 0.66 : 0
                Behavior on dim { NumberAnimation { duration: 160 } }
                property vector4d state: Qt.vector4d(glass.level, glass.sway, glass.flow, dim)
                readonly property real limit: glass.group?.limit ? glass.group.limit / glasses.most : -1
                property vector4d mark: Qt.vector4d(limit > 1 ? -1 : limit, limit > 0 && glass.group.time >= glass.group.limit ? 1 : 0, App.light ? 1 : 0, 0)
            }
            Column {
                y: glasses.foot + (glasses.small ? 13 : 14)
                width: parent.width
                spacing: glasses.small ? 0 : 2
                opacity: glass.group ? glasses.known && !glass.here ? 0.4 : 1 : 0
                Behavior on opacity { NumberAnimation { duration: 160 } }
                Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: glass.group?.words ?? ""; color: App.strong; font { pixelSize: glasses.small ? 15 : 21; weight: glasses.small ? Font.Normal : Font.Light; features: { "tnum": 1 } } }
                Row {
                    visible: glasses.names
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    Image { visible: !!glass.group?.icon; width: 15; height: 15; sourceSize: Qt.size(22, 22); mipmap: true; source: glass.group?.icon ?? ""; anchors.verticalCenter: parent.verticalCenter }       // the same drawing as in the list: the smallest size has another one
                    Label { width: Math.min(implicitWidth, glasses.slot - 34); text: glass.group?.name ?? ""; color: glass.group?.strong ? App.accent : App.muted; font { pixelSize: glasses.small ? 12 : 13; weight: glass.group?.strong ? Font.DemiBold : Font.Medium } }
                }
            }
            MouseArea {
                anchors { fill: parent; topMargin: glasses.mouth - 14 }
                enabled: glasses.hands && !!glass.group
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: glasses.pointed(containsMouse ? glass.group.key : "")
                onClicked: glasses.picked(glass.group)
            }
        }
    }
    // More about the one you point at
    Rectangle {
        id: tip
        readonly property int at: glasses.hands ? glasses.groups.findIndex(g => g.key === glasses.over && g.tip) : -1
        property string kept: ""
        property real middle: 0
        onAtChanged: if (at >= 0) { kept = Qt.binding(() => glasses.groups[tip.at]?.tip ?? ""); middle = (at + 0.5) * glasses.slot; } else kept = String(kept)
        opacity: at >= 0 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        x: Math.max(12, Math.min(glasses.width - width - 12, middle - width / 2))
        y: 13
        width: Math.min(glasses.width - 24, said.implicitWidth + 26); height: 26; radius: 13
        color: Qt.tint(App.bg, Qt.alpha(App.ink, 0.14))
        border { width: 1; color: Qt.alpha(App.ink, 0.14) }
        Label { id: said; anchors.centerIn: parent; width: Math.min(implicitWidth, glasses.width - 50); text: tip.kept; font { pixelSize: 12; weight: Font.Medium; features: { "tnum": 1 } } }
    }
}
