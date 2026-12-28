.pragma library
// Date sums for the clock panel. Days are always local dates at noon, so clock changes can't shift them.

const ETHIOPIAN = ["Meskerem", "Tikimt", "Hidar", "Tahsas", "Tir", "Yekatit", "Megabit",
                   "Miyazya", "Ginbot", "Sene", "Hamle", "Nehase", "Pagume"];

function day(y, m, d) { return new Date(y, m, d, 12); }
function same(a, b) { return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate(); }
function number(d) { return Math.round(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()) / 864e5); }

function addMonths(d, n) {              // 31 January + 1 month is the last day of February
    const last = new Date(d.getFullYear(), d.getMonth() + n + 1, 0, 12).getDate();
    return day(d.getFullYear(), d.getMonth() + n, Math.min(d.getDate(), last));
}

// The six weeks shown for a month; `first` is the weekday a week starts on (0 is Sunday)
function grid(y, m, first) {
    const lead = (day(y, m, 1).getDay() - first + 7) % 7;
    return Array.from({ length: 42 }, (_, i) => day(y, m, 1 - lead + i));
}

function week(d) {                      // ISO week number
    const thursday = day(d.getFullYear(), d.getMonth(), d.getDate() + 3 - (d.getDay() + 6) % 7);
    return 1 + Math.floor((number(thursday) - number(day(thursday.getFullYear(), 0, 1))) / 7);
}

function ethiopian(d) {
    const n = number(d) + 2440588 - 1723856, r = n % 1461;
    const days = r % 365 + 365 * Math.floor(r / 1460);
    const year = 4 * Math.floor(n / 1461) + Math.floor(r / 365) - Math.floor(r / 1460);
    return (days % 30 + 1) + " " + ETHIOPIAN[Math.floor(days / 30)] + " " + year;
}

function distance(d, today) {
    const n = number(d) - number(today), a = Math.abs(n);
    if (n === 0) return "Today";
    if (n === 1) return "Tomorrow";
    if (n === -1) return "Yesterday";
    return n > 0 ? "In " + a + " days" : a + " days ago";
}

function left(ms) {                     // 4:59, 1:02:03
    const s = Math.ceil(ms / 1000), h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60;
    const two = x => String(x).padStart(2, "0");
    return h ? h + ":" + two(m) + ":" + two(s % 60) : m + ":" + two(s % 60);
}
