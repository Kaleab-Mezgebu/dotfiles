import QtQuick
import qs.kit
// A number you can type, scroll or step, for hours, minutes and seconds
Item {
    id: spin
    property int value: 0
    property int most: 59               // -1: no end
    property int step: 1
    property bool two: true             // 07 instead of 7
    property real size: 40
    property int weight: Font.Medium
    property color ink: Kit.strong
    property bool still: false
    property Item next: null            // after two digits you go on there
    property bool arrows: true
    readonly property bool typing: field.activeFocus
    signal picked(int v)
    function begin() { field.forceActiveFocus(); }
    function start(t) { field.forceActiveFocus(); field.text = t; field.textEdited(); }
    function put(v) { if (most >= 0) v = ((v % (most + 1)) + most + 1) % (most + 1); v = Math.max(0, v); if (v !== value) picked(v); }
    function shown(v) { return two ? String(v).padStart(2, "0") : String(v); }
    implicitWidth: Math.max(roll.implicitWidth, size * 0.9); implicitHeight: roll.implicitHeight
    Rectangle { anchors { fill: parent; leftMargin: -8; rightMargin: -8 } radius: 14; color: Qt.alpha(spin.ink, spin.typing ? 0.14 : over.hovered ? 0.07 : 0); Behavior on color { ColorAnimation { duration: 140 } } }
    Rolling { id: roll; anchors.centerIn: parent; visible: !spin.typing; size: spin.size; weight: spin.weight; color: spin.ink; still: spin.still; text: spin.shown(spin.value) }
    TextInput {
        id: field
        anchors.fill: parent; horizontalAlignment: TextInput.AlignHCenter; verticalAlignment: TextInput.AlignVCenter
        opacity: activeFocus ? 1 : 0; activeFocusOnTab: spin.visible
        color: spin.ink; selectionColor: Qt.alpha(Kit.accent, 0.45); selectedTextColor: spin.ink; font { family: "Outfit"; pixelSize: spin.size; weight: spin.weight }
        validator: RegularExpressionValidator { regularExpression: spin.most >= 0 ? /\d{0,2}/ : /\d{0,4}/ }
        onActiveFocusChanged: { if (activeFocus) { text = spin.shown(spin.value); selectAll(); } else Qt.callLater(() => deselect()); }
        onTextEdited: { if (!text) return; let v = +text; if (spin.most >= 0 && v > spin.most) { v = +text.slice(-1); text = String(v); } if (v !== spin.value) spin.picked(v); if (spin.next && spin.most >= 0 && (text.length === 2 || v * 10 > spin.most)) spin.next.begin(); }
        Connections { target: spin; function onValueChanged() { if (field.activeFocus && +field.text !== spin.value) { field.text = spin.shown(spin.value); field.selectAll(); } } }
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) { spin.put(spin.value + (event.key === Qt.Key_Up ? spin.step : -spin.step)); event.accepted = true; }
            else if ([Qt.Key_Escape, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { Kit.rest?.forceActiveFocus(); event.accepted = true; }
            else if ([Qt.Key_Colon, Qt.Key_Period, Qt.Key_Space].includes(event.key) && spin.next) { spin.next.begin(); event.accepted = true; }
        }
    }
    HoverHandler { id: over; cursorShape: Qt.IBeamCursor }
    WheelHandler { acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; property real sum: 0; onWheel: event => { sum += event.angleDelta.y; if (Math.abs(sum) >= 60) { spin.put(spin.value + (sum > 0 ? spin.step : -spin.step)); sum = 0; } } }
    TapHandler { enabled: !spin.typing; onTapped: spin.begin() }
    component Arrow: Item {
        property int dir: 1
        anchors.horizontalCenter: parent.horizontalCenter; width: spin.width + 16; height: 22; opacity: spin.arrows && (over.hovered || own.containsMouse || spin.typing) ? (own.containsMouse ? 1 : 0.65) : 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
        Glyph { anchors.centerIn: parent; code: parent.dir > 0 ? 0xf0143 : 0xf0140; color: spin.ink; font.pixelSize: 20 }
        Tap { id: own; onClicked: spin.put(spin.value + parent.dir * spin.step); onPressAndHold: many.start(); onReleased: many.stop(); onCanceled: many.stop() }
        Timer { id: many; interval: 70; repeat: true; onTriggered: spin.put(spin.value + parent.dir * spin.step) }
    }
    Arrow { dir: 1; anchors.bottom: parent.top; anchors.bottomMargin: -5 }
    Arrow { dir: -1; anchors.top: parent.bottom; anchors.topMargin: -5 }
}
