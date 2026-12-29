import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs
import "../parts"
import "../time"
import "../catalog.js" as Catalog
import "../time/tones.js" as Tones
// Screen time. A glass for each app: the fuller, the longer. The week is seven glasses, with the apps in layers.
Column {
    id: page
    width: parent?.width ?? 0
    spacing: 18
    readonly property var view: { let p = page.parent; while (p && p.contentItem === undefined) p = p.parent; return p; }
    readonly property bool seen: page.Window.active

    Count { id: counter }
    property var day: null
    property var week: null
    property var whole: null            // the week added up: { apps, longest, stretch, night }
    property var days: null             // every day there is: { "2026-12-28": seconds }
    property string at: ""              // the day you look at; "" is today
    property string shape: "day"
    readonly property bool today: !!day && day.day === day.today
    // Before there is anything of your own: a made up day, to see what it will be like
    property var sample: null
    readonly property bool example: sample !== null
    readonly property bool young: !!day && !example && day.history < 3
    FileView { id: file; path: App.here + "settings/time/example.json"; preload: false; blockLoading: true; printErrors: false }
    function show(on) {
        if (!on) { sample = null; at = ""; load(); loadDays(); return; }
        
        let s = App.parse(file.text());
        if (!s.day) return;
        let real = day, off = real.zero - s.day.zero, d = s.day, move = p => p && [p[0] + off, p[1] + off, p[2]];
        // The same hours, on this computer's clock
        d.pieces = d.pieces.map(move); d.longest = move(d.longest); d.stretch = move(d.stretch);
        d.now += off; d.zero += off; d.night = { from: d.night.from + off, to: d.night.to + off }; d.sun = real.sun; d.stay = null;
        let w = s.whole;
        w.longest = [w.longest[0] + off, w.longest[1] + off, w.longest[2], w.longest[3]]; w.stretch = [w.stretch[0] + off, w.stretch[1] + off, w.stretch[2]];
        if (w.night) w.night = { from: w.night.from + off, to: w.night.to + off, day: w.night.day };
        sample = s;
        day = d; week = s.week; whole = s.whole; days = s.days; order = d.order;
    }
    function load() {
        if (example) return;
        counter.ask({ do: "day", day: at || undefined }, d => { day = d; order = d.order; if (!at) fresh = Date.now(); });
        if (shape === "week") counter.ask({ do: "week", day: at || undefined }, d => { week = d.week; whole = d; order = d.order; });
    }
    function loadDays() { if (!example) counter.ask({ do: "days" }, d => days = d); }
    function go(date) {
        if (!day || example) return;
        replay.stop();
        at = date >= day.today ? "" : date;
        load();
    }
    function plus(date, n) { let d = new Date(date + "T12:00"); d.setDate(d.getDate() + n); return Qt.formatDate(d, "yyyy-MM-dd"); }
    function visit(app) {               // back to its window, or open it
        counter.ask({ do: "go", app: app }, r => {
            if (r.ok) return;
            let e = app.startsWith("site:") ? null : DesktopEntries.heuristicLookup(app);
            if (e) e.execute(); else App.say("It isn't open any more");
        });
    }
    property double fresh: 0
    Component.onCompleted: { load(); loadDays(); }
    onShapeChanged: { replay.stop(); load(); }
    Timer { interval: 10000; repeat: true; running: page.Window.active; onTriggered: { if (!page.at) page.load(); } }
    Timer { interval: 60000; repeat: true; running: page.Window.active; onTriggered: page.loadDays() }
    Connections { target: App; function onChosenChanged() { again.restart(); } }
    Timer { id: again; interval: 500; onTriggered: { page.load(); page.loadDays(); } }       // a choice is saved a quarter of a second later

    // ---- Colours: an app keeps its own from day to day; the ones that share a glass are grey ----
    readonly property var tones: Tones.tones(App.accent, App.light)
    property var order: []              // the most used of the last two weeks
    function paint(apps) {
        let found = {}, free = [0, 1, 2, 3, 4], late = [];
        for (let a of apps) { let i = order.indexOf(a); if (i >= 0 && i < 5) { found[a] = tones[i]; free.splice(free.indexOf(i), 1); } else late.push(a); }
        for (let a of late) found[a] = tones[free.shift() ?? 5];
        return found;
    }
    // ---- What is in the glasses ----
    readonly property bool weekly: shape === "week"
    readonly property var used: weekly ? whole?.apps ?? [] : day?.apps ?? []       // what the list below is about
    readonly property int most: Math.max(3, Math.min(6, Math.floor((width - 20) / 118)))
    readonly property var kept: { let apps = day?.apps ?? []; return apps.slice(0, apps.length <= Math.min(5, most) ? 5 : Math.min(5, most - 1)); }
    readonly property var colours: paint(kept.map(a => a.app))
    readonly property var together: (day?.apps ?? []).slice(kept.length)
    function when(app) { let l = pieces.filter(p => p[2] === app); return l.length ? counter.clock(l[0][0]) + " to " + counter.clock(Math.max(...l.map(p => p[1]))) + ", " : ""; }
    readonly property var glassy: {
        let g = kept.map(a => ({ key: a.app, name: counter.about(a.app)[0], icon: counter.about(a.app)[1], full: a.time, limit: a.limit, tone: colours[a.app], tip: when(a.app) + (a.times === 1 ? "opened once" : "opened " + a.times + " times") }));
        if (together.length === 1) { let a = together[0]; g.push({ key: a.app, name: counter.about(a.app)[0], icon: counter.about(a.app)[1], full: a.time, limit: a.limit, tone: tones[5], tip: when(a.app) + (a.times === 1 ? "opened once" : "opened " + a.times + " times") }); }
        else if (together.length) g.push({ key: "others", name: together.length + " others", icon: "", full: together.reduce((s, a) => s + a.time, 0), tone: tones[5],
            tip: together.slice(0, 3).map(a => counter.about(a.app)[0] + " " + counter.brief(a.time)).join(", ") + (together.length > 3 ? " and " + (together.length - 3) + " more" : "") });
        return g;
    }
    function glassOf(app) { return kept.some(a => a.app === app) || together.length === 1 ? app : "others"; }
    // The replay: everything once more, in the order it happened
    readonly property var story_: {
        let up = 0, all = {}, list = [];
        for (let p of pieces) { let s = p[1] - p[0]; all[p[2]] = (all[p[2]] ?? 0) + s; list.push([up, up + s, p[2], p[0]]); up += s; }
        return { list: list, all: all, length: up };
    }
    readonly property var poured: {     // { app: how much of it has happened, 0 to 1 }
        if (!replay.running) return null;
        let at = pour.until * story_.length, found = {}, now = null;
        for (let l of story_.list) { if (l[0] > at) break; found[l[2]] = (found[l[2]] ?? 0) + (Math.min(l[1], at) - l[0]) / story_.all[l[2]]; now = l; }
        return { apps: found, now: now ? glassOf(now[2]) : "", clock: now ? now[3] + at - now[0] : 0 };
    }
    function sofar(a) { return !poured ? a.time : a.time * (story_.all[a.app] ? poured.apps[a.app] ?? 0 : pour.until); }
    readonly property var dayGlasses: glassy.map(g => {
        let time = !poured ? g.full : g.key === "others" ? together.reduce((s, a) => s + sofar(a), 0) : sofar({ app: g.key, time: g.full });
        return Object.assign({}, g, { time: time, words: counter.brief(time), parts: [{ tone: g.tone, time: 1 }] });
    })
    readonly property var weekApps: {   // the four most used ones of the week
        let sum = {};
        for (let d of week ?? []) for (let a in d.apps) sum[a] = (sum[a] ?? 0) + d.apps[a];
        return Object.keys(sum).sort((a, b) => sum[b] - sum[a]).slice(0, 4);
    }
    readonly property var weekColours: paint(weekApps)
    readonly property bool weekRest: (week ?? []).some(d => Object.keys(d.apps).some(a => !weekApps.includes(a)))
    readonly property var weekGlasses: (week ?? []).map(d => {
        let rest = d.total - weekApps.reduce((s, a) => s + (d.apps[a] ?? 0), 0), parts = weekApps.map(a => ({ tone: weekColours[a], time: d.apps[a] ?? 0 }));
        if (rest > 0) parts.push({ tone: tones[5], time: rest });
        parts = parts.filter(p => p.time > 0);
        let top = Object.keys(d.apps).sort((a, b) => d.apps[b] - d.apps[a]).slice(0, 3);
        return { key: d.day, name: Qt.locale().toString(new Date(d.day + "T12:00"), "ddd d"), icon: "", time: d.total, words: d.total ? counter.brief(d.total) : "0", parts: parts, strong: d.day === page.day?.today,
            tip: top.map(a => counter.about(a)[0] + " " + counter.brief(d.apps[a])).join(", ") || "Nothing on this day" };
    })
    readonly property var pieces: day?.pieces ?? []
    property string over: ""            // the app or the day you point at
    property string open: ""            // the app whose row is open

    function names(date) {
        if (!day) return "Today";
        if (example && date === day.today) return "An example day";
        if (date === day.today) return "Today";
        if (date === plus(day.today, -1)) return "Yesterday";
        return Qt.locale().toString(new Date(date + "T12:00"), date.slice(0, 4) === day.today.slice(0, 4) ? "dddd d MMMM" : "d MMMM yyyy");
    }

    function short_(date) { return Qt.locale().toString(new Date(date + "T12:00"), "d MMM"); }

    // ---- When the counter isn't there ----
    Group {
        visible: counter.asked && !counter.there
        Line { first: true; title: "The counter isn't running"; detail: "It counts quietly in the background from when you log in"
            Pill { strong: true; text: "Start it"; onClicked: { App.run(["systemctl", "--user", "enable", "--now", "screen-time.service"]); retry.restart(); } } }
        Timer { id: retry; interval: 1500; onTriggered: { page.load(); page.loadDays(); } }
    }

    // ---- The day ----
    Column {
        width: parent.width
        spacing: 10
        Item {
            width: parent.width; height: 30
            Row {
                spacing: 6
                x: -4
                Pill { quiet: true; icon: 0xf0141; enabled: !page.example && (page.day?.history ?? 0) > 0; onClicked: if (page.day) page.go(page.plus(page.day.day, page.shape === "week" ? -7 : -1)) }
                Label { anchors.verticalCenter: parent.verticalCenter; text: !page.day ? (page.shape === "day" ? "Today" : "The last seven days") : page.shape === "day" || page.example ? page.names(page.day.day) : page.today ? "The last seven days" : page.short_(page.plus(page.day.day, -6)) + " to " + page.short_(page.day.day); font { pixelSize: 14; weight: Font.DemiBold } }
                Pill { quiet: true; icon: 0xf0142; visible: !page.today; onClicked: if (page.day) page.go(page.plus(page.day.day, page.shape === "week" ? 7 : 1)) }
                Pill { quiet: true; visible: !page.today && !!page.day; text: "Today"; onClicked: page.go(page.day.today) }
                Pill { visible: page.example; text: "Back to yours"; onClicked: page.show(false) }
                Pill { quiet: true; visible: page.young; text: "See an example"; onClicked: page.show(true) }
            }
            Choice { anchors.right: parent.right; options: [["day", "Day"], ["week", "Week"]]; value: page.shape; onPicked: v => page.shape = v }
        }
        Rectangle {
            id: pour
            width: parent.width; height: Math.round(Math.min(420, Math.max(340, width * 0.53)))
            radius: saving ? 0 : 16
            color: saving ? Qt.tint(App.bg, App.surface) : App.surface
            property real until: 1
            // The whole day in eight seconds
            NumberAnimation { id: replay; target: pour; property: "until"; from: 0; to: 1; duration: 8000; easing.type: Easing.InOutSine }

            Glasses {
                id: glasses
                y: 68; width: parent.width - 28; height: parent.height - y
                anchors.horizontalCenter: parent.horizontalCenter
                property bool turned: false     // which of the two is shown; the other one comes when they are out of sight
                small: turned
                groups: turned ? page.weekGlasses : page.dayGlasses
                places: turned ? 7 : Math.max(groups.length, Math.min(5, page.most))
                exact: replay.running
                now: page.poured?.now ?? ""
                names: !pour.saving || turned
                hands: !replay.running && !pour.saving
                over: pour.saving ? "" : turned || page.over === "" ? page.over : page.glassOf(page.over === "others" ? "" : page.over)
                onPointed: key => { if (key) page.over = key; else page.over = ""; }
                onPicked: group => {
                    if (turned) { if (!page.example) { page.over = ""; page.go(group.key); page.shape = "day"; } }
                    else if (group.key === "others") page.all = !page.all;
                    else page.open = page.open === group.key ? "" : group.key;
                }
                readonly property bool wanted: page.weekly && page.week !== null
                onWantedChanged: if (wanted !== turned) change.restart()
                SequentialAnimation {
                    id: change
                    NumberAnimation { target: glasses; property: "opacity"; to: 0; duration: 160 }
                    ScriptAction { script: { page.over = ""; glasses.turned = glasses.wanted; glasses.empty(); } }
                    NumberAnimation { target: glasses; property: "opacity"; to: 1; duration: 240 }
                }
            }
            Column {
                x: 22; y: 17
                spacing: -2
                Label {
                    text: page.weekly ? counter.spoken(page.sum) : page.newborn ? "Just started" : !page.poured ? counter.spoken(page.day?.total ?? 0) : counter.spoken(page.day.apps.reduce((s, a) => s + page.sofar(a), 0))
                    color: App.strong
                    font { pixelSize: 38; weight: Font.Light; features: { "tnum": replay.running ? 1 : 0 } }
                }
                Label { x: 2; color: App.muted; font { pixelSize: 13; features: { "tnum": 1 } }
                    text: page.poured ? counter.clock(page.poured.clock) : pour.saving && !page.weekly ? Qt.locale().toString(new Date(page.day.day + "T12:00"), "dddd d MMMM yyyy") : page.weekly ? page.tale : page.story }
            }
            // A day is worth keeping: the glasses as a picture, without the names of your apps
            property bool saving: false
            function keep() {
                saving = true;
                still.restart();
            }
            Timer { id: still; interval: 320; onTriggered: pour.grab() }     // the light on one glass fades first
            function grab() {
                pour.grabToImage(r => {
                    pour.saving = false;
                    let folder = App.home + "/Pictures/Screen time", path = folder + "/" + page.day.day + (page.weekly ? " week" : "") + ".png";
                    Quickshell.execDetached(["mkdir", "-p", folder]);
                    after.then = () => { if (r.saveToFile(path)) App.run(["notify-send", "-a", "Screen time", "-i", path, "-h", "string:x-open:" + path, "Picture saved", "In Pictures, Screen time"]); else App.say("Couldn't save the picture"); };
                    after.restart();
                }, Qt.size(pour.width * 2.4, pour.height * 2.4));
            }
            Timer { id: after; property var then; interval: 150; onTriggered: then() }
            Row {
                anchors { right: parent.right; top: parent.top; margins: 14 }
                spacing: 6
                visible: (page.weekly ? page.sum : page.day?.total ?? 0) > 600 && !pour.saving
                Pill { icon: 0xf0100; visible: !page.example && !replay.running; onClicked: pour.keep() }
                Pill { visible: !page.weekly && page.pieces.length > 1; icon: replay.running ? 0xf04db : 0xf040a; text: replay.running ? "Stop" : "Replay"; onClicked: replay.running ? replay.stop() : replay.start() }
            }
            // Whose colours these are, for the week
            Row {
                anchors { right: parent.right; rightMargin: 20; top: parent.top; topMargin: 56 }
                spacing: 14
                visible: page.weekly && !pour.saving && page.sum > 0
                Repeater {
                    model: page.weekApps.concat(page.weekRest ? [""] : [])
                    Row {
                        id: key
                        required property string modelData
                        spacing: 6
                        Rectangle { width: 9; height: 9; radius: 3; color: key.modelData ? page.weekColours[key.modelData] ?? App.muted : page.tones[5]; anchors.verticalCenter: parent.verticalCenter }
                        Label { text: key.modelData ? counter.about(key.modelData)[0] : "Others"; color: App.muted; font.pixelSize: 12; width: Math.min(implicitWidth, 124) }
                    }
                }
            }
        }
    }
    readonly property bool newborn: !!day && today && !example && !day.history && day.total < 60
    readonly property string story: {
        if (!day) return "Nothing counted yet";
        if (!day.on && today) return "Counting is off";
        if (newborn) return "The glasses fill while you use your computer";
        if (!day.total) return today ? "The day begins here" : "Nothing on this day";
        let u = day.usual;
        if (!u) return "Mostly " + counter.about(day.apps[0].app)[0];
        let off = day.total - (today ? u.by : u.total), kind = u.kind === "weekday" ? "a usual " + Qt.locale("en_US").toString(new Date(day.day + "T12:00"), "dddd") : "usual";
        if (Math.abs(off) < 300) return today ? "As much as usual by now" : "Like " + (u.kind === "weekday" ? kind : "most days");
        return counter.spoken(Math.abs(off)) + (off < 0 ? " less than " : " more than ") + kind + (today ? " by now" : "");
    }
    readonly property real sum: (week ?? []).reduce((a, d) => a + d.total, 0)
    readonly property string tale: {
        let used = (week ?? []).filter(d => d.total > 60);
        if (!used.length) return "Nothing in these days";
        let most = used.reduce((a, b) => b.total > a.total ? b : a);
        return counter.spoken(sum / used.length) + " a day, most on " + Qt.locale("en_US").toString(new Date(most.day + "T12:00"), "dddd");
    }
    // ---- What it was spent on ----
    property bool all: false
    Column {
        width: parent.width
        spacing: 7
        visible: rows.count > 0
        Card {
            width: parent.width; height: list.height + 12
            Column {
                id: list
                y: 6; width: parent.width
                Repeater {
                    id: rows
                    model: ScriptModel { objectProp: "app"; values: page.used.filter(a => a.time >= 60 || page.all).slice(0, page.all ? 99 : 6) }
                    AppRow { required property var modelData; app: modelData; most: page.used[0]?.time ?? 1; tone: (page.weekly ? page.weekColours : page.colours)[modelData.app] ?? page.tones[5]; count: counter; host: page }
                }
            }
        }
        Pill { quiet: true; visible: !page.all && page.used.length > 6; text: "Show all " + page.used.length; onClicked: page.all = true }
    }

    // ---- What the day was like ----
    Row {
        id: facts
        width: parent.width
        spacing: 10
        visible: (page.weekly ? page.sum : page.day?.total ?? 0) > 600
        readonly property var list: {
            let d = page.weekly ? page.whole : page.day, found = [], on = day => Qt.locale("en_US").toString(new Date(day + "T12:00"), "dddd");
            if (page.weekly && d?.longest) {
                found.push({ big: counter.brief(d.longest[1] - d.longest[0]), small: "Longest with one thing", more: counter.about(d.longest[2])[0] + ", on " + on(d.longest[3]), app: d.longest[2] });
                found.push({ big: counter.brief(d.stretch[1] - d.stretch[0]), small: "Longest without a rest", more: on(d.stretch[2]) + ", " + counter.clock(d.stretch[0]) + " to " + counter.clock(d.stretch[1]) });
                if (d.night) found.push({ big: counter.brief(d.night.to - d.night.from), small: "Longest night away", more: "Until " + on(d.night.day) + ", " + counter.clock(d.night.to) });
                return found;
            }
            if (!d || !d.longest) return found;
            found.push({ big: counter.brief(d.longest[1] - d.longest[0]), small: "Longest with one thing", more: counter.about(d.longest[2])[0] + ", from " + counter.clock(d.longest[0]), app: d.longest[2] });
            found.push({ big: counter.brief(d.stretch[1] - d.stretch[0]), small: "Longest without a rest", more: counter.clock(d.stretch[0]) + " to " + counter.clock(d.stretch[1]) });
            if (d.night) found.push({ big: counter.brief(d.night.to - d.night.from), small: "Away overnight", more: counter.clock(d.night.from) + " to " + counter.clock(d.night.to) });
            else found.push({ big: String(d.switches), small: "Changes of window", more: "One every " + counter.spoken(d.total / Math.max(1, d.switches)).toLowerCase() });
            return found;
        }
        Repeater {
            model: facts.list
            Card {
                id: fact
                required property var modelData
                width: (facts.width - 10 * (facts.list.length - 1)) / facts.list.length; height: 88
                color: point.hovered && modelData.app ? Qt.alpha(App.ink, 0.08) : App.surface
                Behavior on color { ColorAnimation { duration: 160 } }
                HoverHandler { id: point; onHoveredChanged: if (fact.modelData.app) page.over = hovered ? fact.modelData.app : "" }
                Column {
                    x: 18; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 30
                    Label { width: parent.width; text: fact.modelData.small; color: App.muted; font.pixelSize: 12 }
                    Label { text: fact.modelData.big; color: App.strong; font { pixelSize: 21; weight: Font.Normal } }
                    Label { width: parent.width; text: fact.modelData.more; color: App.muted; font { pixelSize: 12; features: { "tnum": 1 } } }
                }
            }
        }
    }

    Stay { count: counter; day: page.example ? null : page.day; onChanged: page.load() }
    Moons { count: counter; days: page.days; now: page.day?.day ?? ""; onPicked: date => { page.go(date); page.view.contentY = 0; } }

    // ---- Counting ----
    Group {
        title: "Counting"
        Group { page: "time"; name: "Counting"; title: ""; bare: true }
        Line {
            title: "Rest your eyes"; detail: "Every so often, twenty seconds to look far away. Never in a film, a game or while you share your screen"
            Choice { options: [[0, "Never"], [20, "20 min"], [40, "40 min"], [60, "1 h"]]; value: App.value("time.eyes") ?? 0; onPicked: v => App.set("time.eyes", v || undefined) }
            Pill { icon: 0xf0208; onClicked: counter.ask({ do: "rest" }, null) }
        }
        Repeater {
            model: page.days?.skipped ?? []
            Line { required property string modelData; title: counter.about(modelData)[0]; detail: "Left out"; Pill { text: "Count it again"; onClicked: App.set("skip " + modelData, undefined) } }
        }
        Line {
            id: forget
            title: "Forget"; detail: sure ? "This can't be undone" : "Takes it out of the list for good"
            property string sure: ""
            function now(what) { if (sure !== what) { sure = what; calm.restart(); return; } sure = ""; counter.ask({ do: "forget", since: what }, () => { page.load(); page.loadDays(); App.say(what === "all" ? "Everything is forgotten" : what === "today" ? "Today is forgotten" : "The last hour is forgotten"); }); }
            Timer { id: calm; interval: 4000; onTriggered: forget.sure = "" }
            Repeater { model: [["hour", "Last hour"], ["today", "Today"], ["all", "Everything"]]
                Pill { required property var modelData; text: forget.sure === modelData[0] ? "Really?" : modelData[1]; strong: forget.sure === modelData[0]; onClicked: forget.now(modelData[0]) } }
        }
    }
}
