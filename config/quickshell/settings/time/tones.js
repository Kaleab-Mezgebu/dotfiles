.pragma library
// Six soft tones from the accent of the theme, equally calm and always apart from each other; the last one is for "others"
function hue(c) {
    let f = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4), r = f(c.r), g = f(c.g), b = f(c.b);
    let l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b), m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b), s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    return Math.atan2(0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s, 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s) * 180 / Math.PI;
}
function make(L, C, h) {
    let a = C * Math.cos(h * Math.PI / 180), b = C * Math.sin(h * Math.PI / 180), l = Math.pow(L + 0.3963377774 * a + 0.2158037573 * b, 3), m = Math.pow(L - 0.1055613458 * a - 0.0638541728 * b, 3), s = Math.pow(L - 0.0894841775 * a - 1.291485548 * b, 3);
    let g = v => { v = Math.max(0, Math.min(1, v <= 0.0031308 ? 12.92 * v : 1.055 * Math.pow(v, 1 / 2.4) - 0.055)); return Math.round(v * 255).toString(16).padStart(2, "0"); };
    return "#" + g(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s) + g(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s) + g(-0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s);
}
function tones(accent, light) {
    let h = hue(accent), far = (a, b) => Math.abs(((a - b) % 360 + 540) % 360 - 180), hues = [h];
    for (let gap = 52; hues.length < 5; gap -= 6)
        for (let q of [75, h + 52, h - 62, 18, 300, 190, 145, 250]) if (hues.length < 5 && hues.every(x => far(x, q) >= gap)) hues.push(q);
    let near = far(h, 75), third = (hues[2] % 360 + 360) % 360;
    let L = [near > 30 && near < 75 ? 0.70 : 0.80, 0.84, third > 150 && third < 210 && h < 160 ? 0.60 : 0.69, 0.76, 0.72], C = [0.085, 0.075, 0.09, 0.075, 0.09];
    return hues.map((q, i) => make(L[i] - (light ? 0.14 : 0), C[i] + (light ? 0.02 : 0), q)).concat(make(light ? 0.62 : 0.60, 0.022, h));
}
