.pragma library
// Works out what a line means: "200 + 10%", "5 km in miles", "days until 7 jan", "15% off 80", "sin(30)".
// read() cuts a line into pieces, work() gives the answer, curve() the function in a line with an x.

const UNITS = {};
function unit(dim, list) { for (const [names, f, show, off] of list) { const u = { dim, f, show: show ?? names.split(" ")[0], off: off ?? 0 }; for (const n of names.split(" ")) UNITS[n] = u; } }
unit("length", [["mm millimeter millimeters millimetre millimetres", 0.001], ["cm centimeter centimeters centimetre centimetres", 0.01], ["m meter meters metre metres", 1], ["km kilometer kilometers kilometre kilometres", 1000],
    ["inch inches", 0.0254, "in"], ["ft foot feet", 0.3048], ["yd yard yards", 0.9144], ["mi mile miles", 1609.344]]);
unit("mass", [["mg", 1e-6], ["g gram grams", 0.001], ["kg kilo kilos kilogram kilograms", 1], ["t ton tons tonne tonnes", 1000], ["oz ounce ounces", 0.028349523125], ["lb lbs pound pounds", 0.45359237], ["stone", 6.35029318]]);
unit("volume", [["ml milliliter millilitres", 0.001], ["cl", 0.01], ["dl", 0.1], ["l liter liters litre litres", 1], ["tsp teaspoon teaspoons", 0.00492892159375], ["tbsp tablespoon tablespoons", 0.01478676478125], ["cup cups", 0.2365882365], ["pint pints", 0.473176473], ["gal gallon gallons", 3.785411784]]);
unit("time", [["ms", 0.001], ["s sec secs second seconds", 1], ["min mins minute minutes", 60], ["h hr hrs hour hours", 3600], ["days day", 86400], ["weeks week", 604800], ["months month", 2629746], ["years year", 31556952]]);
unit("data", [["bit bits", 0.125], ["b byte bytes", 1, "B"], ["kb", 1e3, "KB"], ["mb", 1e6, "MB"], ["gb", 1e9, "GB"], ["tb", 1e12, "TB"], ["kib", 1024, "KiB"], ["mib", 1048576, "MiB"], ["gib", 1073741824, "GiB"]]);
unit("speed", [["km/h kmh kph", 1 / 3.6], ["m/s", 1], ["mph", 0.44704], ["knots knot", 0.514444]]);
unit("area", [["cm² cm2", 1e-4], ["m² m2 sqm", 1], ["km² km2", 1e6], ["ha hectare hectares", 1e4], ["acre acres", 4046.8564224], ["ft² ft2 sqft", 0.09290304]]);
unit("temperature", [["°c c celsius", 1, "°C", 273.15], ["°f f fahrenheit", 5 / 9, "°F", 459.67], ["kelvin", 1, "K"]]);
unit("angle", [["° deg degrees degree", 1, "°"], ["rad radians", 180 / Math.PI]]);
const MONTHS = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"];
const DAYS = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"];
const LONGMONTHS = "january february march april may june july august september october november december".split(" ");
const LONGDAYS = "sunday monday tuesday wednesday thursday friday saturday".split(" ");
function month(w) { w = w.toLowerCase(); const i = LONGMONTHS.indexOf(w); return i >= 0 ? i : w === "sept" ? 8 : MONTHS.indexOf(w); }
function weekday(w) { w = w.toLowerCase(); const i = LONGDAYS.indexOf(w); return i >= 0 ? i : ["tues", "thur", "thurs"].includes(w) ? (w === "tues" ? 2 : 4) : DAYS.indexOf(w); }
const rad = Math.PI / 180;
const FUNCS = { sqrt: Math.sqrt, root: Math.sqrt, cbrt: Math.cbrt, abs: Math.abs, round: Math.round, floor: Math.floor, ceil: Math.ceil, ln: Math.log, log: Math.log10, exp: Math.exp,
    sin: a => snap(Math.sin(a * rad)), cos: a => snap(Math.cos(a * rad)), tan: a => Math.abs(Math.cos(a * rad)) < 1e-12 ? NaN : snap(Math.tan(a * rad)), asin: a => Math.asin(a) / rad, acos: a => Math.acos(a) / rad, atan: a => Math.atan(a) / rad };
function snap(v) { return Math.abs(v) < 1e-15 ? 0 : v; }

