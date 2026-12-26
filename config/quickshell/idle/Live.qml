import QtQuick
import Quickshell
import Quickshell.Io
// The real time, colours and wallpapers. "fps" is how often the picture changes: slow scenes need only 30
Scope {
    id: live
    property int fps: 30
    property bool running: true
    readonly property Now now: Now {}
    readonly property bool ready: now.wall !== "" && now.films.length > 0 || waited
    property bool waited: false
    Timer { interval: 1000; running: true; onTriggered: live.waited = true }     // start anyway if a file is missing
    // Wallpapers that are not a view to look at for long: logos, patterns and characters
    readonly property var skip: ["circuit", "hollow-knight", "itachi-crows", "jellyfish-astronaut", "kakashi-lines", "kirby-dive", "naruto-sage", "naruto-silhouette",
        "sasuke", "spiderman-yellow", "uchiha-crest", "moon-station", "white-ring", "neon-frame", "pine-pattern", "pink-geometry", "pink-spheres", "cassette-sky",
        "night-island", "dark-curves", "jade-water", "orbits", "glass-cube", "dark-offroader", "green-porsche", "purple-contours", "mint-wave", "desert-rider",
        "diamond-mountain", "dotted-saturn", "zen-astronaut", "nord-wave", "neon-diamond", "neon-ring", "blue-bloom", "dark-bloom", "teal-shards",
        "liquid-gold", "golden-ring", "red-saturn", "road-trip", "rally-car", "neon-drive", "neon-desert", "synthwave-road", "jellyfish",
        "lotus-dive", "forest-piano", "turtle-house", "yellow-umbrella", "grass-blades", "golden-grass", "dark-leaves", "dewy-leaves", "pink-ascent",
        "black-water", "city-dusk-girl", "pink-peaks", "teal-peaks", "lowpoly-moon", "howling-wolf", "lamp-post-moon", "red-arches", "galaxy-hills"]
    function pretty(name) { let t = name.replace(/[-_]/g, " "); return t.charAt(0).toUpperCase() + t.slice(1); }
    FileView {
        path: Quickshell.env("HOME") + "/.config/theme/current.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            let d = JSON.parse(text()), n = live.now;
            n.night = d.colors.bg; n.accent = d.colors.accent; n.accent2 = d.colors.accent2; n.ink = d.colors.text;
            n.wall = d.animated ? d.thumb : d.path;
        }
    }
    FileView {
        path: Quickshell.env("HOME") + "/.cache/theme-switcher/library.json"
        onLoaded: {
            let all = JSON.parse(text()).items.filter(w => !w.animated && !live.skip.includes(w.name)).map(w => ({ path: w.path, title: live.pretty(w.name) }));
            for (let i = all.length - 1; i > 0; i--) { let j = Math.floor(Math.random() * (i + 1)); [all[i], all[j]] = [all[j], all[i]]; }
            live.now.films = all;
        }
    }
    FrameAnimation {
        property real shown: -1
        running: live.running
        onTriggered: {
            if (elapsedTime - shown < 1 / live.fps - 0.004) return;
            shown = elapsedTime;
            let d = new Date();
            live.now.t = elapsedTime;
            live.now.clock = d.getHours() * 3600 + d.getMinutes() * 60 + d.getSeconds() + d.getMilliseconds() / 1000;
            if (d.getDate() !== live.now.date.getDate()) live.now.date = d;
        }
    }
}
