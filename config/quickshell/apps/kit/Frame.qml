import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import qs.kit

// The window every small app lives in: a name, pages, a place to move it by, and a way out.
Scope {
    id: frame
    property string app                 // its file name, for example "calculator"
    property string name
    property int wide: 860
    property int high: 600
    property size least: Qt.size(480, 420)
    property var pages: []
    property int page: 0
    property color pen: Kit.ink         // writing in the top row
    property bool bare: false           // the content also lies under the top row
    property int lift: 0                // messages sit this much higher
    property alias head: extra.data     // buttons at the top right
    property alias stage: stage
    readonly property alias window: window
    default property alias content: body.data
    property var keys: []               // [[key, what it does], ...] for this moment, shown with ?
    property var closing: null          // something to finish first
    signal called(string what)          // opened with something: a file, a page
    signal key(var event)

    function close() {
        if (leave.running) return;
        if (closing) closing();
        stage.forceActiveFocus(); stage.focus = false;      // Quickshell crashes on leaving while a text field has the focus
        window.visible = false; leave.start();
    }
    function focus() { stage.forceActiveFocus(); }
    Timer { id: leave; interval: 500; onTriggered: Qt.quit() }
    IpcHandler {
        target: "app"
        function open(what: string): void { if (what) frame.called(what); Kit.run(["hyprctl", "dispatch", 'hl.dsp.focus({ window = "class:^desktop-' + frame.app + '$" })']); }
        function close(): void { frame.close(); }
    }
    Component.onCompleted: { Kit.rest = stage; let w = Quickshell.env("APP_OPEN"); if (w) Qt.callLater(() => frame.called(w)); }

    FloatingWindow {
        id: window
        title: frame.name || frame.app[0].toUpperCase() + frame.app.slice(1)
        implicitWidth: frame.wide; implicitHeight: frame.high
        minimumSize: frame.least
        color: "transparent"
        onVisibleChanged: if (!visible) frame.close()

        Rectangle {
            id: stage
            anchors.fill: parent
            radius: 18
            color: Qt.alpha(Kit.panel, 0.97)
            focus: true
            Keys.onPressed: event => {
                if (Kit.help) { Kit.help = false; if (![Qt.Key_Tab, Qt.Key_Q, Qt.Key_W].includes(event.key)) { event.accepted = true; return; } }
                if (event.key === Qt.Key_F1 || event.text === "?") { Kit.help = true; event.accepted = true; return; }
                frame.key(event);
                if (event.accepted) return;
                let ctrl = event.modifiers & Qt.ControlModifier;
                if (event.key === Qt.Key_Escape || ctrl && (event.key === Qt.Key_Q || event.key === Qt.Key_W)) frame.close();
                else if (ctrl && event.key === Qt.Key_Z) Kit.undo();
                else if (ctrl && event.key === Qt.Key_Tab && frame.pages.length) frame.page = (frame.page + 1) % frame.pages.length;
                else if (ctrl && event.key >= Qt.Key_1 && event.key < Qt.Key_1 + frame.pages.length) frame.page = event.key - Qt.Key_1;
                else return;
                event.accepted = true;
            }
            Item { id: body; anchors { fill: parent; topMargin: frame.bare ? 0 : 58 } }
            Item {
                width: parent.width; height: 58
                MouseArea { anchors.fill: parent; onPressed: { stage.forceActiveFocus(); window.startSystemMove(); } }
                Label { x: 24; anchors.verticalCenter: parent.verticalCenter; text: frame.name; color: frame.pen; font { pixelSize: 18; weight: Font.DemiBold } }
                Tabs { visible: frame.pages.length > 0; anchors.centerIn: parent; names: frame.pages; at: frame.page; ink: frame.pen; onPicked: i => { frame.page = i; stage.forceActiveFocus(); } }
                Row {
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    spacing: 4
                    Row { id: extra; spacing: 4 }
                    Pill { visible: frame.keys.length > 0; quiet: true; icon: 0xf02d6; ink: frame.pen; hint: "Keys, F1"; onClicked: { stage.forceActiveFocus(); Kit.help = !Kit.help; } }
                    Pill { quiet: true; icon: 0xf0156; ink: frame.pen; hint: "Close, Escape"; onClicked: frame.close() }
                }
            }
            // ---- All the keys ----
            Rectangle {
                z: 80; anchors.fill: parent; radius: stage.radius; color: Qt.alpha(Kit.bg, 0.72)
                opacity: Kit.help ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: 140 } }
                MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: Kit.help = false; onWheel: wheel => wheel.accepted = true }
                Rectangle {
                    id: card
                    anchors.centerIn: parent
                    // In a low window the list goes on in a second column
                    readonly property var all: frame.keys.concat([["Ctrl  Z", "Undo"], [frame.keys.some(k => k[0] === "Tab") ? "Shift  Tab" : "Tab", "To the next button"], ["Escape", "Back, or close"]])
                    readonly property int most: Math.max(4, Math.floor((stage.height - 120) / 30))
                    readonly property int columns: Math.min(2, Math.ceil(all.length / most))
                    readonly property int each: Math.ceil(all.length / columns)
                    readonly property real room: Math.min(330, (stage.width - 80) / columns)
                    width: columns * room + 44; height: Math.min(stage.height - 24, each * 30 + 68); radius: 18
                    color: Qt.tint(Kit.bg, Qt.alpha(Kit.ink, 0.13)); border { width: 1; color: Qt.alpha(Kit.ink, 0.13) }
                    Label { x: 24; y: 17; text: "Keys"; color: Kit.strong; font { pixelSize: 18; weight: Font.DemiBold } }
                    Repeater {
                        model: Kit.help || parent.visible ? card.all : []
                        Item {
                            required property var modelData
                            required property int index
                            x: 24 + Math.floor(index / card.each) * card.room; y: 52 + index % card.each * 30; width: card.room - 12; height: 30
                            Label { width: Math.min(130, parent.width * 0.42); anchors.verticalCenter: parent.verticalCenter; text: parent.modelData[0]; color: Kit.strong; font { pixelSize: 13; weight: Font.DemiBold } }
                            Label { x: Math.min(136, parent.width * 0.44); width: parent.width - x; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData[1]; color: Kit.muted; font.pixelSize: 13 }
                        }
                    }
                }
            }
            // What the button under the pointer does: below it, or above it at the bottom of the window
            Rectangle {
                id: tip
                z: 90; visible: opacity > 0; opacity: Kit.tip ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 120 } }
                property rect at: Qt.rect(0, 0, 0, 0)
                Connections { target: Kit; function onTipChanged() { let t = Kit.tip; if (!t) return; says.text = t.text; let p = t.of.mapToItem(stage, 0, 0); tip.at = Qt.rect(p.x, p.y, t.of.width, t.of.height); } }
                x: Math.max(8, Math.min(stage.width - width - 8, at.x + (at.width - width) / 2))
                y: at.y + at.height + 6 + height > stage.height - 4 ? at.y - height - 6 : at.y + at.height + 6
                width: says.implicitWidth + 20; height: 28; radius: 9
                color: Qt.tint(Kit.bg, Qt.alpha(Kit.ink, 0.17)); border { width: 1; color: Qt.alpha(Kit.ink, 0.12) }
                Label { id: says; anchors.centerIn: parent; color: Kit.strong; font.pixelSize: 13 }
            }
            Rectangle {
                z: 50
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Kit.message ? 18 + frame.lift : 6 }
                width: words.width + 32; height: 38; radius: 19
                color: Qt.tint(Kit.bg, Qt.alpha(Kit.ink, 0.14))
                border { width: 1; color: Qt.alpha(Kit.ink, 0.13) }
                opacity: Kit.message ? 1 : 0; visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 160 } }
                Behavior on anchors.bottomMargin { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                Row {
                    id: words
                    anchors.centerIn: parent; spacing: 14
                    Label { id: word; anchors.verticalCenter: parent.verticalCenter; font.weight: Font.Medium; property string kept; text: Kit.message || kept; onTextChanged: if (Kit.message) kept = Kit.message }
                    Label { visible: Kit.back !== null; anchors.verticalCenter: parent.verticalCenter; text: "Undo"; color: Kit.accent; font.weight: Font.DemiBold; Tap { anchors.margins: -8; onClicked: Kit.undo() } }
                }
            }
        }
    }
}
