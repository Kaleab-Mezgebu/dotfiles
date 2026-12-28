import QtQuick
import qs
import "../parts"
// Every day is a moon: full for ten hours at the screen. One month, or the whole year.
Column {
    id: moons
    property var count
    property var days
    property string now
    signal picked(string date)
    readonly property real full: 36000
    property bool year: false
    readonly property string today: days?.today ?? ""
    readonly property string first: Object.keys(days?.days ?? {}).sort()[0] ?? today
    property string month: ""           // "2026-12"; "" is the one of the day above
    readonly property string shown: month || (now || today).slice(0, 7)
    readonly property int thisYear: Number(shown.slice(0, 4))
    property string over: ""
    visible: !!days
    width: parent?.width ?? 0
    spacing: 7
    onNowChanged: month = ""
    function step(n) { let y = thisYear, m = Number(shown.slice(5)) + n; if (year) { y += n; m -= n; } if (m < 1) { m = 12; y--; } if (m > 12) { m = 1; y++; } month = y + "-" + String(m).padStart(2, "0"); }
    function monthName(m, style) { return Qt.locale().standaloneMonthName(m - 1, style); }
    function average(month) { let l = Object.keys(days?.days ?? {}).filter(d => d.startsWith(month) && days.days[d] > 60).map(d => days.days[d]); return l.length ? l.reduce((a, b) => a + b, 0) / l.length : 0; }

    Item {
        width: parent.width; height: 30
        Row {
            x: -4
            Pill { quiet: true; icon: 0xf0141; opacity: enabled ? 1 : 0.3; enabled: moons.year ? moons.thisYear > Number(moons.first.slice(0, 4)) : moons.shown > moons.first.slice(0, 7); onClicked: moons.step(-1) }
            Label { anchors.verticalCenter: parent.verticalCenter; text: moons.year ? String(moons.thisYear) : moons.shown ? moons.monthName(Number(moons.shown.slice(5)), Locale.LongFormat) + (moons.shown.slice(0, 4) === moons.today.slice(0, 4) ? "" : " " + moons.shown.slice(0, 4)) : ""; font { pixelSize: 14; weight: Font.DemiBold } }
            Pill { quiet: true; icon: 0xf0142; visible: moons.year ? moons.thisYear < Number(moons.today.slice(0, 4)) : moons.shown < moons.today.slice(0, 7); onClicked: moons.step(1) }
        }
        Choice { anchors.right: parent.right; options: [[false, "Month"], [true, "Year"]]; value: moons.year; onPicked: v => moons.year = v }
    }
    Card {
        id: card
        width: parent.width; height: rows.height + 58
        Behavior on height { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
        clip: true
        readonly property real inset: moons.year ? 56 : 18
        readonly property real gap: (width - inset - 18) / 31
        Column {
            id: rows
            x: card.inset; y: 16
            Repeater {
                model: moons.year ? 12 : 1
                Item {
                    id: line
                    required property int index
                    readonly property int m: moons.year ? index + 1 : Number(moons.shown.slice(5))
                    readonly property string name: moons.thisYear + "-" + String(m).padStart(2, "0")
                    width: 31 * card.gap; height: moons.year ? 25 : 44
                    Label { visible: moons.year; x: -40; width: 32; anchors.verticalCenter: parent.verticalCenter; text: moons.monthName(line.m, Locale.ShortFormat); color: App.muted; font.pixelSize: 12 }
                    Repeater {
                        model: line.m ? new Date(moons.thisYear, line.m, 0).getDate() : 0
                        Item {
                            id: one
                            required property int index
                            readonly property string date: line.name + "-" + String(index + 1).padStart(2, "0")
                            readonly property real time: moons.days?.days[date] ?? 0
                            readonly property bool future: date > moons.today
                            readonly property bool here: date === moons.now
                            x: index * card.gap; width: card.gap; height: line.height
                            Moon { anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: moons.year ? 4 : 4 } width: Math.min(moons.year ? 16 : 18, card.gap - 3); height: width; full: Math.min(1, one.time / moons.full); lit: one.here || moons.over === one.date; opacity: one.future ? 0.3 : 1; scale: moons.over === one.date ? 1.18 : 1; Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } } }
                            Label { visible: !moons.year; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom } text: one.index + 1; color: one.here ? App.accent : App.muted; opacity: one.future ? 0.4 : new Date(one.date + "T12:00").getDay() % 6 ? 0.75 : 1; font { pixelSize: 12; weight: one.here ? Font.Bold : Font.Normal; features: { "tnum": 1 } } }
                            Tap { enabled: !one.future; onContainsMouseChanged: moons.over = containsMouse ? one.date : moons.over === one.date ? "" : moons.over; onClicked: moons.picked(one.date) }
                        }
                    }
                }
            }
        }
        Label {
            anchors { left: parent.left; leftMargin: 20; bottom: parent.bottom; bottomMargin: 13 }
            color: App.muted
            font { pixelSize: 12; features: { "tnum": 1 } }
            readonly property real mean: moons.average(moons.year ? moons.thisYear + "-" : moons.shown)
            text: moons.over ? Qt.locale().toString(new Date(moons.over + "T12:00"), "dddd d MMMM") + ", " + (moons.days.days[moons.over] ? moons.count.spoken(moons.days.days[moons.over]) : "nothing") : "A full moon is ten hours or more" + (mean ? ". A day has " + moons.count.spoken(mean) + " on average" : "")
        }
    }
}
