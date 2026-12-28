// What the login screen and the lock screen look like. Both use this file:
// the lock screen from here, the login screen from a copy (theme/boot/install.sh).
// The wallpaper stays sharp until you type, then softens behind the password.
import QtQuick
import QtQuick.Effects

Item {
    id: scene

    property var colors: null
    property url sharp
    property url blurred                // the same picture, already blurred
    property string userName: ""
    property string timeFormat: "HH:mm"     // "h:mm AP" for a 12-hour clock
    property string typed: ""
    property string note: ""            // what went wrong, or empty
    property bool checking: false
    property bool leaving: false
    property bool askPassword: true     // off on extra monitors at login

    signal edited(string text)
    signal submitted()
    property string language: ""        // the keyboard's, when there is more than one
    property bool foreign: false        // not the one passwords are usually typed in
    signal nextLanguage()
    function shake() { shaking.restart(); }
    function takeFocus() { input.forceActiveFocus(); }

    readonly property color bg: colors?.bg ?? "#14161d"
    readonly property color ink: colors?.text ?? "#e4e7f0"
    readonly property color accent: colors?.accent ?? "#b7c1f2"
    readonly property color red: colors?.red ?? "#f091a1"
    readonly property bool busy: typed !== "" || checking || note !== ""
    property bool shown: false
    property bool capsLock: false

    Component.onCompleted: shown = true

    Rectangle { anchors.fill: parent; color: scene.bg }

    Item {
        anchors.fill: parent
        opacity: scene.shown && !scene.leaving ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: scene.leaving ? 240 : 420; easing.type: Easing.OutCubic } }

        Item {
            id: pictures
            anchors.fill: parent
            scale: scene.busy || scene.leaving ? 1.035 : 1
            Behavior on scale { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
            Image {
                anchors.fill: parent
                source: scene.sharp
                fillMode: Image.PreserveAspectCrop
            }
            Image {
                anchors.fill: parent
                source: scene.blurred
                fillMode: Image.PreserveAspectCrop
                opacity: scene.busy ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.InOutQuad } }
            }
        }
        // Softer just behind the time, so it stays clear of a moon or a car
        Item {
            id: soft
            width: 620; height: 330
            anchors.horizontalCenter: parent.horizontalCenter
            y: time.y + time.height / 2 - height / 2
            opacity: scene.busy ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.InOutQuad } }
            Item {
                id: patch
                anchors.fill: parent
                clip: true
                visible: false
                layer.enabled: true
                Image {
                    x: -soft.x; y: -soft.y
                    width: scene.width; height: scene.height
                    source: scene.blurred
                    fillMode: Image.PreserveAspectCrop
                }
                Rectangle { anchors.fill: parent; color: Qt.alpha(scene.bg, 0.3) }
            }
            Item {
                id: oval
                anchors.fill: parent
                visible: false
                layer.enabled: true
                RectangularShadow { anchors { fill: parent; margins: 105 } radius: 60; blur: 100; color: "white" }
            }
            MultiEffect { anchors.fill: parent; source: patch; maskEnabled: true; maskSource: oval; maskSpreadAtMin: 1; maskThresholdMin: 0.5 }
        }
        // Shade in the wallpaper's own dark colour, strongest behind the words
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(scene.bg, 0.62) }
                GradientStop { position: 0.42; color: Qt.alpha(scene.bg, 0.22) }
                GradientStop { position: 0.6; color: Qt.alpha(scene.bg, 0.26) }
                GradientStop { position: 1; color: Qt.alpha(scene.bg, 0.8) }
            }
        }

        // ---- Clock ----
        Column {
            id: time
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(scene.height * 0.17)
            spacing: -2
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDateTime(clock.now, "dddd, d MMMM")
                color: Qt.alpha(scene.ink, 0.8)
                font { family: "Outfit"; pixelSize: 14; weight: Font.Normal; letterSpacing: 0.2 }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDateTime(clock.now, scene.timeFormat).replace(/ ?[AP]M$/i, "")
                color: scene.ink
                font { family: "Outfit"; pixelSize: 68; weight: Font.Light; letterSpacing: -1.5; features: { "tnum": 1 } }
            }
        }
        Timer {
            id: clock
            property date now: new Date()
            interval: 1000; running: true; repeat: true
            onTriggered: { const d = new Date(); if (d.getMinutes() !== now.getMinutes()) now = d; }
        }

        // ---- Password ----
        Item {
            id: door
            visible: scene.askPassword
            anchors { horizontalCenter: parent.horizontalCenter; horizontalCenterOffset: shaking.offset }
            y: Math.round(scene.height * 0.76)
            width: 200; height: 36

            Text {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.top; bottomMargin: 12 }
                text: scene.userName
                color: scene.ink
                font { family: "Outfit"; pixelSize: 15; weight: Font.Medium }
            }

            Rectangle {
                id: field
                anchors.fill: parent
                radius: height / 2
                color: Qt.alpha(scene.bg, scene.busy ? 0.5 : 0.36)
                border {
                    width: 1
                    color: scene.note ? Qt.alpha(scene.red, 0.85)
                         : scene.busy ? Qt.alpha(scene.accent, 0.6) : Qt.alpha(scene.ink, 0.16)
                }
                Behavior on color { ColorAnimation { duration: 200 } }
                Behavior on border.color { ColorAnimation { duration: 200 } }
            }

            TextInput {
                id: input
                anchors.fill: parent
                focus: true
                opacity: 0                      // the dots below stand in for it
                cursorVisible: false
                echoMode: TextInput.NoEcho
                readOnly: scene.checking || scene.leaving
                onTextEdited: scene.edited(text)
                onAccepted: scene.submitted()
                Keys.onEscapePressed: scene.edited("")
                Keys.onPressed: event => {      // a capital without Shift means Caps Lock is on
                    const c = event.text;
                    if (c.length === 1 && c.toLowerCase() !== c.toUpperCase())
                        scene.capsLock = (c === c.toUpperCase()) !== !!(event.modifiers & Qt.ShiftModifier);
                    event.accepted = false;
                }
                Connections {
                    target: scene
                    function onTypedChanged() { if (input.text !== scene.typed) input.text = scene.typed; }
                }
                Component.onCompleted: { text = scene.typed; if (scene.askPassword) forceActiveFocus(); }
            }

            Text {
                anchors.centerIn: parent
                opacity: scene.typed === "" && !scene.checking ? 0.75 : 0
                Behavior on opacity { NumberAnimation { duration: 120 } }
                text: "Password"
                color: scene.ink
                font { family: "Outfit"; pixelSize: 13 }
            }
            Row {
                anchors.centerIn: parent
                spacing: 6
                Repeater {
                    model: Math.min(14, scene.typed.length)
                    Rectangle {
                        width: 6; height: 6; radius: 3
                        color: scene.ink
                        NumberAnimation on scale { from: 0; to: 1; duration: 140; easing.type: Easing.OutBack }
                    }
                }
                SequentialAnimation on opacity {    // breathes while the password is checked
                    running: scene.checking
                    loops: Animation.Infinite
                    alwaysRunToEnd: true
                    NumberAnimation { to: 0.35; duration: 420; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1; duration: 420; easing.type: Easing.InOutSine }
                }
            }

            // The keyboard's language; click it, or Super + Space, for the next one
            Rectangle {
                visible: scene.language !== ""
                anchors { left: field.right; leftMargin: 8; verticalCenter: field.verticalCenter }
                width: letters.implicitWidth + 24; height: 30; radius: 15
                color: scene.foreign ? scene.accent : Qt.alpha(scene.bg, langTap.containsMouse ? 0.6 : 0.36)
                border { width: 1; color: scene.foreign ? "transparent" : Qt.alpha(scene.ink, 0.16) }
                Behavior on color { ColorAnimation { duration: 160 } }
                Text {
                    id: letters
                    anchors.centerIn: parent
                    text: scene.language
                    color: scene.foreign ? scene.bg : scene.ink
                    font { family: "Outfit"; pixelSize: 12; weight: scene.foreign ? Font.DemiBold : Font.Normal }
                }
                MouseArea { id: langTap; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { scene.nextLanguage(); input.forceActiveFocus(); } }
            }

            Text {
                anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: 11 }
                width: Math.min(420, scene.width - 40)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: scene.note || (scene.capsLock ? "Caps Lock is on" : scene.foreign && scene.language ? "The keyboard is set to " + scene.language + ". Super + Space changes it" : "")
                color: scene.note ? scene.red : Qt.alpha(scene.ink, 0.75)
                font { family: "Outfit"; pixelSize: 12 }
            }

            SequentialAnimation {
                id: shaking
                property real offset: 0
                NumberAnimation { target: shaking; property: "offset"; to: 7; duration: 50 }
                NumberAnimation { target: shaking; property: "offset"; to: -6; duration: 80 }
                NumberAnimation { target: shaking; property: "offset"; to: 3; duration: 80 }
                NumberAnimation { target: shaking; property: "offset"; to: 0; duration: 70 }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        z: -1                                   // below any buttons added on top
        onPressed: if (scene.askPassword) input.forceActiveFocus()
    }
}
