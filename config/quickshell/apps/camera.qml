//@ pragma AppId desktop-camera
import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Effects
import QtMultimedia
import qs.kit

// Camera: a photo, a film, or a strip of four like from a photo booth. One of the looks is made of your theme's colours.
ShellRoot {
    id: root
    property int mode: 0                        // 0 photo, 1 strip, 2 film
    property int look: 0
    readonly property var looks: ["As it is", "Theme", "Black and white", "Old print", "Cinema"]
    readonly property string folder: Kit.home + "/Pictures/Camera"
    property int count: 0
    property bool busy: false
    property var shots: []                      // of the strip
    property string last: ""
    readonly property bool there: devices.videoInputs.length > 0
    readonly property bool hears: devices.audioInputs.length > 0
    MediaDevices { id: devices }
    // The camera is only on while this window is open
    CaptureSession {
        camera: Camera { id: cam; active: root.there && win.window.visible; onErrorOccurred: (e, s) => root.trouble = s }
        videoOutput: raw
        audioInput: root.mode === 2 && root.hears ? ear : null
        recorder: MediaRecorder { id: film; quality: MediaRecorder.HighQuality; mediaFormat { fileFormat: MediaFormat.MPEG4; videoCodec: MediaFormat.VideoCodec.H264; audioCodec: MediaFormat.AudioCodec.AAC } onErrorOccurred: (e, s) => { console.warn("film:", s); if (!root.filming) Kit.say(e === MediaRecorder.OutOfSpaceError ? "Couldn't film: the disk is full" : e === MediaRecorder.LocationNotWritable ? "Couldn't film: the folder Pictures/Camera can't be written to" : "Couldn't film. Close the window, open it again and try once more"); } onRecorderStateChanged: if (recorderState === MediaRecorder.StoppedState && actualLocation.toString()) { { root.last = decodeURIComponent(actualLocation.toString().replace("file://", "")); proof.still = Quickshell.env("XDG_RUNTIME_DIR") + "/film-" + Date.now() + ".jpg"; proof.running = true; } } }
    }
    AudioInput { id: ear }
    // Is the picture really in the film? One look at it, which is also the small one beside the button
    Process {
        id: proof
        property string still
        command: ["sh", "-c", 'for i in 1 2 3 4 5 6; do ffmpeg -nostdin -v error -y -i "$1" -frames:v 1 -update 1 -vf scale=320:-2 "$2" && [ -s "$2" ] && exit 0; sleep 0.4; done; exit 1', "sh", root.last, still]
        onExited: code => { if (code) return Kit.say("Something went wrong: this film has no picture"); polaroid.url = "file://" + still; polaroid.film = true; pop.restart(); Kit.say("Film kept in Pictures/Camera"); }
    }
    property string trouble: ""
    readonly property bool filming: film.recorderState === MediaRecorder.RecordingState
    Process { id: maker }
    function stamp() { return Qt.formatDateTime(new Date(), "yyyy-MM-dd HH.mm.ss"); }
    function press() {
        if (busy || !there) return;
        Kit.run(["mkdir", "-p", folder]);
        if (mode === 2) { if (film.recorderState === MediaRecorder.RecordingState) film.stop(); else { film.outputLocation = "file://" + encodeURI(folder + "/" + stamp() + ".mp4"); film.record(); if (!hears) Kit.say("No microphone, filming without sound"); } return; }
        busy = true; shots = []; strip.printed = false;
        if (mode === 0) { if (soon) tick.begin(3); else shoot(); } else tick.begin(3);
    }
    property bool soon: false                   // count down for a single photo too
    Timer { id: tick; interval: 800; repeat: true; function begin(n) { root.count = n; restart(); } onTriggered: if (--root.count <= 0) { stop(); root.shoot(); } }
    function shoot() {
        flash.restart();
        let n = shots.length, f = mode === 0 ? folder + "/" + stamp() : Quickshell.env("XDG_RUNTIME_DIR") + "/booth-" + Date.now();
        // A photo is kept the way others see you, the strip the way you see yourself
        full.mirror = mode === 1 ? 1 : 0;
        full.grabToImage(r => {
            let png = Quickshell.env("XDG_RUNTIME_DIR") + "/camera-" + Date.now() + ".png";
            if (!r.saveToFile(mode === 0 ? png : f + ".png")) { busy = false; return Kit.say("Couldn't keep the photo"); }
            if (mode === 0) { Kit.run(["sh", "-c", 'ffmpeg -nostdin -v error -n -i "$1" -frames:v 1 -update 1 -q:v 2 "$2"; rm -f "$1"', "sh", png, f + ".jpg"]); last = f + ".jpg"; polaroid.url = r.url; polaroid.film = false; polaroid.hold = r; pop.restart(); busy = false; }
            else { shots = shots.concat([{ url: r.url, hold: r }]); Kit.run(["rm", "-f", f + ".png"]); if (shots.length < 4) tick.begin(2); else develop.start(); }
        }, Qt.size(full.width, full.height));
    }
    Timer { id: develop; interval: 500; onTriggered: {
        strip.printed = true;
        paper.grabToImage(r => { let png = Quickshell.env("XDG_RUNTIME_DIR") + "/strip-" + Date.now() + ".png", f = root.folder + "/Strip " + root.stamp() + ".jpg"; if (r.saveToFile(png)) { Kit.run(["sh", "-c", 'ffmpeg -nostdin -v error -n -i "$1" -frames:v 1 -update 1 -q:v 2 "$2"; rm -f "$1"', "sh", png, f]); root.last = f; } root.busy = false; }, Qt.size(paper.width * 4, paper.height * 4));
    } }

    Frame {
        id: win
        app: "camera"; name: "Camera"
        wide: 860; high: 650; least: Qt.size(560, 460)
        pages: ["Photo", "Strip", "Film"]; page: root.mode
        onPageChanged: { if (film.recorderState === MediaRecorder.RecordingState) film.stop(); root.mode = page; if (page === 2) root.look = 0; page = Qt.binding(() => root.mode); }
        closing: () => { if (film.recorderState === MediaRecorder.RecordingState) film.stop(); }
        bare: true; pen: "white"; lift: strip.printed ? 20 : 170
        head: Pill { visible: root.mode === 0; quiet: !root.soon; ink: "white"; icon: 0xf051b; text: root.soon ? "3 s" : ""; hint: "Count down first"; onClicked: root.soon = !root.soon }
        keys: [["Space", root.mode === 2 ? "Film, and stop" : root.mode === 1 ? "Take the strip" : "Take the photo"]].concat(root.mode < 2 ? [["Left  Right", "Another look"]] : [], [["Ctrl  1  2  3", "Photo, Strip, Film"]])
        onKey: event => { let k = event.key; if (k === Qt.Key_Space || k === Qt.Key_Return) { if (!event.isAutoRepeat) root.press(); } else if ((k === Qt.Key_Left || k === Qt.Key_Right) && root.mode < 2) root.look = (root.look + (k === Qt.Key_Right ? 1 : 4)) % 5; else if (k === Qt.Key_Escape && strip.printed) { strip.printed = false; root.shots = []; } else return; event.accepted = true; }

        Rectangle { anchors.fill: parent; color: "#0c0d0c" }
        Item {
            id: scene
            anchors.fill: parent
            readonly property real ratio: raw.sourceRect.width > 0 ? raw.sourceRect.width / raw.sourceRect.height : 16 / 9
            readonly property real own: width / height
            readonly property rect part: ratio > own ? Qt.rect((1 - own / ratio) / 2, 0, own / ratio, 1) : Qt.rect(0, (1 - ratio / own) / 2, 1, ratio / own)
            // The picture as it comes from the camera, in its full size
            Item { x: 30000; VideoOutput { id: raw; width: Math.max(2, sourceRect.width); height: Math.max(2, sourceRect.height) } Eye { id: full; width: raw.width; height: raw.height; mirror: 0; part: Qt.rect(0, 0, 1, 1) } }
            ShaderEffectSource { id: feed; sourceItem: raw; live: true; visible: false }
            component Eye: ShaderEffect { property var source: feed; property real mirror: 1; property int kind: root.look; property color dark: Kit.bg; property color bright: Kit.accent; property rect part: scene.part; fragmentShader: Qt.resolvedUrl("camera/look.frag.qsb") }
            Eye { anchors.fill: parent; visible: root.there; opacity: raw.sourceRect.width > 0 ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 500 } } }
            Column {
                visible: !root.there || root.trouble !== ""; anchors.centerIn: parent; spacing: 8
                Glyph { anchors.horizontalCenter: parent.horizontalCenter; code: 0xf05df; color: "white"; font.pixelSize: 44; opacity: 0.8 }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: root.there ? "The camera is busy" : "No camera found"; color: "white"; font { pixelSize: 20; weight: Font.Medium } }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: root.there ? "Another app may be using it" : "Plug one in, it appears by itself"; color: "white"; opacity: 0.75; font.pixelSize: 15 }
            }
        }
        Rectangle { width: parent.width; height: 90; gradient: Gradient { GradientStop { position: 0; color: "#70000000" } GradientStop { position: 1; color: "transparent" } } }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 230; gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: "#b0000000" } } }
        Label { anchors.centerIn: parent; visible: root.count > 0; text: root.count; color: "white"; font { pixelSize: 200; weight: Font.DemiBold } onTextChanged: beat.restart(); NumberAnimation on scale { id: beat; from: 1.5; to: 1; duration: 420; easing.type: Easing.OutCubic } style: Text.Raised; styleColor: "#50000000" }
        // The dots say how many of the strip are done
        Row { visible: root.mode === 1 && root.busy; anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 66 } spacing: 8; Repeater { model: 4; Rectangle { required property int index; width: 11; height: 11; radius: 6; color: index < root.shots.length ? "white" : "#55ffffff" } } }
        Row { visible: film.recorderState === MediaRecorder.RecordingState; anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 62 } spacing: 8; Rectangle { width: 11; height: 11; radius: 6; color: Kit.red; anchors.verticalCenter: parent.verticalCenter } Label { color: "white"; font { pixelSize: 15; weight: Font.Medium } text: Math.floor(film.duration / 60000) + ":" + String(Math.floor(film.duration / 1000) % 60).padStart(2, "0") } }

        // ---- The looks, live ----
        Row {
            visible: root.mode < 2 && root.there
            anchors { horizontalCenter: parent.horizontalCenter; bottom: shutter.top; bottomMargin: 18 } spacing: 10
            Repeater {
                model: 5
                Item {
                    id: tile
                    required property int index
                    readonly property bool on: root.look === index
                    width: 92; height: 72
                    Eye { id: mini; anchors { fill: parent; margins: 2 } kind: tile.index; readonly property real own: width / height; part: scene.ratio > own ? Qt.rect((1 - own / scene.ratio) / 2, 0, own / scene.ratio, 1) : Qt.rect(0, (1 - scene.ratio / own) / 2, 1, scene.ratio / own); visible: false; layer.enabled: true }
                    Rectangle { id: cut; anchors.fill: mini; radius: 10; visible: false; layer.enabled: true }
                    MultiEffect { anchors.fill: mini; source: mini; maskEnabled: true; maskSource: cut; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
                    Rectangle { anchors.fill: parent; radius: 12; color: "transparent"; border { width: tile.on ? 2.5 : 0; color: "white" } }
                    scale: tap.pressed ? 0.95 : tile.on ? 1.06 : 1; Behavior on scale { NumberAnimation { duration: 200; easing { type: Easing.OutBack; overshoot: 2 } } }
                    Tap { id: tap; stop: true; round: 12; onGo: root.look = tile.index; onClicked: win.focus() }
                }
            }
        }
        Item {
            id: shutter
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 22 } width: 74; height: 74
            Rectangle { anchors.fill: parent; radius: 37; color: "transparent"; border { width: 4; color: "white" } }
            Rectangle { readonly property bool on: film.recorderState === MediaRecorder.RecordingState; anchors.centerIn: parent; width: on ? 28 : trigger.pressed ? 50 : 58; height: width; radius: on ? 7 : width / 2; color: root.mode === 2 ? Kit.red : "white"; Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } } Behavior on radius { NumberAnimation { duration: 160 } } }
            Tap { id: trigger; stop: true; enabled: root.there; onGo: root.press(); onClicked: win.focus() }
        }
        Label { visible: root.mode < 2 && root.there; anchors { right: shutter.left; rightMargin: 26; verticalCenter: shutter.verticalCenter } color: "white"; text: root.looks[root.look]; font { pixelSize: 15; weight: Font.Medium } }
        // The last one: click to look at it
        Item {
            id: polaroid
            property var url: ""; property var hold: null; property bool film: false
            visible: url !== "" && (film ? root.mode === 2 && !root.filming : root.mode === 0)
            anchors { left: shutter.right; leftMargin: 26; verticalCenter: shutter.verticalCenter } width: 76; height: 58
            rotation: -4
            NumberAnimation { id: pop; target: polaroid; property: "scale"; from: 0.2; to: 1; duration: 420; easing { type: Easing.OutBack; overshoot: 1.8 } }
            Rectangle { anchors.fill: parent; color: "white"; radius: 3; Image { anchors { fill: parent; margins: 4 } source: polaroid.url; fillMode: Image.PreserveAspectCrop; smooth: true } Rectangle { visible: polaroid.film; anchors.centerIn: parent; width: 26; height: 26; radius: 13; color: "#a0000000"; Glyph { anchors.centerIn: parent; code: 0xf040a; color: "white"; font.pixelSize: 16 } } }
            Tap { stop: true; round: 3; onGo: Kit.run(polaroid.film ? ["xdg-open", root.last] : [Kit.here + "open.sh", "photos", root.last]) }
        }
        Rectangle { id: light; anchors.fill: parent; color: "white"; opacity: 0; visible: opacity > 0; SequentialAnimation { id: flash; NumberAnimation { target: light; property: "opacity"; to: 0.95; duration: 50 } PauseAnimation { duration: 60 } NumberAnimation { target: light; property: "opacity"; to: 0; duration: 480; easing.type: Easing.OutQuad } } }

        // ---- The strip comes out of the machine ----
        Rectangle { anchors.fill: parent; color: "black"; opacity: strip.printed ? 0.55 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: 400 } } MouseArea { anchors.fill: parent; onClicked: { strip.printed = false; root.shots = []; win.focus(); } } }
        Item {
            id: strip
            property bool printed: false
            anchors.horizontalCenter: parent.horizontalCenter; y: 74; width: paper.width; height: parent.height - 74; clip: true
            visible: paper.y > -paper.height + 2
            Rectangle {
                id: paper
                readonly property real pw: Math.min(172, (strip.height - 90) / 4 * 1.36)
                width: pw + 24; height: 4 * (pw / 1.36 + 8) + 44; color: "#f7f4ec"; radius: 2
                y: strip.printed ? 0 : -height; Behavior on y { NumberAnimation { duration: strip.printed ? 2600 : 200; easing.type: Easing.Linear } }
                Column { x: 12; y: 12; spacing: 8; Repeater { model: 4; Item { required property int index; width: paper.pw; height: paper.pw / 1.36; clip: true; Image { anchors.fill: parent; source: root.shots[parent.index]?.url ?? ""; fillMode: Image.PreserveAspectCrop; smooth: true; mipmap: true } } } }
                Label { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 9 } text: Qt.locale("en").toString(new Date(), "d MMMM yyyy"); color: "#4a463c"; font.pixelSize: 13 }
                Tap { onClicked: if (root.last) Kit.run([Kit.here + "open.sh", "photos", root.last]) }
            }
        }
        Rectangle { visible: strip.visible; anchors.horizontalCenter: parent.horizontalCenter; y: 68; width: paper.width + 26; height: 8; radius: 4; color: "#050505"; border { width: 1; color: "#30ffffff" } }
        Label { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 8 } visible: strip.printed && !root.busy; text: "Kept in Pictures/Camera"; color: "white" }
    }
}
