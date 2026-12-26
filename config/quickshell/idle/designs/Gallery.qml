import QtQuick
import QtQuick.Effects
import ".."
// One picture on a dark wall, under a quiet lamp
Item {
    id: root
    property var s
    readonly property real u: height / 768
    readonly property real each: 20
    readonly property int n: Math.floor(s.t / each)
    readonly property real into: s.t - n * each
    readonly property real light: Math.max(0, Math.min(1, into / 2.5, (each - into) / 2))       // the lamp dims between pictures
    readonly property var film: s.films.length ? s.films[n % s.films.length] : null
    Rectangle { anchors.fill: parent; color: Qt.darker(root.s.night, 3) }
    Rectangle {                     // the light on the wall
        width: 1150 * root.u; height: 900 * root.u
        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: -70 * root.u }
        color: "transparent"
        opacity: 0.35 + 0.65 * root.light
        Light2D { anchors.fill: parent; tone: Qt.lighter(root.s.night, 1.9) }
    }
    Rectangle {
        id: frame
        width: 640 * root.u; height: 360 * root.u
        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: -30 * root.u }
        color: "black"
        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "black"; shadowOpacity: 0.75; shadowBlur: 1; blurMax: 48; shadowVerticalOffset: 16 * root.u }
        Item {
            anchors.fill: parent; clip: true
            Image {
                anchors.fill: parent
                source: root.film ? "file://" + root.film.path : ""
                sourceSize { width: frame.width * 1.2 }
                fillMode: Image.PreserveAspectCrop
                asynchronous: true; cache: false
                scale: 1.10 - 0.004 * root.into
                opacity: status === Image.Ready ? root.light : 0
            }
        }
        Rectangle { anchors.fill: parent; color: "transparent"; border { width: 1; color: Qt.alpha(root.s.ink, 0.10) } }
    }
    Column {
        anchors { left: frame.left; top: frame.bottom; topMargin: 26 * root.u }
        spacing: 3 * root.u
        opacity: 0.25 + 0.75 * root.light
        Text { text: root.film?.title ?? ""; color: root.s.ink; opacity: 0.85; font { family: "Outfit"; weight: Font.Normal; pixelSize: 16 * root.u; letterSpacing: 0.4 * root.u } }
        Text { text: Qt.formatDate(root.s.date, "d MMMM yyyy"); color: root.s.ink; opacity: 0.45; font { family: "Outfit"; weight: Font.Light; pixelSize: 13 * root.u; letterSpacing: 0.4 * root.u } }
    }
    Text {
        anchors { right: frame.right; top: frame.bottom; topMargin: 25 * root.u }
        text: root.s.time; color: root.s.ink; opacity: 0.6
        font { family: "Outfit"; weight: Font.Light; pixelSize: 17 * root.u; letterSpacing: 1.5 * root.u; features: { "tnum": 1 } }
    }
}