// ---- Pieces ----
function read(text) {
    const out = [], re = /(\d[\d,]*\.?\d*(?:e[+-]?\d+(?![a-z]))?|\.\d+)|(#\d+)|(km\/h|m\/s|°[cf]?|[a-zµà-öø-ÿ\u1200-\u137f][\wà-öø-ÿ\u1200-\u137f]*[²³]?)|(\*\*|[-+*\/^()=%!×÷−√πx·:])|(\s+)|(.)/gi;
    let m;
    while ((m = re.exec(text))) {
        const s = m.index, e = s + m[0].length;
        if (m[1]) {
            // "1,234" is a thousand and more; "3," is a three and a comma
            let t = m[1].replace(/,+$/, "");
            re.lastIndex = s + t.length;
            out.push({ t: "num", s, e: s + t.length, v: parseFloat(t.replace(/,/g, "")), text: t });
        }
        else if (m[2]) out.push({ t: "ref", s, e, v: +m[2].slice(1), text: m[2] });
        else if (m[3]) out.push({ t: m[3].toLowerCase() === "x" ? "x" : m[3] === "π" ? "op" : "word", s, e, text: m[3] });
        else if (m[4]) out.push({ t: "op", s, e, text: ({ "×": "*", "·": "*", "÷": "/", ":": "/", "−": "-", "**": "^" })[m[4]] ?? m[4] });
        else if (m[6]) out.push({ t: "bad", s, e, text: m[6] });
    }
    // "3 x 4" means times; "3x" and "x + 1" mean the x of a curve
    for (let i = 0; i < out.length; i++) if (out[i].t === "x") {
        const a = out[i - 1], b = out[i + 1];
        if (a && b && ["num", "ref"].includes(a.t) && ["num", "ref"].includes(b.t)) out[i] = { t: "op", s: out[i].s, e: out[i].e, text: "*" };
    }
    return out;
}
function hasX(text) { return read(text).some(t => t.t === "x"); }

// ---- Answers: { n, u } a number with a unit, { n, pct } a percentage, { d } a day, { say } a word ----
const wrong = why => { throw new Error(why); };
function num(n, u) { return { n, u: u ?? null }; }
function plain(a) { if (a.d) wrong("a day is not a number"); return a.pct ? a.n / 100 : a.n; }
function day(d, n) { return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n, 12); }
function dayNumber(d) { return Math.round(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()) / 864e5); }

function add(a, b, sign) {
    if (a.d && b.d) { if (sign > 0) wrong("two days can't be added"); return num(dayNumber(a.d) - dayNumber(b.d), UNITS.days); }
    if (a.d) {
        const n = sign * b.n;
        if (b.u === UNITS.months || b.u === UNITS.years) { const mm = Math.round(n * (b.u === UNITS.years ? 12 : 1)), last = new Date(a.d.getFullYear(), a.d.getMonth() + mm + 1, 0).getDate(); return { d: new Date(a.d.getFullYear(), a.d.getMonth() + mm, Math.min(last, a.d.getDate()), 12) }; }
        if (b.u && b.u.dim !== "time") wrong("that is not a time");
        return { d: day(a.d, Math.round(b.u ? n * b.u.f / 86400 : n)) };
    }
    if (b.d) { if (sign > 0) return add(b, a, 1); wrong("a day can't be taken away"); }
    if (b.pct && !a.pct) return num(a.n * (1 + sign * b.n / 100), a.u);
    if (a.pct && b.pct) return { n: a.n + sign * b.n, pct: true };
    if (a.u && b.u) {
        if (a.u.dim !== b.u.dim) wrong(a.u.dim + " and " + b.u.dim + " don't add up");
        if (a.u.dim === "temperature") return num(a.n + sign * b.n * b.u.f / a.u.f, a.u);
        return num(a.n + sign * b.n * b.u.f / a.u.f, a.u);
    }
    return num(plain(a) + sign * plain(b), a.u ?? b.u);
}
function times(a, b) {
    if (a.u && b.u) {
        const len = a.u.dim === "length" && b.u.dim === "length", v = a.n * a.u.f * b.n * b.u.f;
        if (len) return num(v, UNITS["m²"]);
        const sp = a.u.dim === "speed" ? [a, b] : [b, a];
        if (sp[0].u.dim === "speed" && sp[1].u.dim === "time") return num(v / 1000, UNITS.km);
        wrong("those units don't multiply");
    }
    return num(plain(a) * plain(b), a.u ?? b.u);
}
function divide(a, b) {
    if (a.u && b.u) {
        if (a.u.dim === b.u.dim) return num(a.n * a.u.f / (b.n * b.u.f));
        if (a.u.dim === "length" && b.u.dim === "time") return num(a.n * a.u.f / (b.n * b.u.f) * 3.6, UNITS["km/h"]);
        if (a.u.dim === "length" && b.u.dim === "speed") return num(a.n * a.u.f / (b.n * b.u.f) / 3600, UNITS.h);
        wrong("those units don't divide");
    }
    if (b.u) wrong("only a number there");
    return num(plain(a) / plain(b), a.u);
}
function convert(a, u) {
    if (a.d) wrong("a day has no unit");
    if (!a.u) return num(plain(a), u);
    if (a.u.dim !== u.dim) wrong(a.u.dim + " can't become " + u.dim);
    if (u.dim === "temperature") return num((a.n + a.u.off) * a.u.f / u.f - u.off, u);
    return num(a.n * a.u.f / u.f, u);
}

