import QtQuick
import Quickshell.Hyprland
import Quickshell.Io
import qs
import "../parts"
Column {
    id: page
    width: parent?.width ?? 0
    spacing: 18
    Component.onCompleted: App.ask("keyboards")
    readonly property var every: App.facts.keyboards ?? []

    // Hyprland keeps layouts and their variants in two lists: "us,et" and ",phonetic"
    readonly property var mine: {
        let l = String(App.value("input.kb_layout") ?? "us").split(","), v = String(App.value("input.kb_variant") ?? "").split(",");
        return l.map((x, i) => x.trim() + (v[i]?.trim() ? ":" + v[i].trim() : ""));
    }
    // Hyprland reads shortcuts by the first language, so that one needs Latin letters: Super + Q must find a Q
    readonly property var others: "et ru ua by bg mk rs me gr il ara iq sy ir af pk in bd lk th la kh mm np mn kz kg tj uz ge am ma dz eg jo mv bt tw brai".split(" ")
    function latin(id) { let [l, v] = id.split(":"); return !others.includes(l) || /latin|^us$|^eng$/.test(v ?? ""); }
    function name(id) { return every.find(k => k.id === id)?.name ?? id; }
    function put(list, options) {
        if (!list.some(latin)) { App.say("Keep one with Latin letters: your shortcuts need it"); return; }
        if (!latin(list[0])) { let first = list.find(latin); list = [first].concat(list.filter(i => i !== first)); }
        let change = { "input.kb_variant": list.some(i => i.includes(":")) ? list.map(i => i.split(":")[1] ?? "").join(",") : "", "input.kb_layout": list.map(i => i.split(":")[0]).join(",") };
        // Two languages need a way to switch
        let o = options ?? words;
        if (list.length > 1 && !o.some(w => w.startsWith("grp:"))) o = o.concat("grp:win_space_toggle");
        if (list.length < 2) o = o.filter(w => !w.startsWith("grp:"));
        change["input.kb_options"] = o.join(",");
        App.setAll(change);
    }
    readonly property var words: String(App.value("input.kb_options") ?? "").split(",").filter(w => w)
    function option(start, value) { App.set("input.kb_options", words.filter(w => !start.some(s => w.startsWith(s))).concat(value ? [value] : []).join(",")); }

    // The language in use now
    property string active: ""
    Process { id: asks; running: true; command: ["hyprctl", "devices", "-j"]; stdout: StdioCollector { onStreamFinished: { let k = App.parse(text).keyboards ?? []; page.active = (k.find(k => k.main) ?? k[k.length - 1])?.active_keymap ?? ""; } } }
    Connections { target: Hyprland; function onRawEvent(event) { if (event.name === "activelayout") page.active = event.data.split(",").slice(1).join(","); } }

    Group {
        title: "Languages"
        Repeater {
            model: page.mine
            Line {
                id: lang
                required property string modelData
                required property int index
                first: index === 0
                title: page.name(modelData)
                detail: page.mine.length > 1 && page.active === title ? "In use now" : page.mine.length > 1 && index === 0 ? "Used when you log in" : ""
                Pill { visible: lang.index > 0 && page.latin(lang.modelData); quiet: true; text: "Use first"; onClicked: page.put([lang.modelData].concat(page.mine.filter(m => m !== lang.modelData))) }
                Pill { visible: page.mine.length > 1; quiet: true; icon: 0xf0156; onClicked: page.put(page.mine.filter((m, i) => i !== lang.index)) }
            }
        }
        Line {
            title: "Add a language"
            detail: page.mine.length > 3 ? "Four at most" : ""
            Drop { none: "Choose"; enabled: page.mine.length < 4; opacity: enabled ? 1 : 0.4; options: page.every.filter(k => !page.mine.includes(k.id)).map(k => [k.id, k.name]); onPicked: v => page.put(page.mine.concat(v)) }
        }
        Line {
            visible: page.mine.length > 1
            title: "Switch with"
            Choice {
                options: [["grp:win_space_toggle", "Super Space"], ["grp:alt_shift_toggle", "Alt Shift"], ["grp:caps_toggle", "Caps Lock"]]
                value: page.words.find(w => w.startsWith("grp:")) ?? ""
                onPicked: v => { if (v === "grp:caps_toggle") App.set("input.kb_options", page.words.filter(w => !/^(grp:|caps:|ctrl:nocaps)/.test(w)).concat(v).join(",")); else page.option(["grp:"], v); }
            }
        }
    }
    Group {
        title: "Typing"
        Line {
            first: true
            title: "Caps Lock"
            enabled: !page.words.includes("grp:caps_toggle")
            opacity: enabled ? 1 : 0.4
            Choice { options: [["", "As usual"], ["caps:escape", "Escape"], ["ctrl:nocaps", "Ctrl"], ["caps:none", "Nothing"]]; value: page.words.find(w => /^(caps:|ctrl:nocaps)/.test(w)) ?? ""; onPicked: v => page.option(["caps:", "ctrl:nocaps"], v) }
        }
        Item {
            width: parent.width; height: typing.height
            Group { id: typing; page: "keyboard"; name: "Typing"; title: ""; bare: true }
        }
        Item {
            width: parent.width; height: 58
            Rectangle { x: 16; width: parent.width - 32; height: 1; color: App.hairline }
            Rectangle {
                anchors { fill: parent; margins: 12 }
                radius: 12
                color: Qt.alpha(App.ink, 0.05)
                border { width: 1; color: field.activeFocus ? Qt.alpha(App.accent, 0.6) : "transparent" }
                TextInput {
                    id: field
                    anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    color: App.ink
                    selectionColor: Qt.alpha(App.accent, 0.4)
                    selectByMouse: true
                    activeFocusOnTab: true
                    font { family: "Outfit"; pixelSize: 14 }
                    Label { visible: !field.text; text: "Try it here: hold a key, or switch the language"; color: App.muted; anchors.verticalCenter: parent.verticalCenter }
                }
            }
        }
    }
    Group { page: "keyboard"; name: "Keys on the keyboard"; title: "Volume and brightness keys" }
}
