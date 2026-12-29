.pragma library
.import "dates.js" as D
// Understands "Lunch with Sara friday 13:00", "Rent every month on 1 jan", "Dentist 7 jan 9-10:30", "Genna 29 Tahsas"
const MONTHS = "january february march april may june july august september october november december".split(" ");
const DAYS = "sunday monday tuesday wednesday thursday friday saturday".split(" ");
const m = "(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)";
const w = "(sun(?:day)?|mon(?:day)?|tue(?:s|sday)?|wed(?:nesday)?|thu(?:rs?|rsday)?|fri(?:day)?|sat(?:urday)?)";
const e = "(" + D.ETHIOPIAN.join("|") + ")";
const t = "(\\d{1,2})(?:[:.h](\\d{2}))?\\s*(am|pm)?";
function iso(d) { return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0"); }
function day(s) { const [y, a, b] = s.split("-"); return D.day(+y, +a - 1, +b); }
function monthOf(s) { return MONTHS.findIndex(x => x.startsWith(s.toLowerCase().slice(0, 3))); }
function dayOf(s) { return DAYS.findIndex(x => x.startsWith(s.toLowerCase().slice(0, 3))); }
function minutes(h, mm, ap) { h = +h; if (ap) { ap = ap.toLowerCase(); if (h > 12) return null; if (ap === "pm" && h < 12) h += 12; if (ap === "am" && h === 12) h = 0; } const v = h * 60 + +(mm ?? 0); return h > 24 || +(mm ?? 0) > 59 || v > 1440 ? null : v; }

function read(text, today, shown) {
    let s = " " + text + " ", d = null, start = null, end = null, again = "", early = 10, length = null, r, found = false;
    const cut = x => { s = s.slice(0, x.index) + " " + s.slice(x.index + x[0].length); found = true; };
    const find = p => new RegExp("(?:^|\\s)" + p + "(?=[\\s,.;!]|$)", "i").exec(s);
    if ((r = find("remind(?: me)? (\\d+)\\s*(m|min|minutes?|h|hours?) before"))) { early = +r[1] * (r[2][0].toLowerCase() === "h" ? 60 : 1); cut(r); }
    if ((r = find("every " + w))) { again = "week"; const n = (dayOf(r[1]) - today.getDay() + 7) % 7; d = D.day(today.getFullYear(), today.getMonth(), today.getDate() + n); cut(r); }
    else if ((r = find("(?:every (day|week|month|year)|(daily|weekly|monthly|yearly))"))) { again = r[1]?.toLowerCase() ?? ({ daily: "day", weekly: "week", monthly: "month", yearly: "year" })[r[2].toLowerCase()]; cut(r); }
    else if (find("birthday")) again = "year";
    if (!d) {
        const at = (y, mm, n) => { let x = D.day(y ?? today.getFullYear(), mm, n); if (x.getMonth() !== mm) return null; if (y === null && D.number(x) < D.number(today)) x = D.day(today.getFullYear() + 1, mm, n); return x; };
        if ((r = find("(?:on )?(?:the )?(\\d{1,2})(?:st|nd|rd|th)?(?: of)? " + m + "(?: (\\d{4}))?"))) { d = at(r[3] ? +r[3] : null, monthOf(r[2]), +r[1]); if (d) cut(r); }
        else if ((r = find("(?:on )?" + m + " (\\d{1,2})(?:st|nd|rd|th)?(?:,? (\\d{4}))?(?![:.]\\d)"))) { d = at(r[3] ? +r[3] : null, monthOf(r[1]), +r[2]); if (d) cut(r); }
        else if ((r = find("(?:on )?(\\d{1,2}) " + e)) || (r = find("(?:on )?" + e + " (\\d{1,2})"))) {
            const n = +(/^\d/.test(r[1]) ? r[1] : r[2]), name = (/^\d/.test(r[1]) ? r[2] : r[1]).toLowerCase();
            for (let k = 0; k < 370; k++) { const x = D.day(today.getFullYear(), today.getMonth(), today.getDate() + k), p = D.ethiopian(x).split(" "); if (+p[0] === n && p[1].toLowerCase() === name) { d = x; cut(r); break; } }
        }
        else if ((r = find("(today|tonight|tomorrow|day after tomorrow)"))) { const k = r[1].toLowerCase(); d = D.day(today.getFullYear(), today.getMonth(), today.getDate() + (k === "tomorrow" ? 1 : k.startsWith("day") ? 2 : 0)); if (k === "tonight") start = 1200; cut(r); }
        else if ((r = find("in (\\d+|a) (day|week|month)s?"))) { const n = r[1] === "a" ? 1 : +r[1]; d = r[2].toLowerCase() === "month" ? D.addMonths(today, n) : D.day(today.getFullYear(), today.getMonth(), today.getDate() + n * (r[2].toLowerCase() === "week" ? 7 : 1)); cut(r); }
        else if ((r = find("(?:on )?(next |this )?" + w))) { let n = (dayOf(r[2]) - today.getDay() + 7) % 7; if (r[1]?.trim().toLowerCase() === "next") n += n === 0 ? 7 : n < 7 - (today.getDay() + 6) % 7 ? 7 : 0; d = D.day(today.getFullYear(), today.getMonth(), today.getDate() + n); cut(r); }
    }
    if ((r = find("for (\\d+(?:\\.\\d+)?)\\s*(m|min|minutes?|h|hrs?|hours?)"))) { length = Math.round(+r[1] * (r[2][0].toLowerCase() === "h" ? 60 : 1)); cut(r); }
    // 13-15, 9:00 to 10:30, at 13, 13:00, 1pm
    if ((r = find("(?:from |at )?" + t + "\\s*(?:-|–|to|until|till)\\s*" + t))) {
        const b = minutes(r[4], r[5], r[6]); let a = minutes(r[1], r[2], r[3] ?? r[6]);
        if (a !== null && b !== null && a > b && r[6]) a = minutes(r[1], r[2]);
        if (a !== null && b !== null && b > a) { start = a; end = b; cut(r); }
    }
    if (end === null && ((r = find("(?:at |from )" + t)) || (r = find("(\\d{1,2})[:.](\\d{2})\\s*(am|pm)?")) || (r = find("(\\d{1,2})()\\s*(am|pm)")))) { const a = minutes(r[1], r[2] || 0, r[3]); if (a !== null && a < 1440) { start = a; cut(r); } }
    else if (end === null && (r = find("(noon|midday)"))) { start = 720; cut(r); }
    if (!d) d = shown ?? today;
    if (start !== null && end === null) end = Math.min(1440, start + (length ?? 60));
    let name = s.replace(/\s+/g, " ").replace(/\s+([,.;])/g, "$1").trim().replace(/(^| )(on|at|from|every)$/i, "").replace(/[,;]$/, "").trim();
    if (name) name = name[0].toUpperCase() + name.slice(1);
    return { name, day: iso(d), start, end, again, early, found };
}
function on(ev, d) {              // does it happen on that day?
    const f = day(ev.day), n = D.number(d) - D.number(f);
    if (n === 0) return !(ev.not ?? []).includes(ev.day);
    if (n < 0 || !ev.again || (ev.not ?? []).includes(iso(d))) return false;
    return ev.again === "day" || ev.again === "week" && n % 7 === 0 || ev.again === "month" && d.getDate() === f.getDate() || ev.again === "year" && d.getDate() === f.getDate() && d.getMonth() === f.getMonth();
}
function clock(x) { return String(Math.floor(x / 60) % 24).padStart(2, "0") + ":" + String(x % 60).padStart(2, "0"); }

// Six colours for plans: the one of the theme first, then five that can be told apart from it and from each other
function near(a, b) {
    let lab = c => {
        let f = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4), r = f(c.r), g = f(c.g), b = f(c.b), q = x => Math.cbrt(Math.max(0, x));
        let l = q(0.4122 * r + 0.5363 * g + 0.0515 * b), m = q(0.2119 * r + 0.6807 * g + 0.1074 * b), s = q(0.0883 * r + 0.2817 * g + 0.63 * b);
        return [0.2105 * l + 0.7936 * m - 0.0041 * s, 1.978 * l - 2.4286 * m + 0.4506 * s, 0.0259 * l + 0.7828 * m - 0.8087 * s];
    };
    let p = lab(a), q = lab(b);
    return 100 * Math.hypot(p[0] - q[0], p[1] - q[1], p[2] - q[2]);
}
function tones(accent) {
    let s = Math.max(0.5, Math.min(0.8, accent.hslSaturation + 0.1)), l = Math.max(0.6, Math.min(0.74, accent.hslLightness)), make = h => Qt.hsla(h, s, l, 1);
    let out = [0.02, 0.115, 0.46, 0.585, 0.78].map(make), k = 0;
    out.forEach((c, i) => { if (near(accent, c) < near(accent, out[k])) k = i; });
    if (near(accent, out[k]) < 11) {
        let rest = [accent].concat(out.filter((_, i) => i !== k)), room = c => Math.min(...rest.map(r => near(c, r)));
        out[k] = [0.3, 0.9, 0.69, 0.19, 0.06].map(make).reduce((a, b) => room(b) > room(a) ? b : a);
    }
    return [accent].concat(out);
}
