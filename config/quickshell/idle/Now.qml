import QtQuick
// The time, the colours of the theme and the wallpapers, for every design
QtObject {
    id: state
    property real t: 0                              // seconds since the start
    property real clock: 0                          // seconds since midnight
    property date date: new Date()
    readonly property string time: { let m = Math.floor(clock / 60) % 1440, two = n => (n < 10 ? "0" : "") + n; return two(Math.floor(m / 60)) + ":" + two(m % 60); }
    property color night: "#141414"
    property color accent: "#c0c8ff"
    property color accent2: "#a0e0d0"
    property color ink: "#e4e4ea"
    property string wall: ""
    property var films: []
}
