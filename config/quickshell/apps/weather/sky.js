.pragma library
// What the weather numbers mean, in words and in the picture
const rad = Math.PI / 180;
// How high the sun is (sine, -1 to 1) and its hour angle, at a place and a moment
function sun(ms, lat, lon) {
    const d = ms / 864e5 + 2440587.5 - 2451545, g = (357.529 + 0.98560028 * d) * rad, q = 280.459 + 0.98564736 * d;
    const l = (q + 1.915 * Math.sin(g) + 0.02 * Math.sin(2 * g)) * rad, e = 23.439 * rad;
    const dec = Math.asin(Math.sin(e) * Math.sin(l)), ra = Math.atan2(Math.cos(e) * Math.sin(l), Math.cos(l));
    let ha = ((18.697374558 + 24.06570982441908 * d) * 15 + lon) * rad - ra;
    ha = Math.atan2(Math.sin(ha), Math.cos(ha));
    return { alt: Math.sin(lat * rad) * Math.sin(dec) + Math.cos(lat * rad) * Math.cos(dec) * Math.cos(ha), ha, dec: dec / rad, lon: ((ra / rad - (18.697374558 + 24.06570982441908 * d) * 15) % 360 + 540) % 360 - 180 };
}
function moon(ms) { return ((ms / 864e5 + 2440587.5 - 2451550.1) / 29.530588853 % 1 + 1) % 1; }
function kind(code) {
    if (code >= 95) return "storm";
    if (code >= 71 && code <= 77 || code === 85 || code === 86) return "snow";
    if (code >= 51 && code <= 67 || code >= 80 && code <= 82) return "rain";
    if (code === 45 || code === 48) return "fog";
    return code >= 3 ? "cloud" : code === 2 ? "part" : "clear";
}
function word(h, dark) {
    const c = h.code;
    if (c >= 95) return "Thunderstorm";
    if (c === 85 || c === 86) return "Snow showers";
    if (c >= 71 && c <= 77) return c === 71 ? "Light snow" : c === 75 ? "Heavy snow" : "Snow";
    if (c === 56 || c === 57 || c === 66 || c === 67) return "Freezing rain";
    if (c >= 51 && c <= 55) return "Drizzle";
    if (c >= 80 && c <= 82) return c === 82 ? "Heavy showers" : "Showers";
    if (c >= 61 && c <= 65) return c === 61 ? "Light rain" : c === 65 ? "Heavy rain" : "Rain";
    if (c === 45 || c === 48) return "Fog";
    return c === 3 ? "Cloudy" : c === 2 ? "Some clouds" : dark ? "Clear night" : c === 1 ? "Mostly sunny" : "Sunny";
}
const wet = h => ["rain", "snow", "storm"].includes(kind(h.code)) && (h.rain >= 0.1 || h.snow > 0);
// One sentence that is worth knowing: when it changes, and what to take along
function advice(hours, i, clock) {
    const now = hours[i]; if (!now) return "";
    const what = kind(now.code) === "snow" ? "Snow" : "Rain", day = k => k - i > 20 ? null : clock(hours[k].at);
    if (wet(now)) {
        let k = i + 1; while (k < hours.length && (wet(hours[k]) || hours[k + 1] && wet(hours[k + 1]))) k++;
        if (k - i > 14) return what + (what === "Snow" ? " for the rest of the day. Dress warmly." : " for the rest of the day. Take an umbrella.");
        return hours[k] ? what + " until about " + clock(hours[k].at) + "." : what + " for now.";
    }
    for (let k = i + 1; k < Math.min(hours.length, i + 15); k++) if (wet(hours[k])) {
        const w = kind(hours[k].code) === "snow" ? "Snow" : "Rain", h = k - i;
        return h <= 1 ? w + " within the hour." : w + " from about " + clock(hours[k].at) + (w === "Rain" ? ". Take an umbrella." : ". Dress warmly.");
    }
    if (now.wind >= 45) return "Strong wind. Hold on to your hat.";
    if (now.feels <= 2) return "Dry, but cold. Dress warmly.";
    if (now.feels >= 31) return "Dry and hot. Drink enough water.";
    return "It stays dry for now.";
}

// Where people think in Fahrenheit and miles. An own choice goes first; without a town the computer's language decides
function warm(kept, imperial) {
    if (kept?.unit) return kept.unit === "f";
    let land = kept?.place?.country;
    return land ? ["United States", "Puerto Rico", "Guam", "Bahamas", "The Bahamas", "Cayman Islands", "Palau", "Micronesia", "Federated States of Micronesia", "Marshall Islands", "Liberia", "American Samoa", "U.S. Virgin Islands", "United States Virgin Islands", "Northern Mariana Islands"].includes(land) : imperial;
}
