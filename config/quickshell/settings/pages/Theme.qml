import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs
import "../parts"
Column {
    id: page
    width: parent?.width ?? 0
    spacing: 18
    property var library: []
    property string waiting: ""         // the wallpaper being put on
    // The closest in colour come first; the one in use is left out
    readonly property var near: {
        let now = library.find(i => i.path === App.wallpaper || i.thumb === App.wallpaper);
        if (!now) return library.slice(0, 14);
        let far = i => { let d = Math.abs((i.hue ?? 0) - (now.hue ?? 0)); return Math.min(d, 360 - d) + (i.category === now.category ? 0 : 40); };
        return library.filter(i => i !== now).sort((a, b) => far(a) - far(b)).slice(0, 14);
    }
    function use(path) {
        if (change.running) return;
        waiting = path;
        change.command = path ? ["python3", App.home + "/.config/theme/theme.py", "apply", path] : ["python3", App.home + "/.config/theme/theme.py", "random"];
        change.running = true;
    }
    Process { id: change; onExited: code => { page.waiting = ""; if (code) App.say("Couldn't change the theme"); } }
    FileView {
        path: (Quickshell.env("XDG_CACHE_HOME") || App.home + "/.cache") + "/theme-switcher/library.json"
        printErrors: false
        onLoaded: page.library = App.parse(text()).items ?? []
    }

    ClippingRectangle {
        id: hero
        width: parent.width; height: 236; radius: 16
        color: App.bg
        // The old picture stays until the new one is ready, then melts away
        Image { id: below; anchors.fill: parent; fillMode: Image.PreserveAspectCrop; sourceSize.width: 1100; asynchronous: true }
        Image {
            id: above
            anchors.fill: parent
            source: App.wallpaper ? "file://" + App.wallpaper : ""
            sourceSize.width: 1100; fillMode: Image.PreserveAspectCrop
            asynchronous: true
            onSourceChanged: opacity = 0
            onStatusChanged: if (status === Image.Ready) melt.restart()
            NumberAnimation { id: melt; target: above; property: "opacity"; to: 1; duration: 500; easing.type: Easing.OutCubic; onFinished: below.source = above.source }
        }
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 130
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(App.bg, 0) }
                GradientStop { position: 1; color: Qt.alpha(App.bg, 0.92) }
            }
        }
        Column {
            anchors { left: parent.left; bottom: parent.bottom; margins: 20; bottomMargin: 18 }
            spacing: 10
            Label { text: App.pretty(App.wallpaperName).replace(/ [a-z]/g, l => l.toUpperCase()); color: App.strong; font { pixelSize: 19; weight: Font.DemiBold } }
            Row {
                spacing: 6
                Repeater {
                    model: ["accent", "accent2", "red", "yellow", "green", "cyan", "blue", "magenta"]
                    Rectangle { required property string modelData; width: 18; height: 18; radius: 9; color: App.colors?.[modelData] ?? "transparent"; Behavior on color { ColorAnimation { duration: 320 } } }
                }
            }
        }
        Row {
            anchors { right: parent.right; bottom: parent.bottom; margins: 16 }
            spacing: 8
            Pill { text: "Surprise me"; icon: 0xf049f; color: Qt.alpha(App.bg, 0.7); enabled: !change.running; onClicked: page.use("") }
            Pill { text: "All themes"; strong: true; onClicked: App.open("theme-switcher") }
        }
    }
    Column {
        width: parent.width
        spacing: 7
        visible: page.near.length > 0
        Label { x: 4; text: "Close to this one"; color: App.muted; font { pixelSize: 12; weight: Font.Medium } }
        ListView {
            id: strip
            width: parent.width; height: 74
            orientation: ListView.Horizontal
            spacing: 8
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: page.near
            delegate: ClippingRectangle {
                id: card
                required property var modelData
                width: 118; height: 74; radius: 11
                color: modelData.colors?.bg ?? App.surface
                border { width: 2; color: page.waiting === modelData.path ? App.accent : "transparent" }
                Image { anchors.fill: parent; source: "file://" + card.modelData.thumb; sourceSize.height: 160; fillMode: Image.PreserveAspectCrop; asynchronous: true; scale: tap.containsMouse ? 1.07 : 1; opacity: status === Image.Ready ? 1 : 0; Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } } Behavior on opacity { NumberAnimation { duration: 240 } } }
                Rectangle { x: 8; y: parent.height - 16; width: 8; height: 8; radius: 4; color: card.modelData.colors?.accent ?? "white" }
                Tap { id: tap; onClicked: page.use(card.modelData.path) }
            }
            WheelHandler { onWheel: event => { let to = strip.contentX - (event.angleDelta.y || event.angleDelta.x); strip.contentX = Math.max(0, Math.min(strip.contentWidth - strip.width, to)); } }
            Behavior on contentX { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        }
    }
    Group { page: "theme"; name: "Every day" }
    Group { page: "theme"; name: "Size" }
}
