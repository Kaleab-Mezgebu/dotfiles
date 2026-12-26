.pragma library
// Reading, comparing and naming keys. "SUPER + SHIFT + T" is how Hyprland writes them.

const order = ["SUPER", "CTRL", "ALT", "SHIFT"];
const alias = { WIN: "SUPER", LOGO: "SUPER", MOD4: "SUPER", CONTROL: "CTRL", MOD1: "ALT" };
// A key the keyboard has under two names
const same = { prior: "page_up", next: "page_down", enter: "return" };
// What the modifier keys themselves are called
const held = { Super_L: "SUPER", Super_R: "SUPER", Control_L: "CTRL", Control_R: "CTRL", Alt_L: "ALT", Alt_R: "ALT", Meta_L: "ALT", Shift_L: "SHIFT", Shift_R: "SHIFT" };
const ignored = /^(ISO_|Hyper_|Caps_Lock|Num_Lock|Scroll_Lock|Mode_switch|Multi_key|VoidSymbol|NoSymbol)/;

function parse(text) {
    let mods = [], key = "";
    for (let part of String(text).split("+").map(p => p.trim()).filter(p => p)) {
        let name = part.toUpperCase();
        name = alias[name] || name;
        if (order.includes(name)) mods.push(name); else key = part;
    }
    return { mods: order.filter(m => mods.includes(m)), key: key };
}
function join(mods, key) { return order.filter(m => mods.includes(m)).concat(key).join(" + "); }

// The same for two ways of writing the same keys. "names" is the keyboard: { code: name }
function id(text, names) {
    if (!text) return "";
    let k = parse(text), key = k.key.toLowerCase(), code = key.match(/^code:(\d+)$/);
    if (code && names && names[code[1]]) key = names[code[1]].toLowerCase();
    return k.mods.join("+") + "|" + (same[key] || key);
}

