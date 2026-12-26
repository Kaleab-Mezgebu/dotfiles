import QtQuick
// The time as a sentence, which lights up word by word through the minute
Item {
    id: root
    property var s
    readonly property real u: height / 768
    readonly property var small: ["twelve", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
        "thirteen", "fourteen", "a quarter", "sixteen", "seventeen", "eighteen", "nineteen", "twenty"]
    function number(n) { return n <= 20 ? small[n] : "twenty-" + small[n - 20]; }
    readonly property int h: Math.floor(s.clock / 3600) % 24
    readonly property int m: Math.floor(s.clock / 60) % 60
    readonly property var lines: {
        let next = small[(h + 1) % 12], hour = small[h % 12], unit = n => n === 15 ? "" : n === 1 ? " minute" : n % 5 ? " minutes" : "";
        if (m === 0) return h === 0 ? ["It is", "midnight"] : h === 12 ? ["It is", "midday"] : ["It is", hour, "o’clock"];
        if (m === 30) return ["It is", "half past", hour];
        return m < 30 ? ["It is", number(m) + unit(m), "past " + hour] : ["It is", number(60 - m) + unit(60 - m), "to " + next];
    }
    Rectangle { anchors.fill: parent; color: Qt.darker(root.s.night, 2.6) }
    Column {
        id: words
        anchors { left: parent.left; leftMargin: root.width * 0.13; verticalCenter: parent.verticalCenter }
        spacing: -10 * root.u
        readonly property real done: (root.s.clock % 60) / 60 * root.lines.length
        Repeater {
            model: root.lines
            Item {
                id: line
                required property string modelData
                required property int index
                readonly property real part: Math.max(0, Math.min(1, words.done - index))
                width: dim.width; height: dim.height
                Text {
                    id: dim
                    text: line.modelData
                    color: root.s.ink; opacity: 0.2
                    font { family: "Outfit"; weight: Font.ExtraLight; pixelSize: 104 * root.u; letterSpacing: -1.5 * root.u }
                }
                Item {
                    width: line.width * line.part; height: line.height
                    clip: true
                    Text { text: dim.text; font: dim.font; color: line.part < 1 ? root.s.accent : root.s.ink
                        Behavior on color { ColorAnimation { duration: 1200 } } }
                }
            }
        }
    }
}
