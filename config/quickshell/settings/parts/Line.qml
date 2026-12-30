import QtQuick
import qs
import "../catalog.js" as Catalog
// One setting: its name, and whatever changes it. Tab reaches it; the arrow keys and Space change it.
FocusScope {
    id: line
    property var s: null                // from catalog.js; or give a title and put something inside
    property string title: s?.title ?? ""
    property string detail: s?.detail ?? ""
    default property alias extra: own.data
    property bool first: false          // no line above it
    readonly property string key: s?.key ?? ""
    readonly property string kind: s?.kind ?? ""
    readonly property var value: key ? App.value(key) : undefined
    readonly property bool changed: key !== "" && kind !== "app" && App.changed(key)
    readonly property bool usable: [].concat(s?.when ?? []).every(k => !!App.value(k))
    readonly property bool on: s?.on ? s.on.includes(value) : !!value
    readonly property var control: loader.item
    function flip() { App.set(key, s.on ? (on ? s.off : s.on.includes(App.first(key)) ? App.first(key) : s.on[0]) : !on); }

    width: parent?.width ?? 0
    height: Math.max(line.kind === "layout" ? 86 : 52, words.implicitHeight + 22)
    enabled: usable
    activeFocusOnTab: ["slider", "switch", "choice", "menu", "app"].includes(kind)
    Keys.onPressed: event => {
        let by = { [Qt.Key_Left]: -1, [Qt.Key_Right]: 1 }[event.key], go = [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key);
        if (by && control?.nudge) control.nudge(by);
        else if ((go || by) && kind === "switch") flip();
        else if (go && control?.open) control.open();
        else if (event.key === Qt.Key_Backspace && changed) App.reset(key);
        else return;
        event.accepted = true;
    }
    onActiveFocusChanged: if (activeFocus) App.wantedItem(line)
    Connections {
        target: App
        function onTouched(key) { if (key === line.key) flash.restart(); }
        function onWantedChanged() { if (App.wanted && (App.wanted === line.key || App.wanted === line.title)) { App.wantedItem(line); flash.restart(); App.wanted = ""; } }
    }

    Rectangle { visible: !line.first; x: 16; width: parent.width - 32; height: 1; color: App.hairline }
    Rectangle {
        id: light
        anchors { fill: parent; margins: 4 }
        radius: 12
        color: Qt.alpha(App.accent, 0.16)
        opacity: 0
        SequentialAnimation {
            id: flash
            PauseAnimation { duration: 180 }
            NumberAnimation { target: light; property: "opacity"; to: 1; duration: 240 }
            PauseAnimation { duration: 500 }
            NumberAnimation { target: light; property: "opacity"; to: 0; duration: 700; easing.type: Easing.InOutQuad }
        }
    }
    Rectangle { anchors { fill: parent; margins: 4 } radius: 12; color: "transparent"; border { width: 1.5; color: Qt.alpha(App.accent, 0.7) } visible: line.activeFocus && line.kind !== "" }

    HoverHandler { id: hover }
    Item {
        anchors.fill: parent
        opacity: line.usable ? 1 : 0.38
        Behavior on opacity { NumberAnimation { duration: 160 } }
        Column {
            id: words
            anchors { left: parent.left; leftMargin: 18; right: side.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 1
            Row {
                spacing: 6
                Label { text: line.title; width: Math.min(implicitWidth, words.width - 26); font.weight: Font.Medium }
                // Changed: a dot, and a way back when you point at it
                Item {
                    width: 18; height: 18
                    anchors.verticalCenter: parent.verticalCenter
                    visible: line.changed
                    Rectangle { anchors.centerIn: parent; width: 5; height: 5; radius: 3; color: App.accent; opacity: hover.hovered ? 0 : 1 }
                    Glyph { anchors.centerIn: parent; code: 0xf054d; font.pixelSize: 14; color: backTap.containsMouse ? App.accent : App.muted; opacity: hover.hovered ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 120 } } }
                    Tap { id: backTap; onClicked: App.reset(line.key) }
                }
            }
            Label { visible: text !== ""; width: words.width; text: line.detail; color: App.muted; font.pixelSize: 12; wrapMode: Text.Wrap; maximumLineCount: 2 }
        }
        Row {
            id: side
            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            spacing: 12
            Loader {
                id: loader
                anchors.verticalCenter: parent.verticalCenter
                sourceComponent: ({ slider: slider, "switch": toggle, choice: choice, menu: list, layout: layout, app: app, link: link })[line.kind] ?? null
            }
            Row { id: own; spacing: 8; anchors.verticalCenter: parent.verticalCenter }
        }
    }

    Component {
        id: slider
        Row {
            spacing: 14
            function nudge(n) { bar.nudge(n); }
            readonly property alias held: bar.held
            Slide {
                id: bar
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(120, Math.min(220, line.width * 0.32))
                from: line.s.min; to: line.s.max; step: line.s.step; back: !!line.s.back
                value: line.value ?? line.s.min
                home: App.first(line.key)
                key: line.key
                onMoved: v => App.set(line.key, v)
            }
            Label { anchors.verticalCenter: parent.verticalCenter; width: 74; horizontalAlignment: Text.AlignRight; text: line.value === undefined ? "" : line.s.say(line.value); color: App.muted; font { pixelSize: 12; features: { "tnum": 1 } } }
        }
    }
    Component { id: toggle; Toggle { on: line.on; onToggled: line.flip() } }
    Component { id: choice; Choice { options: line.s.options; value: line.value; onPicked: v => App.set(line.key, v) } }
    Component {
        id: list
        Drop {
            Component.onCompleted: if (line.s.source) App.ask(line.s.source)
            options: line.s.source ? (App.facts[line.s.source] ?? []).map(n => [n, App.pretty(n)]) : line.s.options.map(o => typeof o === "string" ? [o, o] : o)
            value: line.value
            none: String(line.value ?? "")
            onPicked: v => App.set(line.key, v)
        }
    }
    Component { id: link; Pill { text: line.s.button; onClicked: App.open(line.s.run) } }
    Component {
        id: app
        Drop {
            readonly property var fact: App.facts.apps?.[line.s.app]
            options: (fact?.all ?? []).map(a => [a.id, a.name, a.icon])
            value: fact?.now
            none: !App.facts.apps ? "" : options.length ? "Choose" : "None installed"
            enabled: options.length > 0
            onPicked: v => App.chooseApp(line.s.app, v)
        }
    }
    // Three small drawings of how windows are arranged
    Component {
        id: layout
        Row {
            spacing: 8
            function nudge(n) { let o = line.s.options, i = o.findIndex(x => x[0] === line.value) + n; if (o[i]) App.set(line.key, o[i][0]); }
            Repeater {
                model: line.s.options
                Column {
                    id: one
                    required property var modelData
                    readonly property bool now: modelData[0] === line.value
                    spacing: 4
                    topPadding: 6; bottomPadding: 6
                    Rectangle {
                        width: 74; height: 44; radius: 9
                        color: Qt.alpha(App.ink, tap.containsMouse ? 0.1 : 0.05)
                        border { width: 1.5; color: one.now ? App.accent : "transparent" }
                        Behavior on border.color { ColorAnimation { duration: 160 } }
                        Repeater {
                            model: ({ dwindle: [[0, 0, .5, 1], [.5, 0, .5, .5], [.5, .5, .25, .5], [.75, .5, .25, .5]], master: [[0, 0, .6, 1], [.6, 0, .4, .333], [.6, .333, .4, .333], [.6, .666, .4, .334]], scrolling: [[-.18, 0, .32, 1], [.14, 0, .72, 1], [.86, 0, .32, 1]] })[one.modelData[0]]
                            Item {
                                id: tile
                                required property var modelData
                                required property int index
                                readonly property real l: Math.max(0, modelData[0])
                                readonly property real r: Math.min(1, modelData[0] + modelData[2])
                                x: 7 + l * 60; y: 7 + modelData[1] * 30; width: (r - l) * 60; height: modelData[3] * 30
                                Rectangle { anchors { fill: parent; margins: 1 } radius: 2; color: one.now ? App.accent : App.ink; opacity: tile.index === (one.modelData[0] === "scrolling" ? 1 : 0) ? 0.9 : 0.35 }
                            }
                        }
                        Tap { id: tap; onClicked: App.set(line.key, one.modelData[0]) }
                    }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: one.modelData[1]; font.pixelSize: 12; color: one.now ? App.ink : App.muted }
                }
            }
        }
    }
}
