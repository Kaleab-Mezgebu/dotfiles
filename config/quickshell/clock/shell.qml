import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import "dates.js" as D

// Watch, calendar and timer. Opened by clicking the clock on the bar (see toggle.sh).
ShellRoot {
    id: root

    // ---- Things you may want to change ----
    // The week and the Ethiopian date are in the Settings app too
    readonly property int weekStart: (mine["clock.week"] ?? -1) >= 0 ? mine["clock.week"] : Qt.locale().firstDayOfWeek % 7      // 0 is Sunday, 1 is Monday
    property bool inEthiopia: false                                     // found out below, from the time zone
    readonly property bool showEthiopian: mine["clock.ethiopian"] === "on" || mine["clock.ethiopian"] !== "off" && inEthiopia
    readonly property var presets: [5, 10, 15, 25, 45, 60]              // timer buttons, in minutes

    Process {
        running: true
        command: ["readlink", "/etc/localtime"]
        stdout: StdioCollector { onStreamFinished: if (text.trim().endsWith("/Addis_Ababa")) root.inEthiopia = true }
    }

    // ---- From the Settings app (Super+I) ----
    property var mine: ({})
    FileView {
        path: Quickshell.env("HOME") + "/.config/hypr/settings.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.mine = JSON.parse(text()) ?? {}; } catch (e) { } }
    }

    // ---- Theme (follows the theme switcher) ----
    property color bg: theme.colors?.bg ?? "#1a1b26"
    readonly property color panel: Qt.tint(bg, Qt.alpha(textColor, 0.06))    // one step lighter than windows, so a panel stands out from them
    property color textColor: theme.colors?.text ?? "#c6d0f5"
    property color muted: Qt.tint(theme.colors?.muted ?? "#8f93b3", Qt.alpha(textColor, 0.15))     // reads on a selected row too
    property color accent: theme.colors?.accent ?? "#99d1db"
    readonly property color strong: Qt.tint(textColor, Qt.alpha("white", 0.35))
    readonly property color surface: Qt.alpha(textColor, 0.06)
    readonly property color surfaceHover: Qt.alpha(textColor, 0.11)
    readonly property color hairline: Qt.alpha(textColor, 0.08)
    Behavior on bg { ColorAnimation { duration: 320 } }
    Behavior on textColor { ColorAnimation { duration: 320 } }
    Behavior on accent { ColorAnimation { duration: 320 } }

    FileView {
        path: Quickshell.env("HOME") + "/.config/theme/current.json"
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        printErrors: false
        JsonAdapter { id: theme; property var colors: null }
    }
    function glyph(code) { return String.fromCodePoint(code); }

    // ---- Date ----
    property date now: new Date()
    property date today: D.day(now.getFullYear(), now.getMonth(), now.getDate())
    property date picked: today
    property date month: D.day(today.getFullYear(), today.getMonth(), 1)    // the month on show
    property int turn: 1                // which way the calendar last moved

    function pick(d) {
        picked = d;
        let first = D.day(d.getFullYear(), d.getMonth(), 1);
        if (!D.same(first, month)) {
            turn = first > month ? 1 : -1;
            month = first;
            slide.restart();
        }
    }
    function step(months) {
        turn = months;
        month = D.addMonths(month, months);
        slide.restart();
    }
    function moveDays(n) { pick(D.day(picked.getFullYear(), picked.getMonth(), picked.getDate() + n)); }

    // Eight beats a second, like a mechanical watch
    Timer {
        interval: 125
        running: panel.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            let t = new Date();
            root.now = t;
            if (!D.same(t, root.today)) {
                let follow = D.same(root.picked, root.today);
                root.today = D.day(t.getFullYear(), t.getMonth(), t.getDate());
                if (follow) root.pick(root.today);
            }
        }
    }

    // ---- Timer ----
    property double endsAt: 0           // when it will ring; 0 if it isn't counting
    property double remaining: 0        // ms
    property double total: 0
    readonly property bool counting: endsAt > 0
    readonly property bool timing: total > 0        // counting or paused

    function startTimer(minutes) {
        total = remaining = minutes * 60000;
        endsAt = Date.now() + total;
        tell();
    }
    function pauseTimer() {
        if (!timing) return;
        if (counting) {
            remaining = Math.max(0, endsAt - Date.now());
            endsAt = 0;
        } else {
            endsAt = Date.now() + remaining;
        }
        tell();
    }
    function addTime(minutes) {
        if (!timing) return;
        remaining += minutes * 60000;
        total = Math.max(total, remaining);
        if (counting) endsAt += minutes * 60000;
        tell();
    }
    function stopTimer() {
        endsAt = total = remaining = 0;
        tell();
    }
    Timer {
        interval: 200
        running: root.counting
        repeat: true
        onTriggered: {
            root.remaining = Math.max(0, root.endsAt - Date.now());
            if (root.remaining > 0) { root.tell(); return; }
            let length = Math.round(root.total / 1000);
            root.stopTimer();
            Quickshell.execDetached(["notify-send", "-a", "Clock", "-u", "critical", "Time's up", "Your " + (length < 60 ? length + " second" : length < 7200 ? Math.round(length / 60) + " minute" : Math.round(length / 360) / 10 + " hour") + " timer has finished."]);
            Quickshell.execDetached(["pw-play", "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga"]);
            if (!root.shown) leave.restart();
        }
    }

    // What the bar shows beside the clock: minutes, then seconds in the last minute
    property string told: ""
    Component.onCompleted: { told = "?"; let m = +Quickshell.env("CLOCK_TIMER"); if (m > 0) startTimer(m); else tell(); }      // clears anything a crash left behind
    function tell() {
        let text = !timing ? "" : (remaining > 5970000 ? Math.floor(Math.ceil(remaining / 60000) / 60) + " h " + String(Math.ceil(remaining / 60000) % 60).padStart(2, "0") : remaining > 60000 ? Math.ceil(remaining / 60000) + " min" : D.left(remaining)) + (counting ? "" : "  paused");
        share();
        if (text === told) return;
        told = text;
        Quickshell.execDetached(["sh", "-c", 'printf %s "$1" > "$XDG_RUNTIME_DIR/clock-timer"; pkill -RTMIN+8 -u "$(id -u)" -x waybar', "sh", text]);
    }

    // The Clock app shows this same timer as a candle
    property string shared: ""
    function share() {
        let now = JSON.stringify({ endsAt: Math.round(endsAt), remaining: Math.round(counting ? 0 : remaining), total: Math.round(total) });
        if (now === shared) return;
        shared = now;
        Quickshell.execDetached(["sh", "-c", 'printf %s "$1" > "$XDG_RUNTIME_DIR/clock-timer.json"', "sh", now]);
    }

    // ---- Opening and closing ----
    property bool shown: false
    property double clickedAway: 0
    readonly property string monitor: Hyprland.focusedMonitor?.name ?? ""
    property bool openSoon: !Quickshell.env("CLOCK_TIMER")        // open once the focused monitor is known
    onMonitorChanged: if (openSoon && monitor) open()
    Timer { running: root.openSoon; interval: 600; onTriggered: root.open() }

    function open() {
        openSoon = false;
        if (shown) return;
        leave.stop();
        now = new Date();
        today = D.day(now.getFullYear(), now.getMonth(), now.getDate());
        picked = today;
        month = D.day(today.getFullYear(), today.getMonth(), 1);
        panel.screen = Quickshell.screens.find(s => s.name === monitor) ?? Quickshell.screens[0];
        panel.visible = true;
        shown = true;
        card.forceActiveFocus();
    }
    function close() {
        if (!shown) return;
        shown = false;
        leave.restart();
    }
    Timer {
        id: leave
        interval: 450
        onTriggered: {
            if (root.shown) return;
            panel.visible = false;
            if (!root.timing) Qt.quit();
        }
    }

    IpcHandler {
        target: "clock"
        function toggle(): void {
            if (root.shown) root.close();
            // Clicking the clock already closed the panel as a click outside it
            else if (Date.now() - root.clickedAway > 400) root.open();
        }
        function close(): void { root.close(); }
        function timer(minutes: real): void { root.startTimer(minutes); }
        function pause(): void { root.pauseTimer(); }
        function stop(): void { root.stopTimer(); if (!root.shown) leave.restart(); }
        function add(minutes: real): void { root.addTime(minutes); }
    }

    HyprlandFocusGrab { windows: [panel]; active: root.shown; onCleared: { root.clickedAway = Date.now(); root.close(); } }

    // ---- Building blocks ----
    component Label: Text {
        color: root.textColor
        textFormat: Text.PlainText
        font { family: "Outfit"; pixelSize: 12 }
    }
    component Tap: MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
    }
    component IconButton: Rectangle {
        id: ib
        property alias icon: ibGlyph.text
        signal clicked()
        implicitWidth: 30; implicitHeight: 30
        radius: 15
        color: ibTap.containsMouse ? root.surfaceHover : "transparent"
        scale: ibTap.pressed ? 0.9 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        Behavior on color { ColorAnimation { duration: 160 } }
        Text {
            id: ibGlyph
            anchors.centerIn: parent
            color: root.textColor
            font { family: "Symbols Nerd Font"; pixelSize: 18 }
        }
        Tap { id: ibTap; onClicked: ib.clicked() }
    }
    component Pill: Rectangle {
        id: pill
        property alias title: pillText.text
        property bool filled: false
        signal clicked()
        implicitWidth: Math.max(44, pillText.implicitWidth + 28); implicitHeight: 32
        radius: 16
        color: filled ? (pillTap.containsMouse ? Qt.lighter(root.accent, 1.08) : root.accent)
            : pillTap.containsMouse ? root.surfaceHover : root.surface
        scale: pillTap.pressed ? 0.95 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        Behavior on color { ColorAnimation { duration: 160 } }
        Label {
            id: pillText
            anchors.centerIn: parent
            color: pill.filled ? root.bg : root.textColor
            font { pixelSize: 12; weight: Font.Medium; features: { "tnum": 1 } }
        }
        Tap { id: pillTap; onClicked: pill.clicked() }
    }
    // A watch hand: pivots on the middle of the dial, with a short tail behind it
    component Hand: Item {
        id: hand
        property real turnBy: 0         // degrees
        property real reach: 60
        property real tail: 12
        property real thick: 4
        property color tint: root.strong
        anchors.centerIn: parent
        rotation: turnBy
        Rectangle {
            x: -hand.thick / 2
            y: -hand.reach
            width: hand.thick
            height: hand.reach + hand.tail
            radius: hand.thick / 2
            color: hand.tint
            antialiasing: true
        }
    }

    PanelWindow {
        id: panel
        visible: false
        anchors.top: true
        implicitWidth: 740
        implicitHeight: 500
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        mask: Region { item: card }
        WlrLayershell.namespace: "clock-panel"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        RectangularShadow {
            anchors.fill: card
            radius: card.radius
            blur: 40
            offset.y: 10
            color: Qt.rgba(0, 0, 0, 0.42)
            opacity: card.opacity
            scale: card.scale
            transformOrigin: Item.Top
        }

        Rectangle {
            id: card
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.shown ? 30 : 14
            width: 640
            height: main.height + strip.height
            radius: 24
            color: Qt.alpha(root.panel, 0.94)      // the blur behind comes from Hyprland
            border { width: 1; color: Qt.alpha(root.textColor, 0.2) }
            opacity: root.shown ? 1 : 0
            scale: root.shown ? 1 : 0.96
            transformOrigin: Item.Top
            focus: true
            Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 160 } }

            Keys.onPressed: event => {
                event.accepted = true;
                switch (event.key) {
                case Qt.Key_Escape: root.close(); break;
                case Qt.Key_Left: root.moveDays(-1); break;
                case Qt.Key_Right: root.moveDays(1); break;
                case Qt.Key_Up: root.moveDays(-7); break;
                case Qt.Key_Down: root.moveDays(7); break;
                case Qt.Key_PageUp: root.pick(D.addMonths(root.picked, -1)); break;
                case Qt.Key_PageDown: root.pick(D.addMonths(root.picked, 1)); break;
                case Qt.Key_Home: case Qt.Key_T: root.pick(root.today); break;
                case Qt.Key_Space: root.pauseTimer(); break;
                default: event.accepted = false;
                }
            }

            Item {
                id: main
                width: parent.width
                height: 340

                // ---------------- Watch ----------------
                Item {
                    id: watch
                    width: 268
                    height: parent.height

                    Item {
                        id: dial
                        readonly property real r: width / 2
                        x: (watch.width - width) / 2 + 4
                        y: 28
                        width: 184; height: 184

                        RectangularShadow {
                            anchors.fill: parent
                            radius: dial.r
                            blur: 26
                            offset.y: 8
                            color: Qt.rgba(0, 0, 0, 0.38)
                        }
                        // Polished rim: light runs around it like brushed metal
                        Shape {
                            anchors.fill: parent
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeWidth: -1
                                fillGradient: ConicalGradient {
                                    centerX: dial.r; centerY: dial.r
                                    angle: 60
                                    GradientStop { position: 0.00; color: Qt.lighter(root.accent, 1.25) }
                                    GradientStop { position: 0.16; color: Qt.darker(root.accent, 2.3) }
                                    GradientStop { position: 0.34; color: Qt.darker(root.accent, 1.25) }
                                    GradientStop { position: 0.52; color: Qt.lighter(root.accent, 1.1) }
                                    GradientStop { position: 0.68; color: Qt.darker(root.accent, 2.5) }
                                    GradientStop { position: 0.86; color: Qt.darker(root.accent, 1.35) }
                                    GradientStop { position: 1.00; color: Qt.lighter(root.accent, 1.25) }
                                }
                                PathAngleArc { centerX: dial.r; centerY: dial.r; radiusX: dial.r; radiusY: dial.r; startAngle: 0; sweepAngle: 360 }
                            }
                            // Face, lit from above
                            ShapePath {
                                strokeWidth: -1
                                fillGradient: RadialGradient {
                                    centerX: dial.r; centerY: dial.r * 0.7
                                    focalX: centerX; focalY: centerY
                                    centerRadius: dial.r * 1.35
                                    GradientStop { position: 0; color: Qt.tint(root.bg, Qt.alpha(root.textColor, 0.13)) }
                                    GradientStop { position: 1; color: Qt.darker(root.bg, 1.35) }
                                }
                                PathAngleArc { centerX: dial.r; centerY: dial.r; radiusX: dial.r - 3; radiusY: dial.r - 3; startAngle: 0; sweepAngle: 360 }
                            }
                        }

                        Repeater {
                            model: 60
                            Item {
                                id: mark
                                required property int index
                                readonly property bool hour: index % 5 === 0
                                anchors.centerIn: parent
                                rotation: index * 6
                                Rectangle {
                                    x: -width / 2
                                    y: -dial.r + 13
                                    width: mark.hour ? 2.5 : 1
                                    height: mark.hour ? (mark.index % 15 === 0 ? 14 : 10) : 4
                                    radius: width / 2
                                    antialiasing: true
                                    color: mark.hour ? root.accent : Qt.alpha(root.textColor, 0.3)
                                }
                            }
                        }

                        // Time left on the timer, along the rim
                        Shape {
                            anchors.fill: parent
                            preferredRendererType: Shape.CurveRenderer
                            opacity: root.timing ? (root.counting ? 1 : 0.45) : 0
                            Behavior on opacity { NumberAnimation { duration: 240 } }
                            ShapePath {
                                strokeWidth: 3
                                strokeColor: root.accent
                                fillColor: "transparent"
                                capStyle: ShapePath.RoundCap
                                PathAngleArc {
                                    centerX: dial.r; centerY: dial.r
                                    radiusX: dial.r - 8; radiusY: dial.r - 8
                                    startAngle: -90
                                    sweepAngle: root.total > 0 ? Math.min(359.9, 360 * root.remaining / root.total) : 0
                                }
                            }
                        }

                        readonly property real seconds: root.now.getSeconds() + Math.floor(root.now.getMilliseconds() / 125) / 8
                        readonly property real minutes: root.now.getMinutes() + seconds / 60
                        Item {                      // hands cast one soft shadow
                            anchors.fill: parent
                            layer.enabled: true
                            layer.samples: 4
                            layer.textureSize: Qt.size(width * 2, height * 2)
                            layer.smooth: true
                            layer.effect: MultiEffect {
                                shadowEnabled: true
                                shadowColor: "black"
                                shadowOpacity: 0.45
                                shadowBlur: 0.25
                                shadowVerticalOffset: 3
                            }
                            Hand { turnBy: (root.now.getHours() % 12 + dial.minutes / 60) * 30; reach: 44; tail: 10; thick: 5 }
                            Hand { turnBy: dial.minutes * 6; reach: 66; tail: 12; thick: 3.5 }
                            Hand { turnBy: dial.seconds * 6; reach: 72; tail: 20; thick: 1.4; tint: root.accent }
                            Rectangle { anchors.centerIn: parent; width: 9; height: 9; radius: 4.5; color: root.accent }
                            Rectangle { anchors.centerIn: parent; width: 3; height: 3; radius: 1.5; color: root.bg }
                        }
                    }

                    Column {
                        anchors { left: parent.left; right: parent.right; leftMargin: 8; top: dial.bottom; topMargin: 20 }
                        spacing: 3
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.picked.toLocaleDateString(Qt.locale(), root.picked.getFullYear() === root.today.getFullYear() ? "dddd, d MMMM" : "ddd, d MMM yyyy")
                            color: root.strong
                            font { pixelSize: 16; weight: Font.Medium }
                        }
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: D.distance(root.picked, root.today) + "  ·  Week " + D.week(root.picked)
                            color: root.muted
                            font.pixelSize: 12
                        }
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: root.showEthiopian
                            text: D.ethiopian(root.picked)
                            color: root.accent
                            font.pixelSize: 12
                        }
                    }
                }

                Rectangle {
                    x: watch.width + 8
                    y: 30
                    width: 1
                    height: parent.height - 54
                    color: root.hairline
                }

                // ---------------- Calendar ----------------
                Item {
                    id: calendar
                    readonly property real cell: 46
                    readonly property real tall: 38
                    x: watch.width + 26
                    y: 22
                    width: cell * 7
                    height: parent.height - 30

                    RowLayout {
                        id: head
                        width: parent.width - 6
                        height: 34
                        spacing: 2
                        Label {
                            Layout.fillWidth: true
                            leftPadding: 13
                            textFormat: Text.StyledText
                            text: root.month.toLocaleDateString(Qt.locale(), "MMMM") + " <font color='" + root.muted + "'>" + root.month.getFullYear() + "</font>"
                            color: root.strong
                            font { pixelSize: 16; weight: Font.Medium }
                        }
                        Pill {
                            title: "Today"
                            implicitHeight: 28
                            opacity: D.same(root.picked, root.today) && root.month.getMonth() === root.today.getMonth()
                                     && root.month.getFullYear() === root.today.getFullYear() ? 0 : 1
                            visible: opacity > 0
                            Behavior on opacity { NumberAnimation { duration: 160 } }
                            onClicked: root.pick(root.today)
                        }
                        IconButton { icon: root.glyph(0xf0141); onClicked: root.step(-1) }
                        IconButton { icon: root.glyph(0xf0142); onClicked: root.step(1) }
                    }

                    Row {
                        id: names
                        y: head.height + 8
                        Repeater {
                            model: 7
                            Label {
                                required property int index
                                width: calendar.cell
                                horizontalAlignment: Text.AlignHCenter
                                text: Qt.locale().dayName((index + root.weekStart) % 7, Locale.ShortFormat).slice(0, 2)
                                color: root.muted
                                font { pixelSize: 12; weight: Font.Medium }
                            }
                        }
                    }

                    Grid {
                        id: days
                        y: names.y + names.height + 6
                        columns: 7
                        property real shift: 0
                        transform: Translate { x: days.shift }
                        ParallelAnimation {
                            id: slide
                            NumberAnimation { target: days; property: "shift"; from: 26 * root.turn; to: 0; duration: 240; easing.type: Easing.OutCubic }
                            NumberAnimation { target: days; property: "opacity"; from: 0; to: 1; duration: 240 }
                        }

                        readonly property var list: D.grid(root.month.getFullYear(), root.month.getMonth(), root.weekStart)
                        Repeater {
                            model: 42
                            Item {
                                id: cell
                                required property int index
                                readonly property date day: days.list[index]
                                readonly property bool inside: day.getMonth() === root.month.getMonth()
                                readonly property bool isToday: D.same(day, root.today)
                                readonly property bool isPicked: D.same(day, root.picked)
                                readonly property bool weekend: day.getDay() % 6 === 0
                                width: calendar.cell
                                height: calendar.tall

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 34; height: 34; radius: 17
                                    color: cell.isToday ? root.accent : cellTap.containsMouse ? root.surfaceHover : "transparent"
                                    border {
                                        width: cell.isPicked && !cell.isToday ? 1.5 : 0
                                        color: root.accent
                                    }
                                    scale: cellTap.pressed ? 0.9 : 1
                                    Behavior on scale { NumberAnimation { duration: 120 } }
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                    Label {
                                        anchors.centerIn: parent
                                        text: cell.day.getDate()
                                        color: cell.isToday ? root.bg : !cell.inside ? Qt.alpha(root.muted, 0.45)
                                            : cell.weekend ? root.muted : root.textColor
                                        font { pixelSize: 13; weight: cell.isToday ? Font.DemiBold : Font.Normal; features: { "tnum": 1 } }
                                    }
                                }
                                Tap { id: cellTap; onClicked: root.pick(cell.day) }
                            }
                        }
                    }

                    // Scroll to change month, one step per notch
                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        property real travel: 0
                        onWheel: event => {
                            travel += event.angleDelta.y;
                            if (Math.abs(travel) < 120) return;
                            root.step(travel > 0 ? -1 : 1);
                            travel = 0;
                        }
                    }
                }
            }

            // ---------------- Timer ----------------
            Item {
                id: strip
                anchors { bottom: parent.bottom; left: parent.left; right: parent.right; leftMargin: 22; rightMargin: 18 }
                height: 60
                Rectangle { x: -21; width: card.width - 2; height: 1; color: root.hairline }

                Row {                       // choose a length
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                    opacity: root.timing ? 0 : 1
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 160 } }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - choices.width
                        text: "Start a timer"
                        color: root.muted
                        font.pixelSize: 13
                    }
                    Row {
                        id: choices
                        spacing: 6
                        Repeater {
                            model: root.presets
                            Pill {
                                required property int modelData
                                title: modelData === 60 ? "1 h" : modelData + " min"
                                onClicked: root.startTimer(modelData)
                            }
                        }
                    }
                }

                RowLayout {                 // counting
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                    opacity: root.timing ? 1 : 0
                    visible: opacity > 0
                    spacing: 6
                    Behavior on opacity { NumberAnimation { duration: 160 } }
                    Label {
                        text: D.left(root.remaining)
                        color: root.counting ? root.strong : root.muted
                        font { pixelSize: 23; weight: Font.Light; features: { "tnum": 1 } }
                    }
                    Label {
                        Layout.fillWidth: true
                        leftPadding: 8
                        text: root.counting ? "Rings at " + new Date(root.endsAt).toLocaleTimeString(Qt.locale(), root.mine["clock.hours"] === 12 ? "h:mm AP" : "HH:mm") : "Paused"
                        color: root.muted
                        font.pixelSize: 12
                    }
                    Pill { title: "+5 min"; onClicked: root.addTime(5) }
                    Pill { title: "Cancel"; onClicked: root.stopTimer() }
                    Pill { title: root.counting ? "Pause" : "Resume"; filled: true; onClicked: root.pauseTimer() }
                }
            }
        }
    }
}
