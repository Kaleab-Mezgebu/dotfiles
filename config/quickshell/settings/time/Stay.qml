import QtQuick
import Quickshell.Widgets
import qs
import "../parts"
// Stay with one thing: until the time is up, every other app loses its colour
Card {
    id: stay
    property var count
    property var day
    signal changed()
    readonly property var now: day?.stay ?? null
    property string app: ""
    property int minutes: 25
    readonly property var choices: (day?.apps ?? []).filter(a => !["desktop", "desktop-settings"].includes(a.app)).map(a => a.app)
    readonly property string pick: app && choices.includes(app) ? app : choices[0] ?? ""
    visible: choices.length > 0 || !!now
    width: parent?.width ?? 0; height: now ? 86 : 74
    Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    property real spare: 0
    Timer { interval: 1000; repeat: true; triggeredOnStart: true; running: !!stay.now && stay.Window.active; onTriggered: { stay.spare = Math.max(0, stay.now.to - Date.now() / 1000); if (!stay.spare) stay.changed(); } }
    clip: true

    Column {
        anchors { left: parent.left; leftMargin: 18; right: own.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
        spacing: 2
        Label { width: parent.width; text: stay.now ? "Staying with " + stay.now.name : "Stay with one thing"; font.weight: Font.Medium }
        Label { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 2; color: App.muted; font.pixelSize: 12; text: stay.now ? "Until " + stay.count.clock(stay.now.to) + ". Anything else goes grey" : "Everything else slowly loses its colour. Nothing is blocked" }
    }
    Row {
        id: own
        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
        spacing: 8
        Drop { visible: !stay.now; options: stay.choices.map(a => [a, stay.count.about(a)[0], ""]); value: stay.pick; onPicked: v => stay.app = v }
        Choice { visible: !stay.now; options: [[25, "25"], [50, "50"], [90, "90 min"]]; value: stay.minutes; onPicked: v => stay.minutes = v }
        Pill { visible: !stay.now; strong: true; text: "Start"; onClicked: stay.count.ask({ do: "stay", app: stay.pick, name: stay.count.about(stay.pick)[0], minutes: stay.minutes }, () => { stay.changed(); App.say("Only " + stay.count.about(stay.pick)[0] + " keeps its colour"); }) }
        Label { visible: !!stay.now; anchors.verticalCenter: parent.verticalCenter; text: Math.floor(stay.spare / 60) + ":" + String(Math.floor(stay.spare % 60)).padStart(2, "0"); color: App.strong; font { pixelSize: 24; weight: Font.Light; features: { "tnum": 1 } } }
        Pill { visible: !!stay.now; text: "Stop"; onClicked: stay.count.ask({ do: "leave" }, () => stay.changed()) }
    }
    Rectangle {
        visible: !!stay.now
        anchors { left: parent.left; bottom: parent.bottom; leftMargin: 18; bottomMargin: 10 }
        width: (parent.width - 36) * (stay.now ? 1 - stay.spare / Math.max(1, stay.now.to - stay.now.from) : 0); height: 2; radius: 1
        color: App.accent
        Behavior on width { NumberAnimation { duration: 1000 } }
    }
}
