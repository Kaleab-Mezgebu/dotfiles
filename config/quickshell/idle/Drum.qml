import QtQuick
// One digit on a turning drum: value 3.5 is half way between 3 and 4
Item {
    id: drum
    property real value
    property int count: 10          // how many digits are on it
    property color ink
    property real size
    property int weight: Font.ExtraLight
    width: size * 0.62; height: size
    Repeater {
        model: 5
        Text {
            required property int index
            readonly property real place: Math.floor(drum.value) + index - 2
            readonly property real away: place - drum.value      // 0 is in the middle
            anchors.horizontalCenter: parent.horizontalCenter
            y: drum.height / 2 - height / 2 + away * drum.size * 0.98
            text: ((place % drum.count) + drum.count) % drum.count
            color: drum.ink
            opacity: Math.pow(Math.max(0, 1 - Math.abs(away) / 1.55), 2.6)
            font { family: "Outfit"; weight: drum.weight; pixelSize: drum.size; features: { "tnum": 1 } }
        }
    }
}
