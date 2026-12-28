import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import "markdown.js" as Md

// Claude quick search. Opened by the Claude icon on the bar and by Super+A (see toggle.sh).
ShellRoot {
    id: root

    // ---- Things you may want to change ----
    readonly property string model: "sonnet"        // "haiku" is quicker, "opus" thinks harder
    readonly property int keepMinutes: 10           // reopening within this time brings the conversation back
    readonly property string instructions:
        "You are Claude, answering from a small quick-search box on the user's Linux desktop (Arch Linux, Hyprland). "
        + "They want a correct answer at a glance, so put the answer in the first sentence and stop when it is complete. "
        + "Most answers are one to four sentences or a short list; go longer only when the question needs it. "
        + "Search the web when the answer depends on recent or changing facts, and link the pages you relied on inline, as [name](url). "
        + "Don't announce that you will search and don't end with offers or follow-up questions. "
        + "Write plain Markdown without headings, images or LaTeX; use Unicode for maths. Put commands and code in fenced blocks with the language named. "
        + "You can't see the user's screen or files, or run commands here; when they need something done, give them the command."

    // ---- Theme (follows the theme switcher) ----
    property color bg: theme.colors?.bg ?? "#1a1b26"
    readonly property color panel: Qt.tint(bg, Qt.alpha(textColor, 0.06))    // one step lighter than windows, so a panel stands out from them
    property color textColor: theme.colors?.text ?? "#c6d0f5"
    property color muted: Qt.tint(theme.colors?.muted ?? "#8f93b3", Qt.alpha(textColor, 0.15))     // reads on a selected row too
    property color accent: theme.colors?.accent ?? "#99d1db"
    property color red: theme.colors?.red ?? "#e78284"
    readonly property color strong: Qt.tint(textColor, Qt.alpha("white", 0.35))
    readonly property color surface: Qt.alpha(textColor, 0.06)
    readonly property color surfaceHover: Qt.alpha(textColor, 0.11)
    readonly property color hairline: Qt.alpha(textColor, 0.08)
    Behavior on bg { ColorAnimation { duration: 320 } }

    FileView {
        path: root.home + "/.config/theme/current.json"
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        printErrors: false
        JsonAdapter { id: theme; property var colors: null }
    }

    readonly property string home: Quickshell.env("HOME")
    readonly property string program: Quickshell.env("ASK_CLAUDE") || home + "/.local/bin/claude"      // found by toggle.sh
    readonly property string dataDir: home + "/.local/share/claude-ask"
    function glyph(code) { return String.fromCodePoint(code); }
    function css(c) { return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + Math.round(c.a * 255) + ")"; }
    readonly property var palette: ({
        link: css(accent), strong: css(strong), mark: css(muted),
        code: css(Qt.alpha(textColor, 0.1)), line: css(Qt.alpha(textColor, 0.12))
    })

    // ---- Conversation ----
    ListModel { id: turns }             // question, answer, status, problem, done
    property var session: null          // the running Claude, see below
    property string sessionId: ""       // lets a later question continue the conversation
    property bool busy: false
    property string incoming: ""        // text received but not shown yet
    property bool finished: false       // the answer is complete, once `incoming` has been shown
    property bool freshMessage: false
    readonly property int last: turns.count - 1

    function send(question) {
        question = question.trim();
        if (!question || busy) return false;
        turns.append({ question: question, answer: "", status: "Thinking", problem: "", done: false });
        busy = true;
        finished = false;
        incoming = "";
        body.follow = true;
        if (!session) start();
        session.write(JSON.stringify({ type: "user", message: { role: "user", content: question } }) + "\n");
        return true;
    }

    function stop() {
        if (!busy) return;
        session?.write(JSON.stringify({ type: "control_request", request_id: "stop", request: { subtype: "interrupt" } }) + "\n");
        finish("");
    }

    function finish(problem) {
        if (!busy) return;
        if (problem) turns.setProperty(last, "problem", problem);
        finished = true;
        reveal.start();
    }

    // Shows text at an even pace, although it arrives in bursts
    Timer {
        id: reveal
        interval: 33
        repeat: true
        onTriggered: {
            if (root.incoming) {
                let n = Math.max(2, Math.ceil(root.incoming.length / 9));
                if (/[\uD800-\uDBFF]/.test(root.incoming[n - 1])) n++;      // don't cut an emoji in half
                let turn = turns.get(root.last);
                turns.setProperty(root.last, "answer", turn.answer + root.incoming.slice(0, n));
                if (turn.status) turns.setProperty(root.last, "status", "");
                root.incoming = root.incoming.slice(n);
            } else {
                stop();
                if (root.finished) {
                    let turn = turns.get(root.last);
                    if (!turn.answer && !turn.problem) turns.setProperty(root.last, "problem", "Stopped.");
                    turns.setProperty(root.last, "status", "");
                    turns.setProperty(root.last, "done", true);
                    root.busy = false;
                    root.finished = false;
                    root.remember();
                }
            }
        }
    }

    function explain(message) {
        if (/login|authenticat|oauth|401/i.test(message)) return "You're signed out of Claude. Open a terminal, run  claude  and sign in, then ask again.";
        if (/No conversation found/i.test(message)) return "This conversation has expired. Press Ctrl N to start a new one.";
        if (/limit/i.test(message)) return message;     // says when it resets
        if (/connect|network|ENOTFOUND|EAI_AGAIN|ECONN|fetch failed|timed? ?out/i.test(message)) return "Can't reach Claude. Check your internet connection and ask again.";
        return message || "Claude stopped unexpectedly. Try asking again.";
    }

    function received(line) {
        let d;
        try { d = JSON.parse(line); } catch (e) { return; }
        if (d.type === "system" && d.subtype === "init") sessionId = d.session_id;
        if (!busy || finished) return;

        if (d.type === "system" && d.subtype === "api_retry") {
            turns.setProperty(last, "status", "Connection trouble, trying again");
        } else if (d.type === "stream_event") {
            let e = d.event;
            if (e.type === "message_start") {
                freshMessage = true;
            } else if (e.type === "content_block_delta" && e.delta.type === "text_delta") {
                if (freshMessage && (incoming || turns.get(last).answer)) incoming += "\n\n";
                freshMessage = false;
                incoming += e.delta.text;
                reveal.start();
            }
        } else if (d.type === "assistant") {
            for (let part of d.message?.content ?? []) {
                if (part.type !== "tool_use") continue;
                let host = (part.input?.url ?? "").replace(/^https?:\/\/(www\.)?/, "").split("/")[0];
                turns.setProperty(last, "status", part.input?.query ? "Searching for “" + part.input.query + "”"
                    : host ? "Reading " + host : "Searching the web");
            }
        } else if (d.type === "result") {
            finish(d.is_error ? explain(d.result || (d.errors ?? []).join(" ")) : "");
        }
    }

    // One Claude per conversation. It starts when the panel opens, so it is ready by the time
    // you finish typing. It may only search and read the web: no files, no commands.
    Component {
        id: claude
        Process {
            id: proc
            property string errors: ""
            workingDirectory: root.dataDir
            environment: ({ CLAUDECODE: null, CLAUDE_CODE_ENTRYPOINT: null, CLAUDE_CODE_MAX_RETRIES: "3" })
            command: [root.program, "-p",
                "--input-format", "stream-json", "--output-format", "stream-json", "--verbose", "--include-partial-messages",
                "--model", root.model, "--effort", "low",
                "--tools", "WebSearch,WebFetch", "--allowedTools", "WebSearch,WebFetch",
                "--strict-mcp-config", "--setting-sources", "", "--disable-slash-commands",
                "--system-prompt", root.instructions].concat(root.sessionId ? ["--resume", root.sessionId] : [])
            stdinEnabled: true
            stdout: SplitParser { onRead: line => { if (root.session === proc) root.received(line); } }
            stderr: SplitParser { onRead: line => proc.errors = (proc.errors + " " + line).slice(-400) }
            onExited: {
                if (root.session !== proc) return;
                root.session = null;
                root.finish(root.explain(proc.errors.trim()));
                proc.destroy();
            }
        }
    }
    function start() {
        if (session) return;
        session = claude.createObject(root);
        session.running = true;
    }
    function end() {
        let old = session;
        session = null;
        if (old) {
            old.running = false;
            old.destroy(2000);
        }
    }

    function reset() {
        end();
        reveal.stop();
        busy = false;
        finished = false;
        incoming = "";
        sessionId = "";
        turns.clear();
        input.clear();
        choice = -1;
        now = Date.now();
    }
    function newChat() {
        reset();
        start();
    }

    function lastAnswer() {
        for (let i = last; i >= 0; i--) if (turns.get(i).answer) return turns.get(i).answer.trim();
        return "";
    }
    function copy(text) {
        if (!text) return false;
        Quickshell.execDetached(["wl-copy", "--", text]);
        return true;
    }

    // The same conversation in a terminal, with everything Claude Code can do
    function openTerminal() {
        if (!sessionId || busy) return;
        Quickshell.execDetached(["kitty", "--directory", dataDir, program, "--resume", sessionId]);
        close();
        reset();
    }

    // ---- Recent questions ----
    property var history: []            // [{ id, at, turns: [{ question, answer }] }], newest first
    property int choice: -1
    property double now: Date.now()
    readonly property var recent: history.slice(0, 5)
    readonly property bool showRecent: turns.count === 0 && recent.length > 0 && input.text === ""
    onShowRecentChanged: choice = -1

    FileView {
        id: store
        path: root.dataDir + "/history.json"
        blockLoading: true
        printErrors: false
        onLoaded: {
            // Claude itself forgets conversations after 30 days
            try { root.history = JSON.parse(text()).filter(h => Date.now() - h.at < 29 * 864e5); } catch (e) {}
        }
    }
    function save(list) {
        history = list;
        store.setText(JSON.stringify(list));
    }
    function remember() {
        let list = [];
        for (let i = 0; i < turns.count; i++) {
            let t = turns.get(i);
            if (t.answer) list.push({ question: t.question, answer: t.answer });
        }
        if (sessionId && list.length)
            save([{ id: sessionId, at: Date.now(), turns: list }].concat(history.filter(h => h.id !== sessionId)).slice(0, 30));
    }
    function reopen(item) {
        reset();
        sessionId = item.id;
        for (let t of item.turns)
            turns.append({ question: t.question, answer: t.answer, status: "", problem: "", done: true });
        body.follow = true;
        start();
    }
    function forget(item) {
        save(history.filter(h => h.id !== item.id));
        choice = Math.min(choice, recent.length - 1);
    }
    function ago(at) {
        let m = Math.floor((now - at) / 60000);
        return m < 1 ? "Just now" : m < 60 ? m + " min" : m < 1440 ? Math.floor(m / 60) + " h" : Math.floor(m / 1440) + " d";
    }

    // ---- Opening and closing ----
    property bool shown: false
    property double closedAt: 0
    property double clickedAway: 0
    readonly property string monitor: Hyprland.focusedMonitor?.name ?? ""      // kept here so it is known before the first open

    function open() {
        if (shown) return;
        leave.stop();
        if (!busy && turns.count && Date.now() - closedAt > keepMinutes * 60000) reset();
        now = Date.now();
        panel.screen = Quickshell.screens.find(s => s.name === monitor) ?? Quickshell.screens[0];
        panel.visible = true;
        shown = true;
        input.forceActiveFocus();
        start();
    }
    function close() {
        if (!shown) return;
        shown = false;
        closedAt = Date.now();
        leave.start();
    }
    Timer { id: leave; interval: 200; onTriggered: panel.visible = false }

    // Hidden and quiet for a while: let Claude go. The next question picks the conversation up again.
    Timer { interval: 180000; running: !root.shown && !root.busy && root.session !== null; onTriggered: root.end() }

    Process { running: true; command: ["install", "-d", "-m", "700", root.dataDir] }
    // Started by the icon or shortcut itself: open as soon as the focused monitor is known
    property bool openSoon: !Quickshell.env("ASK_HIDDEN")
    onMonitorChanged: if (openSoon && monitor) { openSoon = false; open(); }
    Timer { running: root.openSoon; interval: 600; onTriggered: { root.openSoon = false; root.open(); } }

    IpcHandler {
        target: "ask"
        function toggle(): void {
            if (root.shown) root.close();
            // Clicking the bar icon already closed the panel as a click outside it
            else if (Date.now() - root.clickedAway > 400) root.open();
        }
        function open(): void { root.open(); }
        function close(): void { root.close(); }
        // Opens the panel with a question already asked, for scripts
        function ask(question: string): void { root.open(); root.send(question); }
    }

    HyprlandFocusGrab { windows: [panel]; active: root.shown; onCleared: { root.clickedAway = Date.now(); root.close(); } }

    // ---- Building blocks ----
    component Label: Text {
        color: root.textColor
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font { family: "Outfit"; pixelSize: 12 }
    }
    component Glyph: Text {
        color: root.textColor
        font { family: "Symbols Nerd Font"; pixelSize: 16 }
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
    component Tap: MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
    }
    component FootButton: Rectangle {
        id: foot
        property alias title: footText.text
        property alias keys: footKeys.text
        signal clicked()
        implicitWidth: footRow.implicitWidth + 20
        implicitHeight: 28
        radius: 9
        color: footTap.containsMouse && enabled ? root.surfaceHover : "transparent"
        opacity: enabled ? 1 : 0.4
        scale: footTap.pressed ? 0.96 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        Behavior on color { ColorAnimation { duration: 160 } }
        Behavior on opacity { NumberAnimation { duration: 160 } }
        Row {
            id: footRow
            anchors.centerIn: parent
            spacing: 7
            Label { id: footText; font.weight: Font.Medium }
            Label { id: footKeys; color: root.muted }
        }
        Tap { id: footTap; onClicked: foot.clicked() }
    }
    // Selecting text here leaves the cursor in the search field
    component Selectable: TextEdit {
        readOnly: true
        selectByMouse: true
        activeFocusOnPress: false
        persistentSelection: true
        color: root.textColor
        selectionColor: Qt.alpha(root.accent, 0.35)
        selectedTextColor: root.strong
        onSelectedTextChanged: {
            if (selectedText) {
                if (body.picked && body.picked !== this) body.picked.deselect();
                body.picked = this;
            } else if (body.picked === this) {
                body.picked = null;
            }
        }
        Component.onDestruction: if (body.picked === this) body.picked = null
    }

    // The screen behind gets a little darker
    PanelWindow {
        screen: panel.screen
        visible: panel.visible
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        mask: Region {}
        WlrLayershell.namespace: "panel-shade"
        WlrLayershell.layer: WlrLayer.Overlay
        Rectangle { anchors.fill: parent; color: "black"; opacity: root.shown ? 0.32 : 0; Behavior on opacity { NumberAnimation { duration: 160 } } }
    }

    PanelWindow {
        id: panel
        visible: false
        anchors.top: true
        implicitWidth: 760
        implicitHeight: screen ? screen.height : 768
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        mask: Region { item: card }
        WlrLayershell.namespace: "claude-ask"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        RectangularShadow {
            anchors.fill: card
            radius: card.radius
            blur: 44
            offset.y: 12
            color: Qt.rgba(0, 0, 0, 0.42)
            opacity: card.opacity
            scale: card.scale
        }

        Rectangle {
            id: card
            readonly property real rest: Math.round(panel.height * 0.17)
            readonly property real room: panel.height - rest - 40      // tallest it may get
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.shown ? rest : rest - 14
            width: 660
            height: field.height + body.height + footer.height
            radius: 22
            clip: true
            color: Qt.alpha(root.panel, 0.94)      // the blur behind comes from Hyprland
            border { width: 1; color: Qt.alpha(root.textColor, 0.2) }
            opacity: root.shown ? 1 : 0
            scale: root.shown ? 1 : 0.97
            Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 160 } }

            // ---------------- Question ----------------
            Item {
                id: field
                width: parent.width
                height: Math.max(60, writing.height + 34)
                MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: input.forceActiveFocus() }

                Image {
                    id: spark
                    x: 20
                    y: 19
                    width: 22; height: 22
                    source: "spark.svg"
                    sourceSize: Qt.size(66, 66)
                    mipmap: true
                    // Turns and breathes while Claude works, then settles upright
                    SequentialAnimation on scale {
                        running: root.busy && root.shown
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.78; duration: 620; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1.06; duration: 620; easing.type: Easing.InOutSine }
                        onRunningChanged: if (!running) settle.restart()
                    }
                    RotationAnimation on rotation {
                        running: root.busy && root.shown
                        loops: Animation.Infinite
                        from: 0; to: 360
                        duration: 5200
                    }
                    ParallelAnimation {
                        id: settle
                        NumberAnimation { target: spark; property: "scale"; to: 1; duration: 320; easing.type: Easing.OutBack }
                        RotationAnimation { target: spark; property: "rotation"; to: 0; direction: RotationAnimation.Shortest; duration: 320; easing.type: Easing.OutCubic }
                    }
                }

                Flickable {
                    id: writing
                    anchors { left: spark.right; leftMargin: 14; right: action.left; rightMargin: 12 }
                    y: 17
                    height: Math.min(input.implicitHeight, 130)
                    contentHeight: input.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    function reach(r) {
                        if (r.y < contentY) contentY = r.y;
                        else if (r.y + r.height > contentY + height) contentY = r.y + r.height - height;
                    }

                    TextEdit {
                        id: input
                        width: writing.width
                        focus: true
                        wrapMode: TextEdit.Wrap
                        textFormat: TextEdit.PlainText
                        color: root.strong
                        selectionColor: Qt.alpha(root.accent, 0.35)
                        selectedTextColor: root.strong
                        selectByMouse: true
                        font { family: "Outfit"; pixelSize: 19 }
                        onCursorRectangleChanged: writing.reach(cursorRectangle)
                        cursorDelegate: Rectangle {
                            id: caret
                            width: 2
                            radius: 1
                            color: root.accent
                            visible: input.activeFocus
                            SequentialAnimation on opacity {
                                running: root.shown
                                loops: Animation.Infinite
                                PauseAnimation { duration: 500 }
                                NumberAnimation { to: 0; duration: 120 }
                                PauseAnimation { duration: 300 }
                                NumberAnimation { to: 1; duration: 120 }
                            }
                        }

                        Keys.onPressed: event => {
                            const ctrl = event.modifiers & Qt.ControlModifier;
                            event.accepted = true;
                            switch (event.key) {
                            case Qt.Key_Escape: root.close(); return;
                            case Qt.Key_Return: case Qt.Key_Enter:
                                if (event.modifiers & Qt.ShiftModifier) break;
                                if (root.showRecent && root.choice >= 0) root.reopen(root.recent[root.choice]);
                                else if (root.send(text)) clear();
                                return;
                            case Qt.Key_Down:
                                if (root.showRecent) root.choice = Math.min(root.recent.length - 1, root.choice + 1);
                                else if (!text) body.scroll(60);
                                else break;
                                return;
                            case Qt.Key_Up:
                                if (root.showRecent) root.choice = Math.max(-1, root.choice - 1);
                                else if (!text) body.scroll(-60);
                                else break;
                                return;
                            case Qt.Key_PageDown: body.scroll(body.height * 0.85); return;
                            case Qt.Key_PageUp: body.scroll(-body.height * 0.85); return;
                            case Qt.Key_Delete:
                                if (!root.showRecent || root.choice < 0) break;
                                root.forget(root.recent[root.choice]);
                                return;
                            case Qt.Key_C:
                                if (!ctrl || selectedText) break;
                                if (body.picked) root.copy(body.picked.selectedText);
                                else copyButton.go();
                                return;
                            case Qt.Key_N: if (ctrl) { root.newChat(); return; } break;
                            case Qt.Key_O: if (ctrl) { root.openTerminal(); return; } break;
                            case Qt.Key_Period: if (ctrl) { root.stop(); return; } break;
                            }
                            event.accepted = false;
                        }
                    }
                    Label {
                        visible: !input.text && !input.preeditText
                        text: turns.count ? "Ask a follow-up" : "Ask Claude anything"
                        x: 3
                        color: Qt.alpha(root.muted, 0.85)
                        font.pixelSize: 19
                    }
                }

                // Send, or stop while Claude is answering
                Rectangle {
                    id: action
                    readonly property bool useful: root.busy || input.text.trim() !== ""
                    anchors { right: parent.right; rightMargin: 14 }
                    y: 14
                    width: 32; height: 32; radius: 16
                    color: root.busy ? Qt.alpha(root.textColor, actionTap.containsMouse ? 0.18 : 0.12)
                        : actionTap.containsMouse ? Qt.lighter(root.accent, 1.08) : root.accent
                    opacity: useful ? 1 : 0
                    scale: !useful ? 0.6 : actionTap.pressed ? 0.9 : 1
                    Behavior on opacity { NumberAnimation { duration: 160 } }
                    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
                    Behavior on color { ColorAnimation { duration: 160 } }
                    Glyph {
                        anchors.centerIn: parent
                        visible: !root.busy
                        text: root.glyph(0xf005d)
                        color: root.bg
                        font.pixelSize: 18
                    }
                    Rectangle { anchors.centerIn: parent; visible: root.busy; width: 10; height: 10; radius: 2.5; color: root.textColor }
                    Tap {
                        id: actionTap
                        enabled: action.useful
                        onClicked: {
                            if (root.busy) root.stop();
                            else if (root.send(input.text)) input.clear();
                            input.forceActiveFocus();
                        }
                    }
                }
            }

            Rectangle {
                y: field.height
                x: 1
                width: parent.width - 2
                height: 1
                color: root.hairline
                opacity: body.height > 4 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 160 } }
            }

            // ---------------- Answers, or recent questions ----------------
            Flickable {
                id: body
                property bool follow: true      // keep the newest question in view until you scroll
                property var picked: null       // where text is selected
                readonly property real wanted: turns.count ? talk.height : root.showRecent ? recentList.height : 0
                readonly property real newest: talkRows.count ? (talkRows.itemAt(talkRows.count - 1)?.y ?? 0) : 0

                y: field.height
                width: parent.width
                height: Math.min(wanted, card.room - field.height - footer.height)
                contentHeight: wanted
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                interactive: contentHeight > height + 1
                Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                function scroll(by) {
                    follow = false;
                    glide.to = Math.max(0, Math.min(contentHeight - height, (glide.running ? glide.to : contentY) + by));
                    glide.restart();
                }
                function track() {
                    if (follow && turns.count) contentY = Math.max(0, Math.min(newest, contentHeight - height));
                    else if (contentY > contentHeight - height) contentY = Math.max(0, contentHeight - height);
                }
                onHeightChanged: track()
                onContentHeightChanged: track()
                onNewestChanged: track()
                onMovementStarted: { glide.stop(); follow = false; }
                NumberAnimation { id: glide; target: body; property: "contentY"; duration: 240; easing.type: Easing.OutCubic }

                Column {
                    id: recentList
                    visible: root.showRecent
                    width: body.width
                    padding: 8
                    topPadding: 10
                    Label {
                        leftPadding: 13
                        bottomPadding: 5
                        text: "Recent"
                        color: root.muted
                        font { pixelSize: 12; weight: Font.Medium }
                    }
                    Repeater {
                        model: root.recent
                        Rectangle {
                            id: row
                            required property var modelData
                            required property int index
                            readonly property bool chosen: root.choice === index
                            width: recentList.width - 16
                            height: 36
                            radius: 11
                            color: chosen ? root.surfaceHover : "transparent"
                            Tap {
                                id: rowTap
                                onPositionChanged: root.choice = row.index
                                onExited: if (root.choice === row.index) root.choice = -1
                                onClicked: root.reopen(row.modelData)
                            }
                            Label {
                                anchors { left: parent.left; leftMargin: 13; right: when.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                                text: row.modelData.turns[0].question.replace(/\s+/g, " ")
                                font.pixelSize: 14
                            }
                            Label {
                                id: when
                                anchors { right: parent.right; rightMargin: 13; verticalCenter: parent.verticalCenter }
                                visible: !row.chosen
                                text: root.ago(row.modelData.at)
                                color: root.muted
                            }
                            Rectangle {
                                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                                visible: row.chosen
                                width: 24; height: 24; radius: 12
                                color: dropTap.containsMouse ? root.surfaceHover : "transparent"
                                Glyph { anchors.centerIn: parent; text: root.glyph(0xf0156); color: root.muted; font.pixelSize: 14 }
                                Tap { id: dropTap; hoverEnabled: true; onClicked: root.forget(row.modelData) }
                            }
                        }
                    }
                }

                Column {
                    id: talk
                    visible: turns.count > 0
                    width: body.width
                    bottomPadding: 8
                    Repeater {
                        id: talkRows
                        model: turns

                        Column {
                            id: turn
                            required property int index
                            required property string question
                            required property string answer
                            required property string status
                            required property string problem
                            required property bool done
                            readonly property real inner: width - leftPadding - rightPadding
                            width: talk.width
                            leftPadding: 22; rightPadding: 22
                            topPadding: 16; bottomPadding: 10
                            spacing: 9

                            // Only the part that changed is drawn again
                            ListModel { id: parts }
                            function sync() {
                                let now = Md.blocks(done ? answer : Md.settle(answer));
                                for (let i = 0; i < now.length; i++) {
                                    if (i >= parts.count) parts.append(now[i]);
                                    else for (let key of ["kind", "body", "lang"])
                                        if (parts.get(i)[key] !== now[i][key]) parts.setProperty(i, key, now[i][key]);
                                }
                                if (parts.count > now.length) parts.remove(now.length, parts.count - now.length);
                            }
                            onAnswerChanged: sync()
                            onDoneChanged: sync()
                            Component.onCompleted: sync()

                            Selectable {
                                width: turn.inner
                                text: turn.question
                                textFormat: TextEdit.PlainText
                                wrapMode: TextEdit.Wrap
                                color: root.strong
                                font { family: "Outfit"; pixelSize: 15; weight: Font.Medium }
                            }

                            Repeater {
                                model: parts
                                Item {
                                    id: part
                                    required property string kind
                                    required property string body
                                    required property string lang
                                    width: turn.inner
                                    height: kind === "code" ? codeCard.height : prose.height

                                    Selectable {
                                        id: prose
                                        visible: part.kind === "text"
                                        width: parent.width
                                        textFormat: TextEdit.RichText
                                        wrapMode: TextEdit.Wrap
                                        font { family: "Outfit"; pixelSize: 14 }
                                        text: visible ? Md.html(part.body, root.palette) : ""
                                        onLinkActivated: url => {
                                            Quickshell.execDetached(["xdg-open", url]);
                                            root.close();
                                        }
                                        HoverHandler { cursorShape: prose.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor }
                                    }

                                    Rectangle {
                                        id: codeCard
                                        visible: part.kind === "code"
                                        width: parent.width
                                        height: code.implicitHeight + 24
                                        radius: 12
                                        color: root.surface
                                        border { width: 1; color: root.hairline }

                                        Flickable {
                                            anchors { fill: parent; leftMargin: 14; rightMargin: 40 }
                                            contentWidth: code.implicitWidth
                                            contentHeight: height
                                            flickableDirection: Flickable.HorizontalFlick
                                            boundsBehavior: Flickable.StopAtBounds
                                            interactive: contentWidth > width
                                            clip: true
                                            Selectable {
                                                id: code
                                                y: 12
                                                text: part.kind === "code" ? part.body : ""
                                                textFormat: TextEdit.PlainText
                                                font { family: "JetBrains Mono"; pixelSize: 12 }
                                                HoverHandler { cursorShape: Qt.IBeamCursor }
                                            }
                                        }
                                        Rectangle {
                                            anchors { right: parent.right; top: parent.top; margins: 6 }
                                            width: 28; height: 28; radius: 9
                                            color: codeTap.containsMouse ? root.surfaceHover : "transparent"
                                            Behavior on color { ColorAnimation { duration: 160 } }
                                            Glyph {
                                                anchors.centerIn: parent
                                                text: root.glyph(codeDone.running ? 0xf012c : 0xf018f)
                                                color: codeDone.running ? root.accent : root.muted
                                                font.pixelSize: 14
                                            }
                                            Timer { id: codeDone; interval: 1400 }
                                            Tap { id: codeTap; onClicked: if (root.copy(part.body)) codeDone.restart() }
                                        }
                                    }
                                }
                            }

                            Label {
                                visible: turn.status !== ""
                                width: turn.inner
                                text: turn.status
                                color: root.muted
                                font.pixelSize: 14
                                SequentialAnimation on opacity {
                                    running: turn.status !== "" && root.shown
                                    loops: Animation.Infinite
                                    NumberAnimation { to: 0.5; duration: 700; easing.type: Easing.InOutSine }
                                    NumberAnimation { to: 1; duration: 700; easing.type: Easing.InOutSine }
                                }
                            }
                            Label {
                                visible: turn.problem !== ""
                                width: turn.inner
                                text: turn.problem
                                color: turn.problem === "Stopped." ? root.muted : root.red
                                wrapMode: Text.Wrap
                                elide: Text.ElideNone
                                font.pixelSize: 14
                            }
                        }
                    }
                }
            }

            Rectangle {                 // scroll position
                readonly property real span: body.height / Math.max(1, body.contentHeight)
                anchors { right: parent.right; rightMargin: 5 }
                y: body.y + 6 + (body.height - 12 - height) * (body.contentY / Math.max(1, body.contentHeight - body.height))
                width: 3
                height: Math.max(28, (body.height - 12) * span)
                radius: 1.5
                color: Qt.alpha(root.textColor, 0.22)
                visible: turns.count > 0 && body.contentHeight > card.room - field.height - footer.height + 1
            }

            // ---------------- Actions ----------------
            Item {
                id: footer
                anchors.bottom: parent.bottom
                width: parent.width
                height: turns.count ? 44 : 0
                visible: height > 0
                clip: true
                Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                Rectangle { x: 1; width: parent.width - 2; height: 1; color: root.hairline }
                Row {
                    anchors { left: parent.left; leftMargin: 12 }
                    y: 8
                    spacing: 2
                    FootButton { title: "New"; keys: "Ctrl N"; onClicked: { root.newChat(); input.forceActiveFocus(); } }
                    FootButton { title: "Open in terminal"; keys: "Ctrl O"; enabled: !root.busy && root.sessionId !== ""; onClicked: root.openTerminal() }
                }
                FootButton {
                    id: copyButton
                    function go() { if (root.copy(root.lastAnswer())) copied.restart(); }
                    anchors { right: parent.right; rightMargin: 12 }
                    y: 8
                    title: copied.running ? "Copied" : "Copy answer"
                    keys: "Ctrl C"
                    enabled: !root.busy && talkRows.count > 0 && root.lastAnswer() !== ""
                    onClicked: go()
                    Timer { id: copied; interval: 1400 }
                }
            }
        }
    }
}