// The keyboard as Hyprland uses it, from "xkbcli dump-keymap-wayland": { code: name of the key without Shift }
function keyboard(text) {
    let codes = {}, names = {}, m;
    let find = /^\s*<(\w+[+-]?)>\s*=\s*(\d+);/gm;
    while ((m = find.exec(text))) codes[m[1]] = m[2];
    find = /\bkey\s*<(\w+[+-]?)>\s*\{([^}]*)\}/g;
    while ((m = find.exec(text))) {
        let first = m[2].match(/\[\s+([\w]+)/) || m[2].match(/=\s*\[\s*([A-Za-z]\w*)/);
        if (codes[m[1]] && first) names[codes[m[1]]] = first[1];
    }
    return names;
}
// How to write a key in the settings
function write(code, names) {
    let name = names[code];
    if (!name || name === "NoSymbol" || /^KP_/.test(name)) return "code:" + code;    // the number pad has two names per key
    return { Prior: "Page_Up", Next: "Page_Down" }[name] || (/^[a-z]$/.test(name) ? name.toUpperCase() : name);
}
function modifier(code, names) { return held[names[code]] || ""; }
function skip(code, names) { return ignored.test(names[code] || ""); }

// Keys you type with. On their own, or with only Shift, they must keep typing
function types(key) {
    let k = key.toLowerCase();
    return !/^(f\d+|print|pause|sys_req|menu|help|find|cancel|redo|undo|xf86.*|insert|code:\d+)$/.test(k) || /^code:(6[5-9]|7[0-9]|8[0-9]|9[01]|10[46])$/.test(k);
}

const words = {
    super: "Super", ctrl: "Ctrl", alt: "Alt", shift: "Shift",
    return: "Enter", kp_enter: "Enter", space: "Space", backspace: "Backspace", escape: "Esc", tab: "Tab", print: "Print", delete: "Delete", insert: "Insert",
    home: "Home", end: "End", page_up: "Page Up", page_down: "Page Down", prior: "Page Up", next: "Page Down", menu: "Menu", pause: "Pause",
    left: "←", right: "→", up: "↑", down: "↓",
    slash: "/", backslash: "\\", comma: ",", period: ".", semicolon: ";", apostrophe: "'", grave: "`", minus: "-", equal: "=", bracketleft: "[", bracketright: "]", less: "<",
    plus: "+", numbersign: "#", ampersand: "&", quotedbl: "\"", parenleft: "(", parenright: ")", underscore: "_", asterisk: "*", dollar: "$", exclam: "!", colon: ":",
    "mouse:272": "Left drag", "mouse:273": "Right drag", mouse_down: "Scroll down", mouse_up: "Scroll up",
    xf86audioraisevolume: "Volume +", xf86audiolowervolume: "Volume −", xf86audiomute: "Mute", xf86audiomicmute: "Mic mute", xf86monbrightnessup: "Brightness +", xf86monbrightnessdown: "Brightness −",
    xf86audionext: "Next track", xf86audioprev: "Previous track", xf86audioplay: "Play", xf86audiopause: "Pause track", xf86audiostop: "Stop track",
};
// Letters and signs on other keyboards
const signs = { ssharp: "ß", scedilla: "Ş", gbreve: "Ğ", idotless: "I", adiaeresis: "Ä", odiaeresis: "Ö", udiaeresis: "Ü", eacute: "É", egrave: "È", agrave: "À", ugrave: "Ù", ograve: "Ò", igrave: "Ì", ccedilla: "Ç", ntilde: "Ñ",
    aring: "Å", ae: "Æ", oslash: "Ø", section: "§", degree: "°", masculine: "º", ordfeminine: "ª", exclamdown: "¡", questiondown: "¿", guillemotleft: "«", guillemotright: "»", twosuperior: "²", sterling: "£", onehalf: "½",
    dead_circumflex: "^", dead_acute: "´", dead_grave: "`", dead_diaeresis: "¨", dead_tilde: "~", dead_caron: "ˇ", dead_ring: "°", dead_cedilla: "¸", at: "@", percent: "%", greater: ">", bar: "|", asciitilde: "~", asciicircum: "^" };
const pad = { KP_End: "1", KP_Down: "2", KP_Next: "3", KP_Left: "4", KP_Begin: "5", KP_Right: "6", KP_Home: "7", KP_Up: "8", KP_Prior: "9", KP_Insert: "0", KP_Delete: ".",
    KP_Enter: "Enter", KP_Add: "+", KP_Subtract: "−", KP_Multiply: "×", KP_Divide: "÷", KP_Equal: "=", KP_Separator: ",", KP_Decimal: "." };
function name(key, names) {
    let code = key.match(/^code:(\d+)$/);
    if (code) {
        let known = names && names[code[1]];
        if (!known) return "Key " + code[1];
        if (/^KP_/.test(known)) return "Pad " + (pad[known] || known.slice(3));
        key = known;
    }
    let k = key.toLowerCase();
    if (words[k]) return words[k];
    if (signs[k]) return signs[k];
    if (/^xf86/i.test(key)) return key.slice(4).replace(/([a-z])([A-Z])/g, "$1 $2");
    if (/^U[0-9A-F]{4,6}$/.test(key)) return String.fromCodePoint(parseInt(key.slice(1), 16));
    return key.length === 1 || /^f\d+$/i.test(key) ? key.toUpperCase() : key.charAt(0).toUpperCase() + key.slice(1).replace(/_/g, " ");
}
// ["Super", "Shift", "T"]
function caps(text, names) {
    if (!text) return [];
    let k = parse(text);
    return k.mods.map(m => words[m.toLowerCase()]).concat(k.key ? name(k.key, names) : []);
}
function say(text, names) { return caps(text, names).join(" + "); }

// "Workspace 3" -> "Workspace", "Focus left" -> "Focus": shortcuts that belong together
function family(name) {
    let m = name.match(/^(.+) (?:\d+|left|right|up|down)$/);
    return m ? m[1] : "";
}
