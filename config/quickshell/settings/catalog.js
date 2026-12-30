.pragma library
// Every setting the app knows, page by page. The page, the search, "Put back" and "Your changes" all come from here.
//   key      its name in ~/.config/hypr/settings.json
//   kind     slider, switch, choice (a few buttons), menu (a list), or link (opens something)
//   first    what it is before you change it; Hyprland's own options tell this themselves
//   then     what has to be started again after a change (see App.qml)
//   words    more words to find it by
//   when     only usable while this setting is on; or a list, while all of them are
//   needs    only shown when true: touchpad, battery, light

const pages = [
    { id: "windows",  name: "Windows",        icon: 0xf05b2, words: "look appearance style desktop tiling" },
    { id: "theme",    name: "Theme",          icon: 0xf03d8, words: "wallpaper colours colors background appearance dark" },
    { id: "motion",   name: "Motion",         icon: 0xf059d, words: "animations effects speed bounce" },
    { id: "screens",  name: "Screens",        icon: 0xf0379, words: "monitor display resolution hertz hdmi external arrange" },
    { id: "night",    name: "Night light",    icon: 0xf0594, words: "blue light warm eyes evening sunset temperature" },
    { id: "sound",    name: "Sound",          icon: 0xf057e, words: "volume speakers headphones microphone audio output input" },
    { id: "keyboard", name: "Keyboard",       icon: 0xf030c, words: "language layout typing amharic" },
    { id: "mouse",    name: "Mouse",          icon: 0xf037d, words: "touchpad pointer cursor scroll" },
    { id: "idle",     name: "Idle and lock",  icon: 0xf033e, words: "sleep screensaver screen off suspend password away" },
    { id: "time",     name: "Screen time",    icon: 0xf01ab, words: "usage hours apps limit break eyes focus wellbeing digital day week month history" },
    { id: "bar",      name: "Clock and notifications", icon: 0xf0954, words: "bar alerts calendar time date" },
    { id: "apps",     name: "Default apps",   icon: 0xf003b, words: "browser open with programs files terminal" },
    { id: "computer", name: "This computer",  icon: 0xf0322, words: "about system info battery disk memory hardware" }
];

// Found by the search and shown under the pages: things that have their own window
const doors = [
    { id: "wifi",      name: "Wi-Fi",      icon: 0xf05a9, words: "network internet wireless password", run: "wifi" },
    { id: "bluetooth", name: "Bluetooth",  icon: 0xf00af, words: "headphones devices pair wireless", run: "bluetooth" },
    { id: "shortcuts", name: "Shortcuts",  icon: 0xf0633, words: "keys keybindings hotkeys", run: "shortcuts" }
];

const px = v => v + " px", percent = v => Math.round(v * 100) + "%";

