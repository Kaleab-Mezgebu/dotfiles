//@ pragma AppId desktop-clock
import Quickshell
import QtQuick
import qs.kit
import "clock"

// Clock: the world with its daylight, alarms you set with the sun, a candle for a timer, and a stopwatch.
ShellRoot {
    Frame {
        id: win
        app: "clock"; name: "Clock"
        wide: 880; high: 610; least: Qt.size(680, 480)
        pages: ["World", "Alarm", "Timer", "Stopwatch"]
        bare: page === 1
        pen: page === 1 ? "white" : Kit.ink
        onCalled: what => { let i = pages.findIndex(p => p.toLowerCase() === what.toLowerCase()); if (i >= 0) page = i; }
        keys: (view.item?.keys ?? []).concat([["Ctrl  1  2  3  4", "To another page"]])
        head: Pill { visible: win.page === 0; quiet: true; icon: 0xf0415; text: "City"; hint: "Add a city, or type its name"; onClicked: view.item.more() }
        onKey: event => { if (view.item?.key) view.item.key(event); }
        Loader {
            id: view
            anchors.fill: parent
            source: "clock/" + win.pages[win.page] + ".qml"
            onLoaded: { item.win = win; arrive.restart(); }
            NumberAnimation { id: arrive; target: view; property: "opacity"; from: 0; to: 1; duration: 220 }
        }
    }
}