// ---- Reading a line from left to right. Each piece becomes a function of { x, names, lines, today } ----
function parse(text) {
    const all = read(text);
    let i = 0;
    const peek = (n = 0) => all[i + n], op = s => peek()?.t === "op" && peek().text === s, word = (...w) => peek()?.t === "word" && w.includes(peek().text.toLowerCase());
    if (all.some(t => t.t === "bad")) wrong("?");
    let name = null;
    if (all.length > 1 && all[0].t === "word" && all[1].t === "op" && all[1].text === "=" && !UNITS.hasOwnProperty("=")) { name = all[0].text; i = 2; }

    function unitAt(n) { const t = peek(n); return t?.t === "word" && UNITS.hasOwnProperty(t.text.toLowerCase()) ? UNITS[t.text.toLowerCase()] : null; }
    function expr() {
        let a = term();
        for (;;) {
            if (op("+") || op("-")) { const s = all[i++].text === "+" ? 1 : -1, l = a, r = term(); a = c => add(l(c), r(c), s); }
            else if (word("plus", "minus", "and")) { const s = all[i++].text.toLowerCase() === "minus" ? -1 : 1, l = a, r = term(); a = c => add(l(c), r(c), s); }
            else if (word("in", "to", "as") && (unitAt(1) || peek(1)?.t === "word" && peek(1).text.toLowerCase() === "in")) { const u = unitAt(1) ?? UNITS.inch, l = a; i += 2; a = c => convert(l(c), u); }
            else if (word("split", "between", "shared")) { i++; while (word("by", "between", "with")) i++; const l = a, r = factor(); if (word("ways", "people", "friends")) i++; a = c => divide(l(c), r(c)); }
            else return a;
        }
    }
    function term() {
        let a = power();
        for (;;) {
            if (op("*") || op("/")) { const t = all[i++].text === "*", l = a, r = power(); a = c => t ? times(l(c), r(c)) : divide(l(c), r(c)); }
            else if (word("times", "x")) { i++; const l = a, r = power(); a = c => times(l(c), r(c)); }
            else if (word("per", "divided")) { i++; if (word("by")) i++; const l = a, r = power(); a = c => divide(l(c), r(c)); }
            else if (word("of")) { i++; const l = a, r = power(); a = c => times(l(c), r(c)); }
            else if (word("off")) { i++; const l = a, r = power(); a = c => { const p = l(c), v = r(c); return add(v, p, -1); }; }
            else if (word("on")) { i++; const l = a, r = power(); a = c => add(r(c), l(c), 1); }
            else if (word("mod")) { i++; const l = a, r = power(); a = c => num(plain(l(c)) % plain(r(c))); }
            // 2(3 + 4), 3x, 2 pi
            else if (op("(") || op("√") || op("π") || peek()?.t === "x" || peek()?.t === "word" && (FUNCS.hasOwnProperty(peek().text.toLowerCase()) || peek().text.toLowerCase() === "pi")) { const l = a, r = power(); a = c => times(l(c), r(c)); }
            else return a;
        }
    }
    function power() {
        if (op("-")) { i++; const r = power(); return c => { const v = r(c); return v.d ? wrong("?") : Object.assign({}, v, { n: -v.n }); }; }
        if (op("+")) { i++; return power(); }
        const a = after();
        if (op("^")) { i++; const r = power(); return c => { const b = a(c), v = Math.pow(plain(b), plain(r(c))); return b.u?.dim === "length" && plain(r(c)) === 2 ? num(b.n * b.u.f * b.n * b.u.f, UNITS["m²"]) : num(v); }; }
        return a;
    }
    function after() {
        let a = factor();
        for (;;) {
            if (op("%")) { i++; const l = a; a = c => ({ n: l(c).n, pct: true }); }
            else if (op("!")) { i++; const l = a; a = c => { const n = plain(l(c)); if (n < 0 || n % 1 || n > 170) wrong("only for whole numbers up to 170"); let f = 1; for (let k = 2; k <= n; k++) f *= k; return num(f); }; }
            else return a;
        }
    }
    function dateAfter(d, m) {             // day d of month m, with a year if one follows
        let y = null;
        if (peek()?.t === "num" && peek().v >= 1900 && peek().v < 2200 && peek().v % 1 === 0) y = all[i++].v;
        return c => {
            const now = c.today;
            let r = new Date(y ?? now.getFullYear(), m, d, 12);
            if (r.getMonth() !== m) wrong("there is no such day");
            if (y === null && dayNumber(r) < dayNumber(now)) r = new Date(now.getFullYear() + 1, m, d, 12);
            return { d: r };
        };
    }
    function factor() {
        const t = peek();
        if (!t) wrong("");
        if (t.t === "num") {
            i++;
            if (peek()?.t === "word" && month(peek().text) >= 0 && t.v >= 1 && t.v <= 31 && t.v % 1 === 0) { const m = month(all[i++].text); return dateAfter(t.v, m); }
            let u = unitAt(0);
            if (u && !(word("in"))) {
                i++;
                let parts = [[t.v, u]];
                // 3h 20m, 5 ft 11 in
                while (peek()?.t === "num" && (unitAt(1)?.dim === u.dim || u.dim === "time" && peek(1)?.text === "m" || u.dim === "length" && peek(1)?.text === "in") && u.dim !== "temperature") {
                    const w = peek(1).text.toLowerCase();
                    parts.push([peek().v, u.dim === "time" && w === "m" ? UNITS.min : w === "in" ? UNITS.inch : unitAt(1)]); i += 2;
                }
                const n = parts.reduce((s, p) => s + p[0] * p[1].f, 0) / u.f, both = parts.length > 1;
                return () => num(both ? n : t.v, u);
            }
            if (word("in") && (!peek(1) || peek(1).t === "op" || peek(1).t === "word" && ["in", "to", "as"].includes(peek(1).text.toLowerCase()) && peek(2))) { i++; return () => num(t.v, UNITS.inch); }
            return () => num(t.v);
        }
        if (t.t === "ref") { i++; return c => c.lines?.[t.v - 1] ?? wrong("line " + t.v + " has no answer"); }
        if (t.t === "x") { i++; return c => c.x === undefined ? wrong("x") : num(c.x); }
        if (op("(")) { i++; const a = expr(); if (op(")")) i++; else if (peek()) wrong("?"); return a; }
        if (op("√")) { i++; const a = power(); return c => num(Math.sqrt(plain(a(c)))); }
        if (op("π")) { i++; return () => num(Math.PI); }
        if (t.t === "word") {
            const w = t.text.toLowerCase();
            i++;
            if (FUNCS.hasOwnProperty(w)) { const a = power(); return c => { const v = a(c); if (["round", "floor", "ceil", "abs"].includes(w) && v.u) return num(FUNCS[w](v.n), v.u); return num(FUNCS[w](v.u?.dim === "angle" ? v.n * v.u.f : plain(v))); }; }
            if (w === "today" || w === "now") return c => ({ d: c.today });
            if (w === "tomorrow" || w === "yesterday") return c => ({ d: day(c.today, w === "tomorrow" ? 1 : -1) });
            if (w === "pi") return () => num(Math.PI);
            if (w === "ans" || w === "answer") return c => { for (let k = (c.lines?.length ?? 0) - 1; k >= 0; k--) if (c.lines[k]) return c.lines[k]; wrong("no answer yet"); };
            if (w === "dice") return c => num(1 + Math.floor((c.chance ?? Math.random()) * 6));
            if (w === "coin") return c => ({ say: (c.chance ?? Math.random()) < 0.5 ? "Heads" : "Tails" });
            if (["days", "weeks", "months"].includes(w) && word("until", "till", "to", "since", "from")) {
                const back = word("since", "from"); i++; const a = expr();
                return c => { const v = a(c); if (!v.d) wrong("which day?"); const n = (dayNumber(v.d) - dayNumber(c.today)) * (back ? -1 : 1); return num(back && n < 0 ? n + 0 : n / (w === "days" ? 1 : w === "weeks" ? 7 : 30.436875), UNITS[w]); };
            }
            if (month(w) >= 0 && peek()?.t === "num" && peek().v <= 31) { const d = all[i++].v; return dateAfter(d, month(w)); }
            if (w === "next") return factor();
            if (weekday(w) >= 0) return c => ({ d: day(c.today, (weekday(w) - c.today.getDay() + 6) % 7 + 1) });
            return c => { const k = Object.keys(c.names ?? {}).find(n => n.toLowerCase() === w); if (k === undefined) wrong("what is " + t.text + "?"); return c.names[k]; };
        }
        wrong("?");
    }
    const run = expr();
    if (i < all.length && !(op("=") && i === all.length - 1)) wrong("?");
    return { name, run };
}

