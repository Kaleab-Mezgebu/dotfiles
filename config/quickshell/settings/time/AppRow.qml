import QtQuick
import Quickshell.Widgets
import qs
import "../parts"
// One app: its time today; open it for the last two weeks, a limit, and the way back to its window
Item {
    id: row
    property var app
    property real most: 1
    property color tone
    property var count
    property var host
    readonly property var about: count.about(app.app)
    readonly property color bright: tone
    readonly property bool open: host.open === app.app
    readonly property string key: "limit " + app.app
    readonly property int limit: App.value(key) ?? 0        // minutes
    readonly property real spare: app.limit ? app.limit - app.time : 0
    readonly property bool can: !host.example && !["desktop", "desktop-settings"].includes(app.app)
    width: parent?.width ?? 0
    height: 46 + (open ? inside.height : 0)
    clip: true
    Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    HoverHandler { onHoveredChanged: { if (hovered) row.host.over = row.app.app; else if (row.host.over === row.app.app) row.host.over = ""; } }
    onOpenChanged: if (open) late.restart()
    Timer { id: late; interval: 280; onTriggered: App.wantedItem(row) }

    Rectangle { anchors { fill: parent; leftMargin: 6; rightMargin: 6 } radius: 11; color: Qt.alpha(App.ink, row.open ? 0.045 : tap.containsMouse ? 0.05 : 0); Behavior on color { ColorAnimation { duration: 160 } } }
    Item {
        width: parent.width; height: 46
        Rectangle { x: 16; width: 4; height: 20; radius: 2; color: row.bright; anchors.verticalCenter: parent.verticalCenter }
        IconImage { x: 30; implicitSize: 22; source: row.about[1]; anchors.verticalCenter: parent.verticalCenter }
        Label { x: 62; width: bar.x - x - 12; text: row.about[0]; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
        Item {
            id: bar
            x: parent.width * 0.36; width: parent.width * 0.42; height: 6
            anchors.verticalCenter: parent.verticalCenter
            // With a limit the bar is the way to it, with the limit at a small mark
            readonly property real full: Math.max(row.most, row.app.limit ?? 0)
            Rectangle { width: Math.max(6, parent.width * row.app.time / bar.full); height: 6; radius: 3; color: row.bright; opacity: 0.85; Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } } }
            Rectangle { visible: !!row.app.limit; x: parent.width * (row.app.limit ?? 0) / bar.full - 1; y: -4; width: 2; height: 14; radius: 1; color: row.spare > 0 ? Qt.alpha(App.ink, 0.6) : App.yellow }
        }
        Label {
            anchors { right: parent.right; rightMargin: 40; verticalCenter: parent.verticalCenter }
            text: row.count.brief(row.app.time)
            font { pixelSize: 13; weight: Font.Medium }
        }
        Glyph { anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } code: 0xf0140; color: App.muted; font.pixelSize: 15; rotation: row.open ? 180 : 0; opacity: tap.containsMouse || row.open ? 1 : 0.4; Behavior on rotation { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } } }
        Tap { id: tap; onClicked: row.host.open = row.open ? "" : row.app.app }
    }
    Loader {
        id: inside
        y: 46; width: parent.width
        active: row.open || row.height > 47
        sourceComponent: Column {
            width: row.width
            topPadding: 4; bottomPadding: 16
            spacing: 16
            Row {
                x: 30; width: parent.width - 60; height: 74
                spacing: 24
                Item {
                    id: past
                    width: parent.width - side.width - 24; height: 74
                    readonly property var list: row.app.recent ?? []
                    readonly property real peak: Math.max(600, ...list)
                    property int over: -1
                    Repeater {
                        model: past.list
                        Item {
                            id: one
                            required property real modelData
                            required property int index
                            readonly property real wide: past.width / Math.max(1, past.list.length)
                            x: index * wide; width: wide; height: 54
                            Rectangle { anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter } width: Math.min(16, one.wide - 4); height: one.modelData ? Math.max(3, 52 * one.modelData / past.peak) : 2; radius: Math.min(4, height / 2); color: one.modelData ? row.bright : App.ink; opacity: !one.modelData ? 0.15 : past.over === one.index ? 1 : one.index === past.list.length - 1 ? 0.95 : 0.45; Behavior on opacity { NumberAnimation { duration: 120 } } }
                            HoverHandler { onHoveredChanged: past.over = hovered ? one.index : past.over === one.index ? -1 : past.over }
                        }
                    }
                    Label { y: 60; width: parent.width; color: App.muted; font { pixelSize: 12; features: { "tnum": 1 } }
                        text: past.over < 0 ? "The last two weeks" : row.host.names(row.host.plus((row.host.weekly && row.host.week?.length ? row.host.week[row.host.week.length - 1].day : row.host.day.day), past.over - past.list.length + 1)) + ", " + row.count.spoken(past.list[past.over]) }
                }
                Column {
                    id: side
                    width: 150
                    spacing: 1
                    y: 4
                    Label { text: "Opened " + (row.app.times === 1 ? "once" : row.app.times + " times"); font.pixelSize: 12 }
                    Label { text: "Longest " + row.count.spoken(row.app.longest); font.pixelSize: 12; color: App.muted }
                }
            }
            Row {
                visible: row.can
                x: 30; width: parent.width - 60; height: 28
                spacing: 14
                readonly property var stops: [15, 30, 45, 60, 90, 120, 180, 240, 300, 360, 480, 0]
                id: cap
                Label { anchors.verticalCenter: parent.verticalCenter; text: "Enough for a day"; font.pixelSize: 12; font.weight: Font.Medium }
                Slide {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(250, parent.width - 360)
                    from: 0; to: cap.stops.length - 1; step: 1; key: row.key
                    value: { let i = cap.stops.indexOf(row.limit); return i < 0 ? cap.stops.length - 1 : i; }
                    onMoved: v => App.set(row.key, cap.stops[Math.round(v)] || undefined)
                }
                Label { anchors.verticalCenter: parent.verticalCenter; width: 190; font.pixelSize: 12; color: row.limit && row.spare <= 0 && !row.host.weekly ? App.yellow : App.muted
                    text: !row.limit ? "No limit" : row.count.spoken(row.limit * 60) + (row.host.today && !row.host.weekly ? row.spare > 0 ? ", " + row.count.spoken(row.spare) + " left" : ", reached" : "") }
            }
            Row {
                visible: !row.host.example
                x: 26
                spacing: 8
                Pill { visible: row.can; icon: 0xf03cc; text: "Go to it"; onClicked: row.host.visit(row.app.app) }
                Pill { visible: row.limit > 0 && row.spare <= 0 && row.host.today && !row.host.weekly; text: "15 more minutes"; onClicked: row.count.ask({ do: "more", app: row.app.app, minutes: 15 }, () => row.host.load()) }
                Pill { quiet: true; text: "Leave it out"; onClicked: { row.host.open = ""; App.set("skip " + row.app.app, true); App.say(row.about[0] + " is left out. Ctrl Z brings it back"); } }
            }
        }
    }
}
