pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// What all the small apps share: the theme, a word about what happened, and a way back.
Singleton {
    id: kit
    readonly property string home: Quickshell.env("HOME")
    readonly property string here: home + "/.config/quickshell/apps/"
    readonly property string store: (Quickshell.env("XDG_DATA_HOME") || home + "/.local/share") + "/desktop-apps/"
    function glyph(code) { return String.fromCodePoint(code); }
    function run(command) { Quickshell.execDetached(command); }
    function copy(text) { run(["wl-copy", "--", String(text)]); }

    // ---- Theme (follows the theme switcher) ----
    property color bg: theme.colors?.bg ?? "#1a1b26"
    property color ink: theme.colors?.text ?? "#c6d0f5"
    property color muted: Qt.tint(theme.colors?.muted ?? "#8f93b3", Qt.alpha(ink, 0.15))
    property color accent: theme.colors?.accent ?? "#99d1db"
    property color accent2: theme.colors?.accent2 ?? "#babbf1"
    property color red: theme.colors?.red ?? "#e78284"
    readonly property color panel: Qt.tint(bg, Qt.alpha(ink, 0.06))
    readonly property bool light: bg.hslLightness > 0.5
    readonly property color strong: light ? Qt.darker(ink, 1.25) : Qt.tint(ink, Qt.alpha("white", 0.35))
    readonly property color surface: Qt.alpha(ink, 0.05)
    readonly property color hairline: Qt.alpha(ink, 0.08)
    property bool settled: false
    Timer { interval: 300; running: true; onTriggered: kit.settled = true }
    Behavior on bg { enabled: kit.settled; ColorAnimation { duration: 320 } }
    Behavior on ink { enabled: kit.settled; ColorAnimation { duration: 320 } }
    Behavior on accent { enabled: kit.settled; ColorAnimation { duration: 320 } }
    Behavior on accent2 { enabled: kit.settled; ColorAnimation { duration: 320 } }
    FileView {
        path: kit.home + "/.config/theme/current.json"
        blockLoading: true; watchChanges: true; printErrors: false
        onFileChanged: reload()
        JsonAdapter { id: theme; property var colors: null }
    }

    // ---- Choices from the Settings app: first day of the week, 24 hours, Ethiopian date ----
    property var mine: ({})
    FileView {
        path: kit.home + "/.config/hypr/settings.json"
        blockLoading: true; watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { try { kit.mine = JSON.parse(text()) ?? {}; } catch (e) { } }
    }
    readonly property int weekStart: (mine["clock.week"] ?? -1) >= 0 ? mine["clock.week"] : Qt.locale().firstDayOfWeek % 7
    property string zone: ""
    readonly property bool ethiopian: mine["clock.ethiopian"] === "on" || mine["clock.ethiopian"] !== "off" && zone === "Africa/Addis_Ababa"
    Process {
        running: true
        command: ["readlink", "-f", "/etc/localtime"]
        stdout: StdioCollector { onStreamFinished: kit.zone = text.trim().replace(/^.*zoneinfo\//, "") }
    }

    property bool help: false           // the keys of this app are on show
    property var rest: null             // where the keys go when you are done typing

    // ---- What a button does ----
    property var tip: null              // { of, text }
    function point(item, text) { tip = { of: item, text: text }; }
    function unpoint(item) { if (tip?.of === item) tip = null; }

    // ---- A word about what happened, and one step back ----
    property string message: ""
    property var back: null
    function say(text, undo) { message = text; back = undo ?? null; quiet.interval = undo ? 7000 : 2600; quiet.restart(); }
    function undo() { if (!back) return false; let b = back; back = null; message = ""; b(); return true; }
    Timer { id: quiet; onTriggered: { kit.message = ""; kit.back = null; } }
}
