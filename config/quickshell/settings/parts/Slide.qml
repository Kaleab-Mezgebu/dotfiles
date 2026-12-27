import QtQuick
import qs
// A slider. The little tick is where it was before you changed it, and it holds on to it for a moment.
Item {
    id: slide
    property real from: 0
    property real to: 1
    property real step: 0.01
    property real value: 0
    property var home: undefined        // the original value
    property bool back: false           // the high end is at the left
    readonly property bool held: area.pressed
    property string key: "one"
    onHeldChanged: App.holding = held ? key : ""
    Component.onDestruction: if (held) App.holding = ""
    signal moved(real v)
    signal released()
    implicitWidth: 200; implicitHeight: 28
    readonly property real knob: 16
    function place(v) { let p = Math.max(0, Math.min(1, (v - from) / (to - from))); return back ? 1 - p : p; }
    function nudge(n) { moved(Math.max(from, Math.min(to, value + n * step * (back ? -1 : 1)))); }
    readonly property real spot: place(value)

    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width; height: 4; radius: 2
        color: Qt.alpha(App.ink, 0.13)
        Rectangle { width: dot.x + slide.knob / 2; height: 4; radius: 2; color: App.accent }
    }
    Rectangle {
        visible: slide.home !== undefined && Math.abs(slide.value - slide.home) > slide.step / 2
        x: slide.knob / 2 + slide.place(slide.home ?? 0) * (slide.width - slide.knob) - 1
        anchors.verticalCenter: parent.verticalCenter
        width: 2; height: 10; radius: 1
        color: Qt.alpha(App.ink, 0.4)
    }
    Rectangle {
        id: dot
        x: slide.spot * (slide.width - width)
        anchors.verticalCenter: parent.verticalCenter
        width: slide.knob; height: width; radius: width / 2
        scale: area.pressed ? 1.3 : area.containsMouse ? 1.12 : 1
        color: App.accent
        border { width: 3; color: Qt.tint(App.bg, Qt.alpha(App.ink, 0.05)) }
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
        Behavior on x { enabled: !area.pressed; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    }
    MouseArea {
        id: area
        anchors { fill: parent; margins: -4 }
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        function go(x) {
            let p = Math.max(0, Math.min(1, (x - 4 - slide.knob / 2) / (slide.width - slide.knob)));
            if (slide.back) p = 1 - p;
            let v = slide.from + Math.round(p * (slide.to - slide.from) / slide.step) * slide.step;
            if (slide.home !== undefined && Math.abs(slide.place(v) - slide.place(slide.home)) * slide.width < 5) v = slide.home;
            if (Math.abs(v - slide.value) > 1e-6) slide.moved(v);
        }
        onPressed: mouse => go(mouse.x)
        onPositionChanged: mouse => { if (pressed) go(mouse.x); }
        onReleased: slide.released()
        onCanceled: slide.released()
    }
}
