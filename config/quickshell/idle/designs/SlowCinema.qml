import QtQuick
// Your own wallpapers as a slow film
Item {
    id: root
    property var s
    readonly property real u: height / 768
    readonly property real each: 16         // seconds
    readonly property real fade: 3
    readonly property int n: Math.floor(s.t / each)
    readonly property real into: s.t - n * each
    readonly property real bar: Math.max(0, (height - width / 2.39) / 2)
    Rectangle { anchors.fill: parent; color: "black" }
    Item {
        y: root.bar; width: root.width; height: root.height - 2 * root.bar
        clip: true
        Repeater {
            model: 2
            Image {
                id: shot
                required property int index
                // Each of the two shows every second picture; it changes while it cannot be seen
                readonly property int mine: root.n + ((root.n + index) % 2 ? 1 : 0)
                readonly property real age: root.s.t - mine * root.each + root.fade
                readonly property var film: root.s.films[mine % root.s.films.length]
                readonly property real way: mine % 2 ? 1 : -1
                z: age < root.fade ? 1 : 0
                width: parent.width; height: parent.height
                source: film ? "file://" + film.path : ""
                sourceSize { width: root.width * 1.1 }
                fillMode: Image.PreserveAspectCrop
                asynchronous: true; cache: false; smooth: true
                opacity: status === Image.Ready ? Math.max(0, Math.min(1, age / root.fade)) : 0
                scale: 1.02 + 0.004 * age
                transform: Translate { x: shot.way * (shot.age - 9.5) * 0.8 * root.u }
            }
        }
        Rectangle { z: 2; anchors.fill: parent; color: "black"; opacity: 0.12 }
    }
    component Line: Text {
        color: "white"; opacity: 0.5
        anchors { bottom: parent.bottom; bottomMargin: Math.max(18 * root.u, (root.bar - height) / 2) }
        font { family: "Outfit"; weight: Font.Light; pixelSize: 15 * root.u; letterSpacing: 1.2 * root.u; features: { "tnum": 1 } }
    }
    Line {
        anchors { left: parent.left; leftMargin: 48 * root.u }
        text: root.s.films.length ? root.s.films[root.n % root.s.films.length].title : ""
        opacity: 0.5 * Math.min(1, root.into / 2, (root.each - root.into) / 1.5)
    }
    Line { anchors { right: parent.right; rightMargin: 48 * root.u } text: root.s.time }
}