const all = [
    // ---- Windows ----
    { page: "windows", group: "Space", key: "general.gaps_in", title: "Between windows", kind: "slider", min: 0, max: 20, step: 1, say: v => px(v * 2), words: "gap spacing inner" },
    { page: "windows", group: "Space", key: "general.gaps_out", title: "Around the edge", kind: "slider", min: 0, max: 40, step: 1, say: px, words: "gap margin outer" },
    { page: "windows", group: "Shape", key: "decoration.rounding", title: "Round corners", kind: "slider", min: 0, max: 24, step: 1, say: v => v ? px(v) : "Square", words: "radius rounding" },
    { page: "windows", group: "Shape", key: "general.border_size", title: "Border", detail: "In your theme's colour on the window you use", kind: "slider", min: 0, max: 6, step: 1, say: v => v ? px(v) : "None", words: "outline edge line" },
    { page: "windows", group: "Shape", key: "decoration.shadow.enabled", title: "Shadow", kind: "switch" },
    { page: "windows", group: "Glass", key: "decoration.active_opacity", title: "The window you use", kind: "slider", min: 0.6, max: 1, step: 0.01, say: v => v >= 1 ? "Solid" : percent(v), words: "transparency opacity see through active" },
    { page: "windows", group: "Glass", key: "decoration.inactive_opacity", title: "Other windows", kind: "slider", min: 0.5, max: 1, step: 0.01, say: v => v >= 1 ? "Solid" : percent(v), words: "transparency opacity see through inactive" },
    { page: "windows", group: "Glass", key: "decoration.dim_strength", title: "Darken other windows", kind: "slider", min: 0, max: 0.6, step: 0.01, say: v => v ? percent(v) : "Off", words: "dim focus inactive" },
    { page: "windows", group: "Glass", key: "decoration.blur.enabled", title: "Blur behind glass", detail: "Also behind the panels", kind: "switch", words: "frosted" },
    { page: "windows", group: "Glass", key: "decoration.blur.size", title: "Blur strength", kind: "slider", min: 1, max: 12, step: 1, say: v => v, when: "decoration.blur.enabled" },
    { page: "windows", group: "Arranging", key: "general.layout", title: "Tiling", kind: "layout", options: [["dwindle", "Spiral"], ["master", "One big"], ["scrolling", "Endless row"]], words: "dwindle master scrolling layout tile" },
    { page: "windows", group: "Arranging", key: "general.snap.enabled", title: "Floating windows snap to edges", kind: "switch", words: "magnet" },

    // ---- Theme ----
    { page: "theme", group: "Every day", key: "theme.daily", title: "A new theme every day", detail: "Chosen when you first log in", kind: "switch", first: false, words: "automatic random change wallpaper" },
    { page: "theme", group: "Every day", key: "theme.kind", title: "From", kind: "menu", first: "", options: [["", "All colours"], "Red", "Coral", "Orange", "Gold", "Lime", "Green", "Mint", "Teal", "Sky", "Blue", "Indigo", "Purple", "Pink", "Mono"], when: "theme.daily", words: "colour category" },
    { page: "theme", group: "Size", key: "text.scale", title: "Text in apps", detail: "Browsers and most other apps", kind: "slider", min: 0.8, max: 1.6, step: 0.05, first: 1, say: percent, then: "text", words: "font bigger smaller size scale accessibility" },
    { page: "theme", group: "Size", key: "cursor.size", title: "Pointer", kind: "slider", min: 16, max: 64, step: 4, say: px, words: "cursor mouse bigger size" },
    { page: "theme", group: "Size", key: "cursor.theme", title: "Pointer style", kind: "menu", source: "cursors", words: "cursor mouse theme" },

    // ---- Motion ----
    { page: "motion", group: "", key: "animations.enabled", title: "Motion", detail: "Off: everything appears at once, and the battery lasts a little longer", kind: "switch", words: "animations effects disable reduce" },
    { page: "motion", group: "", key: "motion.speed", title: "Speed", kind: "slider", min: 0.4, max: 1.6, step: 0.05, first: 1, say: percent, when: "animations.enabled", words: "faster slower snappy" },
    { page: "motion", group: "", key: "motion.bend", title: "Bend", detail: "How much windows give, like cloth", kind: "slider", min: 0, max: 1.5, step: 0.05, first: 1, say: v => v ? percent(v) : "Stiff", when: "animations.enabled", words: "wobble" },
    { page: "motion", group: "bends", key: "motion.swing", title: "Ripples", detail: "How long a window keeps swinging", kind: "slider", min: 0, max: 1, step: 0.05, first: 0, say: v => v ? percent(v) : "None", when: ["animations.enabled", "motion.bend"], words: "how it bends bounce wobble damping" },
    { page: "motion", group: "bends", key: "motion.weight", title: "Weight", detail: "A heavy window takes longer to straighten", kind: "slider", min: 0.6, max: 2.5, step: 0.05, first: 1, say: percent, when: ["animations.enabled", "motion.bend"], words: "how it bends heavy light slow soft stiff" },
    { page: "motion", group: "bends", key: "motion.crease", title: "Creases", detail: "It folds like paper instead of curving", kind: "switch", first: false, when: ["animations.enabled", "motion.bend"], words: "how it bends fold paper sharp" },
    { page: "motion", group: "Extras", key: "motion.light", title: "Rim of light", detail: "A flash of your theme's colour when a window opens", kind: "switch", first: true, when: "animations.enabled", words: "glow flare flash" },
    { page: "motion", group: "Extras", key: "motion.swoop", title: "Windows fly in", detail: "When you go to another workspace", kind: "switch", first: true, when: "animations.enabled", words: "workspace switch swoop" },

    // ---- Night light ----
    { page: "night", group: "", key: "night.mode", title: "When", kind: "choice", first: "times", options: [["off", "Off"], ["times", "My times"], ["sun", "With the sun"]], then: "night", words: "schedule automatic sunrise" },
    { page: "night", group: "", key: "night.warmth", title: "Warmth", detail: "Hold it to see it on your screen", kind: "slider", min: 2500, max: 6000, step: 100, back: true, say: v => v + " K", then: "night", words: "colour temperature kelvin orange" },
    { page: "night", key: "night.from", title: "Night light starts", kind: "hidden", then: "night", say: hour },
    { page: "night", key: "night.to", title: "Night light ends", kind: "hidden", then: "night", say: hour },

    // ---- Keyboard ----
    { page: "keyboard", group: "Languages", key: "input.kb_layout", title: "Languages", kind: "languages", words: "layout amharic english german french input" },
    { page: "keyboard", key: "input.kb_variant", title: "Kind of keyboard", kind: "hidden" },
    { page: "keyboard", key: "input.kb_options", title: "Special keys", kind: "hidden" },
    { page: "keyboard", group: "Typing", key: "input.repeat_delay", title: "Hold a key to repeat it after", kind: "slider", min: 150, max: 1000, step: 25, say: v => v + " ms", words: "repeat delay" },
    { page: "keyboard", group: "Typing", key: "input.repeat_rate", title: "Repeat speed", kind: "slider", min: 10, max: 70, step: 1, say: v => v + " a second", words: "rate" },
    { page: "keyboard", group: "Typing", key: "input.numlock_by_default", title: "Number pad on at login", kind: "switch", words: "numlock num lock" },
    { page: "keyboard", group: "Keys on the keyboard", key: "keys.volume", title: "One tap of the volume keys", kind: "slider", min: 1, max: 10, step: 1, first: 2, say: v => v + "%", words: "sound step louder" },
    { page: "keyboard", group: "Keys on the keyboard", key: "keys.light", title: "One tap of the brightness keys", kind: "slider", min: 1, max: 10, step: 1, first: 4, say: v => v + "%", needs: "light", words: "brighter step screen" },

    // ---- Mouse ----
    { page: "mouse", group: "Pointer", key: "input.sensitivity", title: "Speed", kind: "slider", min: -1, max: 1, step: 0.05, say: v => Math.abs(v) < 0.01 ? "Normal" : (v > 0 ? "+" : "−") + Math.round(Math.abs(v) * 100), words: "sensitivity mouse fast slow" },
    { page: "mouse", group: "Pointer", key: "input.accel_profile", title: "Fast moves go further", detail: "Off is better for games: the same distance, whatever the speed", kind: "switch", on: ["", "adaptive"], off: "flat", words: "acceleration flat raw gaming" },
    { page: "mouse", group: "Pointer", key: "input.follow_mouse", title: "Windows wake up under the pointer", detail: "Off: click a window to use it", kind: "switch", on: [1], off: 2, words: "focus follows hover" },
    { page: "mouse", group: "Pointer", key: "cursor.inactive_timeout", title: "Hide the pointer when still", kind: "choice", options: [[0, "Never"], [3, "3 s"], [10, "10 s"], [30, "30 s"]], words: "cursor invisible" },
    { page: "mouse", group: "Pointer", key: "cursor.hide_on_key_press", title: "Hide the pointer while typing", kind: "switch", words: "cursor invisible" },
    { page: "mouse", group: "Mouse", key: "input.scroll_factor", title: "Scroll speed", kind: "slider", min: 0.2, max: 3, step: 0.1, say: v => v.toFixed(1) + "×", words: "wheel" },
    { page: "mouse", group: "Mouse", key: "input.natural_scroll", title: "Scroll like on a phone", detail: "The page follows the wheel", kind: "switch", words: "natural reverse direction" },
    { page: "mouse", group: "Mouse", key: "input.left_handed", title: "Left-handed", detail: "Swaps the two buttons", kind: "switch" },
    { page: "mouse", group: "Touchpad", needs: "touchpad", key: "input.touchpad.tap_to_click", title: "Tap to click", kind: "switch" },
    { page: "mouse", group: "Touchpad", needs: "touchpad", key: "input.touchpad.natural_scroll", title: "Scroll like on a phone", detail: "The page follows your fingers", kind: "switch", words: "natural reverse direction" },
    { page: "mouse", group: "Touchpad", needs: "touchpad", key: "input.touchpad.scroll_factor", title: "Scroll speed", kind: "slider", min: 0.2, max: 3, step: 0.1, say: v => v.toFixed(1) + "×" },
    { page: "mouse", group: "Touchpad", needs: "touchpad", key: "input.touchpad.disable_while_typing", title: "Ignore it while typing", kind: "switch", words: "palm" },

    // ---- Idle ----
    { page: "idle", key: "idle.saver", title: "Idle screen after", kind: "hidden", first: 5, then: "idle", say: wait },
    { page: "idle", key: "idle.lock", title: "Lock after", kind: "hidden", first: 10, then: "idle", say: wait },
    { page: "idle", key: "idle.off", title: "Screen off after", kind: "hidden", first: 11, then: "idle", say: wait },
    { page: "idle", key: "idle.sleep", title: "Sleep after", kind: "hidden", first: 30, then: "idle", say: wait },
    { page: "idle", group: "", key: "idle.awake", title: "Don't sleep while charging", kind: "switch", first: false, needs: "battery", words: "plugged in awake suspend" },

    // ---- Screen time ----
    { page: "time", group: "Counting", key: "time.sites", title: "Name the websites you use", detail: "Well known ones only, such as YouTube. Never the page you were on, and never in private windows", kind: "switch", first: true, words: "browser youtube privacy" },
    { page: "time", group: "Counting", key: "time.on", title: "Count my screen time", detail: "Stays on this computer, for your eyes only", kind: "switch", first: true, words: "tracking privacy pause stop off" },

    // ---- Clock and alerts ----
    { page: "bar", group: "Clock", key: "clock.hours", title: "Time", kind: "choice", first: 24, options: [[24, "18:30"], [12, "6:30 PM"]], words: "24 hour 12 hour am pm format" },
    { page: "bar", group: "Clock", key: "clock.date", title: "Date on the bar", kind: "switch", first: true, words: "day" },
    { page: "bar", group: "Clock", key: "clock.week", title: "The week starts on", kind: "choice", first: -1, options: [[-1, "As usual here"], [1, "Monday"], [0, "Sunday"], [6, "Saturday"]], words: "calendar" },
    { page: "bar", group: "Clock", key: "clock.ethiopian", title: "Ethiopian date in the calendar", kind: "choice", first: "auto", options: [["auto", "In Ethiopia"], ["on", "Always"], ["off", "Never"]], words: "ethiopia calendar amharic" },
    { page: "bar", group: "Notifications", key: "alerts.stay", title: "Pop-ups stay for", kind: "slider", min: 2, max: 20, step: 1, first: 8, say: v => v + " s", words: "notifications time duration" },
    { page: "bar", group: "Notifications", key: "alerts.days", title: "Remember them for", kind: "choice", first: 7, options: [[1, "1 day"], [7, "7 days"], [30, "30 days"]], words: "notifications history" },
    { page: "bar", group: "Notifications", key: "alerts.test", title: "See one", kind: "link", button: "Send one", run: "test-alert", words: "notification try" },

    // ---- Apps ----
    { page: "apps", group: "", key: "apps.browser", title: "Web pages", kind: "app", app: "browser", words: "browser internet links" },
    { page: "apps", group: "", key: "apps.mail", title: "Mail", kind: "app", app: "mail", words: "email" },
    { page: "apps", group: "", key: "apps.files", title: "Folders", kind: "app", app: "files", words: "file manager" },
    { page: "apps", group: "", key: "apps.terminal", title: "Terminal", kind: "app", app: "terminal", words: "console shell" },
    { page: "apps", group: "Files", key: "apps.pictures", title: "Pictures", kind: "app", app: "pictures", words: "images photos" },
    { page: "apps", group: "Files", key: "apps.films", title: "Films", kind: "app", app: "films", words: "video movies" },
    { page: "apps", group: "Files", key: "apps.music", title: "Music", kind: "app", app: "music", words: "audio songs" },
    { page: "apps", group: "Files", key: "apps.pdf", title: "PDF", kind: "app", app: "pdf", words: "documents" },
    { page: "apps", group: "Files", key: "apps.text", title: "Text", kind: "app", app: "text", words: "editor code notes" }
];

