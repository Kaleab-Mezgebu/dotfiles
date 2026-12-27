import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs
// The list that opens under a Drop. Long lists can be searched by typing.
Item {
    id: menu
    anchors.fill: parent
    readonly property var m: App.menu
    property var last: null             // still shown while it fades
    readonly property var options: last?.options ?? []
    readonly property var shown: find.text ? options.filter(o => find.text.toLowerCase().split(/\s+/).every(w => String(o[1]).toLowerCase().includes(w))) : options
    readonly property bool long: options.length > 12
    property int at: 0
    visible: box.opacity > 0
    onMChanged: {
        if (!m) return;
        last = m;
        find.text = "";
        at = Math.max(0, m.options.findIndex(o => o[0] === m.now));
        let p = m.from.mapToItem(menu, 0, 0);
        box.width = Math.max(m.from.width, long ? 280 : 170);
        box.x = Math.max(8, Math.min(menu.width - box.width - 8, p.x + m.from.width - box.width));
        let high = box.height, below = p.y + m.from.height + 6;
        box.up = below + high > menu.height - 8 && p.y - high - 6 > 8;
        box.place = box.up ? p.y - high - 6 : Math.min(below, menu.height - high - 8);
        list.positionViewAtIndex(at, ListView.Center);
        (long ? find : box).forceActiveFocus();
    }
    function pick(i) { let o = shown[i]; if (o) last.pick(o[0]); App.menu = null; }
    MouseArea { anchors.fill: parent; enabled: menu.m !== null; onPressed: App.menu = null; onWheel: App.menu = null }
    RectangularShadow { anchors.fill: box; radius: box.radius; blur: 28; offset.y: 8; color: Qt.rgba(0, 0, 0, 0.4); opacity: box.opacity }
    Rectangle {
        id: box
        property real place
        property bool up
        y: place + (menu.m ? 0 : up ? 6 : -6)
        height: Math.min(330, list.contentHeight + 12 + (menu.long ? 40 : 0))
        radius: 14
        color: Qt.tint(App.bg, Qt.alpha(App.ink, 0.07))
        border { width: 1; color: Qt.alpha(App.ink, 0.13) }
        opacity: menu.m ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 130 } }
        Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Down) menu.at = Math.min(menu.shown.length - 1, menu.at + 1);
            else if (event.key === Qt.Key_Up) menu.at = Math.max(0, menu.at - 1);
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) menu.pick(menu.at);
            else if (event.key === Qt.Key_Escape) App.menu = null;
            else return;
            event.accepted = true;
        }
        TextInput {
            id: find
            visible: menu.long
            x: 16; y: 6; width: parent.width - 32; height: 34
            verticalAlignment: TextInput.AlignVCenter
            color: App.ink
            selectionColor: Qt.alpha(App.accent, 0.4)
            font { family: "Outfit"; pixelSize: 13 }
            onTextChanged: menu.at = 0
            Label { visible: !find.text; anchors.verticalCenter: parent.verticalCenter; text: "Type to find"; color: App.muted }
        }
        Rectangle { visible: menu.long; y: 41; x: 1; width: parent.width - 2; height: 1; color: App.hairline }
        ListView {
            id: list
            anchors { fill: parent; margins: 6; topMargin: menu.long ? 46 : 6 }
            clip: true
            model: menu.shown
            boundsBehavior: Flickable.StopAtBounds
            currentIndex: menu.at
            highlightMoveDuration: 80
            delegate: Rectangle {
                id: line
                required property var modelData
                required property int index
                readonly property bool now: menu.last?.now === modelData[0]
                width: list.width; height: 32; radius: 9
                color: menu.at === index ? Qt.alpha(App.ink, 0.1) : "transparent"
                IconImage { id: pic; visible: !!line.modelData[2]; x: 9; source: App.icon(line.modelData[2] ?? ""); implicitSize: 18; anchors.verticalCenter: parent.verticalCenter }
                Label { x: pic.visible ? 36 : 11; width: parent.width - x - 30; text: line.modelData[1]; anchors.verticalCenter: parent.verticalCenter; color: line.now ? App.accent : App.ink; font.weight: line.now ? Font.DemiBold : Font.Normal }
                Glyph { visible: line.now; anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter } code: 0xf012c; color: App.accent; font.pixelSize: 14 }
                Tap { onPositionChanged: menu.at = line.index; onClicked: menu.pick(line.index) }
            }
            Label { anchors.centerIn: parent; visible: !menu.shown.length; text: "Nothing like that"; color: App.muted }
        }
    }
}