function work(text, c) {
    if (!String(text).trim()) return { empty: true };
    try {
        const p = parse(text), v = p.run(Object.assign({ today: new Date() }, c));
        if (!v.d && !v.say && !isFinite(v.n)) return { why: isNaN(v.n) ? "no answer" : "endless", name: p.name };
        return { v, name: p.name, text: show(v) };
    } catch (e) { return { why: e.message }; }
}
// A line with an x: y for every x, or null
function curve(text, c) {
    try {
        const p = parse(text.replace(/^\s*y\s*=/i, "")), base = Object.assign({ today: new Date() }, c);
        const f = x => { base.x = x; try { const v = p.run(base); return v.d || v.say ? NaN : plain(v); } catch (e) { return NaN; } };
        for (const x of [-7.3, -1.1, 0.37, 1, 2.9, 8.1]) if (isFinite(f(x))) return f;
    } catch (e) { }
    return null;
}

// ---- Writing ----
function neat(n, places) {
    if (n === 0) return "0";
    const a = Math.abs(n);
    if (a >= 1e15 || a < 1e-6) { const [m, e] = n.toExponential(5).split("e"); return parseFloat(m) + " × 10" + sup(+e); }
    let s = String(parseFloat(n.toPrecision(12)));
    const most = places ?? (a >= 1000 ? 4 : a >= 1 ? 6 : 8);
    if ((s.split(".")[1] ?? "").length > most) s = String(parseFloat(n.toFixed(most)));
    if (s.includes("e")) s = n.toFixed(10).replace(/0+$/, "");
    const [w, f] = s.replace("-", "").split(".");
    return (n < 0 ? "−" : "") + w.replace(/\B(?=(\d{3})+$)/g, ",") + (f ? "." + f : "");
}
function sup(n) { return String(n).replace(/./g, c => c === "-" ? "⁻" : "⁰¹²³⁴⁵⁶⁷⁸⁹"[c]); }
function show(v) {
    if (v.say) return v.say;
    if (v.d) return LONGDAYS[v.d.getDay()].replace(/^./, c => c.toUpperCase()).slice(0, 3) + " " + v.d.getDate() + " " + LONGMONTHS[v.d.getMonth()].replace(/^./, c => c.toUpperCase()).slice(0, 3) + " " + v.d.getFullYear();
    if (v.pct) return neat(v.n) + "%";
    if (!v.u) return neat(v.n);
    // Hours and minutes read better than 3.33 h
    if (v.u === UNITS.h && Math.abs(v.n) < 1000 && v.n % 1) { const m = Math.round(Math.abs(v.n) * 60); return (v.n < 0 ? "−" : "") + (m >= 60 ? Math.floor(m / 60) + " h " : "") + (m % 60 ? m % 60 + " min" : ""); }
    const tail = v.u.show === "days" && Math.abs(v.n) === 1 ? "day" : v.u.show;
    return neat(v.n, 4) + (tail.startsWith("°") ? "" : " ") + tail;
}

// ---- Pulling a number: the next value of a written number after so many steps ----
function pull(text, steps, big) {
    const bare = text.replace(/,/g, ""), places = (bare.split(".")[1] ?? "").length, v = parseFloat(bare), a = Math.abs(v);
    const step = places ? Math.pow(10, -places) : a >= 100000 ? 1000 : a >= 10000 ? 100 : a >= 1000 ? 10 : a >= 200 ? 5 : 1;
    const n = Math.max(0, v + steps * step * (big ? 10 : 1)), s = (Math.round(n / step) * step).toFixed(places);
    return text.includes(",") || n >= 10000 && a >= 10000 && text.includes(",") ? s.replace(/^\d+/, w => w.replace(/\B(?=(\d{3})+$)/g, ",")) : s;
}
