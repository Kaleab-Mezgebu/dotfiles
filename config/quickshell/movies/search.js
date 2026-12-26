.pragma library
// Finds films and episodes from what you type, forgiving typos:
// "saul", "game of throns", "got s3e4", "witcher 2x5", "kingsroad", "saul season 2"

const FILLER = new Set(["a", "an", "and", "the", "of", "in", "on", "at", "to", "i", "my", "did", "do", "was", "where", "what", "stop", "stopped", "stoped",
    "continue", "resume", "play", "watch", "watching", "movie", "film", "series", "show", "episode", "season", "ep"]);

function words(s) {                     // Qt's JavaScript has no \p{L}, so letters are recognised by hand
    let out = "";
    for (let c of s.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f'’`]/g, ""))
        out += /[0-9]/.test(c) || c !== c.toUpperCase() || c.charCodeAt(0) > 0x2fff || /[\u0590-\u1fff]/.test(c) ? c : " ";
    return out.split(" ").filter(w => w);
}

// How many letters are wrong, when `typed` may still be unfinished
function wrong(typed, word) {
    let n = typed.length, m = word.length, before = null, row = Array.from({ length: m + 1 }, (_, j) => j);
    for (let i = 1; i <= n; i++) {
        let next = [i];
        for (let j = 1; j <= m; j++) {
            next[j] = Math.min(row[j] + 1, next[j - 1] + 1, row[j - 1] + (typed[i - 1] === word[j - 1] ? 0 : 1));
            if (before && j > 1 && typed[i - 1] === word[j - 2] && typed[i - 2] === word[j - 1]) next[j] = Math.min(next[j], before[j - 2] + 1);
        }
        before = row;
        row = next;
    }
    return n >= 4 ? Math.min(...row.slice(Math.max(0, n - 1))) : row[m];
}

function match(typed, target) {         // 0 to 1
    let best = 0;
    for (let w of target) {
        if (w === typed) return 1;
        if (w.startsWith(typed)) best = Math.max(best, 0.9);
        else if (typed.length >= 3 && w.includes(typed)) best = Math.max(best, 0.7);
        else if (typed.length >= 3 && w.length >= 3) {
            let e = wrong(typed, w), allowed = typed.length >= 7 ? 2 : typed.length >= 4 ? 1 : 0;
            if (e <= allowed) best = Math.max(best, 0.65 - e * 0.1);
        }
    }
    return best;
}

function initials(name) { return words(name).map(w => w[0]).join(""); }

function prepare(library) {
    for (let t of library) {
        t.names = words(t.name + " " + (t.year ?? ""));
        t.names.push(initials(t.name), t.names.join(""));
        t.others = words(t.also.join(" "));
        for (let i of t.items) i.search = words(i.title);
    }
    return library;
}

function find(library, text) {
    let found = search(library, text), last = text.trim().match(/^(.*\S)\s+([a-z]+)$/i);
    // Halfway through typing "season" or "episode"
    if (!found.length && last && ["season", "episode"].some(w => w.startsWith(last[2].toLowerCase()))) found = search(library, last[1]);
    return found;
}

// Gives
function search(library, text) {          // [{ title, index, episode }], best first; episode: that one was asked for
    let season = null, number = null;
    let rest = text.toLowerCase()
        .replace(/\bs(?:eason)?\s*(\d{1,2})\s*[,.-]?\s*e(?:p(?:isode)?)?\s*(\d{1,3})\b|\b(\d{1,2})\s*x\s*(\d{1,3})\b/, (m, a, b, c, d) => {
            season = +(a ?? c); number = +(b ?? d); return " ";
        });
    if (season === null) rest = rest.replace(/\bs(?:eason)?\s*(\d{1,2})(?:\s*e(?:p(?:isode)?)?)?(?=\s|$)/, (m, a) => { season = +a; return " "; });
    if (number === null) rest = rest.replace(/\be(?:p(?:isode)?)?\s*(\d{1,3})\b/, (m, a) => { number = +a; return " "; });
    let typed = words(rest), useful = typed.filter(w => !FILLER.has(w));
    if (useful.length) typed = useful;
    else if (season !== null || number !== null) typed = [];

    let found = [];
    library.forEach((t, order) => {
        let recent = t.at ? 0.02 : 0;
        let byName = typed.map(w => Math.max(match(w, t.names), 0.5 * match(w, t.others)));
        let nameScore = typed.length ? byName.reduce((a, b) => a + b, 0) / typed.length : 0.5;
        if (byName.every(s => s > 0)) {
            if (season === null && number === null) {
                found.push({ title: t, index: t.now, score: nameScore + recent, order });
            } else if (t.series) {
                let current = t.items[t.now].season;
                let fits = t.items.map((x, i) => i).filter(i => (season === null || t.items[i].season === season) && (number === null || t.items[i].number === number));
                // A whole season: start with the episode you are at, or its first
                let start = number === null && fits.includes(t.now) ? fits.indexOf(t.now) : 0;
                if (season === null) fits.sort((a, b) => (t.items[b].season === current) - (t.items[a].season === current) || a - b);
                fits.slice(start).concat(fits.slice(0, start)).forEach((i, n) => found.push({ title: t, index: i, score: nameScore + recent - n * 0.0001, order, episode: true }));
            }
        }
        if (!typed.length || !t.series) return;
        t.items.forEach((x, i) => {
            if ((season !== null && x.season !== season) || (number !== null && x.number !== number)) return;
            let own = typed.map(w => match(w, x.search));
            if (!typed.every((w, k) => own[k] > 0 || byName[k] > 0) || !own.some((s, k) => s > 0.4 && byName[k] < 0.5)) return;
            let score = own.reduce((a, s, k) => a + Math.max(s, byName[k]), 0) / typed.length;
            found.push({ title: t, index: i, score: score - 0.04 + recent, order, episode: true });
        });
    });
    let seen = new Set();
    found.sort((a, b) => b.score - a.score || a.order - b.order);
    let least = found.length ? found[0].score - 0.35 : 0;       // no guesses when something really matches
    return found.filter(f => { let k = f.title.key + "|" + f.index; return f.score > least && !seen.has(k) && seen.add(k); }).slice(0, 40);
}
