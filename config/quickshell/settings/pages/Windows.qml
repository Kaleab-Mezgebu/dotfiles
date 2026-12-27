import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs
import "../parts"
// A piece of your desktop in its real size. Drag a gap, a corner or the edge.
Column {
    id: page
    width: parent?.width ?? 0
    spacing: 18
    readonly property real gap: num("general.gaps_in")
    readonly property real edge: num("general.gaps_out")
    readonly property real corner: num("decoration.rounding")
    readonly property real border: num("general.border_size")
    readonly property bool blur: !!(App.compare ? App.first("decoration.blur.enabled") : App.value("decoration.blur.enabled"))
    function num(key) { return (App.compare ? App.first(key) : App.value(key)) ?? 0; }

    ClippingRectangle {
        id: desk
        width: parent.width; height: 236
        radius: 16
        color: App.bg
        readonly property real split: Math.round(width * 0.56)
        readonly property real middle: 112

        Image { id: sharp; anchors.fill: parent; source: App.wallpaper ? "file://" + App.wallpaper : ""; sourceSize.width: 1100; fillMode: Image.PreserveAspectCrop; asynchronous: true; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 300 } } }

        component Win: Item {
            id: win
            property bool active: false
            property string words
            readonly property real solid: page.num(active ? "decoration.active_opacity" : "decoration.inactive_opacity")
            readonly property real dark: active ? 0 : page.num("decoration.dim_strength")
            RectangularShadow { visible: page.num("decoration.shadow.enabled"); anchors.fill: parent; radius: page.corner; blur: 8; color: Qt.rgba(0, 0, 0, 0.55) }
            ClippingRectangle {
                anchors.fill: parent
                radius: page.corner
                color: "transparent"
                // What shows through: the same wallpaper, softened
                Image {
                    visible: win.solid < 1
                    x: -win.x; y: -win.y; width: desk.width; height: desk.height
                    source: sharp.source; sourceSize.width: 1100; fillMode: Image.PreserveAspectCrop
                    layer { enabled: page.blur && win.solid < 1; effect: MultiEffect { blurEnabled: true; blurMax: 32; blur: Math.min(1, page.num("decoration.blur.size") / 9); autoPaddingEnabled: false } }
                }
                Rectangle { anchors.fill: parent; color: App.bg; opacity: win.solid }
                Column {
                    x: 20; y: 18; spacing: 9
                    opacity: 0.25 + 0.75 * win.solid
                    Label { text: win.words; font { pixelSize: 12; weight: Font.DemiBold } color: win.active ? App.accent : App.muted }
                    Repeater { model: [0.62, 0.86, 0.5, 0.74, 0.4, 0.68]; Rectangle { required property real modelData; width: (win.width - 40) * modelData; height: 6; radius: 3; color: Qt.alpha(App.ink, win.active ? 0.2 : 0.12) } }
                }
                Rectangle { anchors.fill: parent; color: "black"; opacity: win.dark }
            }
            Rectangle { anchors.fill: parent; radius: page.corner; color: "transparent"; border { width: page.border; color: win.active ? App.accent : Qt.alpha(App.ink, 0.25) } visible: page.border > 0 }
        }
        Win { active: true; words: "The window you use"; x: page.edge; y: page.edge; width: desk.split - page.gap - x; height: desk.height + 40 }
        Win { words: "Another window"; x: desk.split + page.gap; y: page.edge; width: desk.width - page.edge - x; height: desk.middle - page.gap - y }
        Win { words: "Another window"; x: desk.split + page.gap; y: desk.middle + page.gap; width: desk.width - page.edge - x; height: desk.height + 40 - y }

        // Handles: they show themselves when the pointer comes near
        component Handle: Rectangle {
            property bool near: false
            width: 6; height: 34; radius: 3
            color: App.accent
            border { width: 1.5; color: App.bg }
            opacity: near ? 1 : 0
            scale: near ? 1 : 0.6
            Behavior on opacity { NumberAnimation { duration: 140 } }
            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
        }
        Handle { near: grab.what === "gap"; x: desk.split - 3; y: 160 }
        Handle { near: grab.what === "edge"; width: 34; height: 6; x: desk.split / 2 - 17; y: Math.max(1, page.edge / 2 - 3) }
        Rectangle { readonly property bool near: grab.what === "corner"; width: 13; height: 13; radius: 7; color: App.accent; border { width: 2; color: App.bg } opacity: near ? 1 : 0; scale: near ? 1 : 0.5; x: desk.split - page.gap - page.corner * 0.6 - 9 - 6; y: page.edge + page.corner * 0.6 + 9 - 6
            Behavior on opacity { NumberAnimation { duration: 140 } } Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } } }
        MouseArea {
            id: grab
            property string what: ""
            property real start
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: what === "gap" ? Qt.SplitHCursor : what === "edge" ? Qt.SplitVCursor : what === "corner" ? Qt.SizeBDiagCursor : Qt.ArrowCursor
            function look(x, y) {
                let cx = desk.split - page.gap - page.corner * 0.6 - 9, cy = page.edge + page.corner * 0.6 + 9;
                if (Math.abs(x - cx) < 16 && Math.abs(y - cy) < 16) return "corner";
                if (y < Math.max(9, page.edge + 5)) return "edge";
                if (Math.abs(x - desk.split) < page.gap + 9) return "gap";
                return "";
            }
            function clamp(v, max) { return Math.max(0, Math.min(max, Math.round(v))); }
            // It follows your hand from where it is, without a jump
            onPressed: mouse => {
                what = look(mouse.x, mouse.y);
                start = what === "gap" ? page.gap - Math.abs(mouse.x - desk.split) : what === "edge" ? page.edge - mouse.y : page.corner - ((desk.split - mouse.x) + mouse.y) / 1.2;
            }
            onPositionChanged: mouse => {
                if (!pressed) { what = look(mouse.x, mouse.y); return; }
                if (what === "gap") App.set("general.gaps_in", clamp(start + Math.abs(mouse.x - desk.split), 20));
                else if (what === "edge") App.set("general.gaps_out", clamp(start + mouse.y, 40));
                else if (what === "corner") App.set("decoration.rounding", clamp(start + ((desk.split - mouse.x) + mouse.y) / 1.2, 24));
            }
            onReleased: mouse => what = containsMouse ? look(mouse.x, mouse.y) : ""
            onExited: if (!pressed) what = ""
        }
        Rectangle {
            anchors { right: parent.right; bottom: parent.bottom; margins: 12 }
            width: hint.implicitWidth + 22; height: 26; radius: 13
            color: Qt.tint(App.bg, Qt.alpha(App.ink, 0.12))
            Label { id: hint; anchors.centerIn: parent; font { pixelSize: 11; weight: Font.Medium } text: App.compare ? "Before" : grab.what === "gap" ? page.gap * 2 + " px between windows" : grab.what === "edge" ? page.edge + " px around the edge" : grab.what === "corner" ? (page.corner ? page.corner + " px corners" : "Square corners") : "Real size. Drag a gap or a corner" }
        }
    }
    Group { page: "windows"; name: "Space" }
    Group { page: "windows"; name: "Shape" }
    Group { page: "windows"; name: "Glass" }
    Group { page: "windows"; name: "Arranging" }
}