// Parts of a page that aren't one of the rows above, only for the search
const more = [
    { page: "theme", title: "Change the theme", words: "wallpaper colours random surprise background" },
    { page: "motion", title: "How it bends", words: "fabric cloth rubber jelly water honey paper silk wobble material" },
    { page: "motion", title: "Try the motion", words: "demo show preview" },
    { page: "screens", title: "Resolution", words: "size sharp blurry pixels" },
    { page: "screens", title: "Refresh rate", words: "hertz hz smooth fps 60 120 144" },
    { page: "screens", title: "Scale", words: "bigger smaller zoom text size" },
    { page: "screens", title: "Rotation", words: "rotate portrait turn upside" },
    { page: "screens", title: "Arrange screens", words: "left right position order" },
    { page: "screens", title: "Brightness", words: "dark light backlight" },
    { page: "sound", title: "Output", words: "speakers headphones hdmi" },
    { page: "sound", title: "Microphone", words: "input record voice test" },
    { page: "sound", title: "Volume of each app", words: "mixer browser music" },
    { page: "keyboard", title: "Caps Lock", words: "escape control swap" },
    { page: "idle", title: "Idle screen", words: "screensaver design strings aurora" },
    { page: "idle", title: "Lock, screen off and sleep times", words: "timeout minutes suspend screensaver" },
    { page: "time", title: "Rest your eyes", words: "break pause 20 minutes far away health" },
    { page: "time", title: "Stay with one thing", words: "focus concentrate pomodoro work grey colour" },
    { page: "time", title: "Forget", words: "delete erase clear history privacy screen time" },
    { page: "computer", title: "Power mode", words: "saver balanced performance battery fast" },
    { page: "computer", title: "Battery health", words: "worn capacity cycles" },
    { page: "computer", title: "Disk space", words: "storage full free" },
    { page: "computer", title: "Your changes", words: "reset undo default restore put back original" }
];

