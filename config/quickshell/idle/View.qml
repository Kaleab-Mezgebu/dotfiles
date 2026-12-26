import QtQuick
// The gallery: all designs live, or one of them full screen
Item {
    id: view
    required property var s
    property int open: -1               // the design shown full screen
    property int at: 0                  // the marked one
    property string used: ""            // the one in use now
    signal leave()
    signal use(string file)
    readonly property real u: Math.min(height / 768, width / 1366)
    readonly property var list: [
        ["Hairline", "Hairline"], ["Drums", "Drums"], ["In Words", "InWords"], ["Ruler", "Ruler"], ["Orbit", "Orbit"],
        ["Sundial", "Sundial"], ["Silk", "Silk"], ["Eclipse", "Eclipse"], ["First Light", "FirstLight"], ["Breath", "Breath"],
        ["Contours", "Contours"], ["Strings", "Strings"], ["Pendulum", "Pendulum"], ["Aurora", "Aurora"], ["Moonpath", "Moonpath"],
        ["Star Trails", "StarTrails"], ["Dunes", "Dunes"], ["Slow Cinema", "SlowCinema"], ["Gallery", "Gallery"], ["Nightfall", "Nightfall"]]
    focus: true
    Keys.onPressed: event => {
        let step = { [Qt.Key_Left]: -1, [Qt.Key_Right]: 1, [Qt.Key_Up]: -5, [Qt.Key_Down]: 5 }[event.key];
        if (step) {
            if (open >= 0 && Math.abs(step) === 5) step /= 5;
            at = (at + step + 20) % 20;
            if (open >= 0) open = at;
        } else if (event.key === Qt.Key_Escape) { if (open >= 0) open = -1; else leave(); }
        else if (event.key === Qt.Key_Space || (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && open < 0) open = at;
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) use(list[open][1]);
        else return;
        event.accepted = true;
    }
    Rectangle { anchors.fill: parent; color: "#050506" }
    component Words: Text { color: "white"; font { family: "Outfit"; pixelSize: 13 * view.u; letterSpacing: 0.3 * view.u } }

    Grid {
        id: grid
        visible: view.open < 0
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 26 * view.u }
        columns: 5
        columnSpacing: 14 * view.u; rowSpacing: 10 * view.u
        readonly property real cell: Math.min((view.width - 60 * view.u - 4 * columnSpacing) / 5, (view.height - 90 * view.u - 3 * rowSpacing) / 4 * 1.5)
        Repeater {
            model: view.list
            Column {
                id: card
                required property var modelData
                required property int index
                readonly property bool marked: index === view.at
                spacing: 5 * view.u
                Item {
                    width: grid.cell; height: grid.cell * 9 / 16
                    Item {
                        // Drawn as if on a bigger screen and then made smaller, so thin lines and small text look right
                        width: parent.width * 2; height: parent.height * 2
                        scale: 0.5; transformOrigin: Item.TopLeft
                        layer { enabled: true; smooth: true }
                        clip: true
                        Loader { anchors.fill: parent; active: view.open < 0; Component.onCompleted: setSource("designs/" + card.modelData[1] + ".qml", { s: view.s }) }
                    }
                    Rectangle {
                        anchors { fill: parent; margins: -3 }
                        color: "transparent"; radius: 3
                        border { width: 2; color: card.marked ? view.s.accent : "transparent" }
                    }
                    MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: view.at = card.index; onClicked: view.open = card.index }
                }
                Words { text: (card.index + 1) + "   " + card.modelData[0] + (view.used === card.modelData[1] ? "   ·  in use" : ""); opacity: card.marked ? 1 : 0.6 }
            }
        }
    }
    Words {
        visible: view.open < 0
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 14 * view.u }
        text: "Click one to see it full screen      Esc closes"; opacity: 0.45
    }
    Item {
        id: full
        anchors.fill: parent
        visible: view.open >= 0
        Loader { id: big; anchors.fill: parent }
        Rectangle {
            id: hint
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 22 * view.u }
            width: words.width + 36 * view.u; height: 34 * view.u; radius: height / 2
            color: "#cc101012"
            Words {
                id: words; anchors.centerIn: parent
                text: view.open < 0 ? "" : (view.open + 1) + "   " + view.list[view.open][0]
                    + (view.used === view.list[view.open][1] ? "      In use      Esc  back" : "      ←  →  more      Enter  use it      Esc  back")
            }
            SequentialAnimation { id: hintFade
                PropertyAction { target: hint; property: "opacity"; value: 1 }
                PauseAnimation { duration: 4500 }
                NumberAnimation { target: hint; property: "opacity"; to: 0; duration: 900 } }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.BlankCursor; onClicked: view.open = -1 }
    }
    readonly property int fps: open >= 0 && big.item && big.item.fps ? big.item.fps : 30
    onUsedChanged: if (open >= 0) hintFade.restart()
    onOpenChanged: {
        if (open < 0) { big.source = ""; return; }
        big.setSource("designs/" + list[open][1] + ".qml", { s: view.s });
        hintFade.restart();
    }
}