const byKey = {};
for (const s of all) byKey[s.key] = s;

function hour(m, half) {
    if (half) return (Math.floor(m / 60) % 12 || 12) + ":" + String(m % 60).padStart(2, "0") + (m % 1440 < 720 ? " AM" : " PM");
    return String(Math.floor(m / 60)).padStart(2, "0") + ":" + String(m % 60).padStart(2, "0");
}
function wait(m) { return !m ? "Never" : m < 60 ? m + " min" : m % 60 ? Math.floor(m / 60) + " h " + m % 60 + " min" : m / 60 + (m === 60 ? " hour" : " hours"); }
function find(id) { return pages.find(p => p.id === id); }

// What fits the words typed, best first
function search(text) {
    const words = text.toLowerCase().split(/\s+/).filter(w => w);
    if (!words.length) return [];
    const list = pages.map(p => ({ page: p.id, title: p.name, words: p.words, icon: p.icon, whole: true }))
        .concat(all.filter(s => s.kind !== "hidden"), more, doors.map(d => ({ door: d, title: d.name, words: d.words, icon: d.icon })));
    const found = [];
    for (const s of list) {
        const title = s.title.toLowerCase(), rest = " " + (s.words || "") + " " + (s.group || "").toLowerCase() + " " + (s.page ? find(s.page).name.toLowerCase() : "");
        let score = 0;
        for (const w of words) {
            const n = title.startsWith(w) ? 5 : title.includes(" " + w) ? 4 : rest.includes(" " + w) ? 2 : title.includes(w) ? 1 : 0;
            if (!n) { score = 0; break; }
            score += n;
        }
        if (score) found.push({ s: s, score: score + (s.whole || s.door ? 0.5 : 0) });
    }
    return found.sort((a, b) => b.score - a.score).slice(0, 12).map(f => f.s);
}
