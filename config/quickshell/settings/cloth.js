.pragma library
// How a window bends: the same sums as Hyprland's own cloth, so the preview shows what the real windows do.
// Every point of a window hangs on its own spring; moving pushes it back, the middle further than the corners.

// Named mixes: [ripples, weight, creases]
const fabrics = [
    ["Cloth", [0, 1, false]], ["Rubber", [0.55, 0.7, false]], ["Jelly", [0.85, 1.15, false]],
    ["Water", [0.45, 2.2, false]], ["Honey", [0, 2.4, false]], ["Paper", [0.45, 0.9, true]]
];

// Keep the same as cloth() in ~/.config/hypr/motion.lua
function mix(speed, bend, swing, weight) {
    const one = (intensity, k, c) => {
        k = Math.min(1000, k * speed * speed); c = Math.min(c * speed, 80);
        const rest = Math.pow(c / 2 / Math.sqrt(k), 1 - swing) * Math.pow(0.12, swing);
        k /= weight * weight;
        return { intensity: bend > 0 ? Math.min(0.98, intensity * bend) : 0, k: k, c: 2 * Math.sqrt(k) * rest };
    };
    const silk = one(0.6, 900, 50), gust = one(0.95, 620, 42);
    silk.intensity = Math.min(silk.intensity, 0.9 / Math.pow(weight, 0.25));
    return { silk: silk, gust: gust };
}

// A spring moves the same way from wherever it starts: after t seconds, place and speed are
// [a * place + b * speed, c * place + d * speed]
function spring(k, c, t) {
    const g = c / 2, w = Math.sqrt(k), e = Math.exp(-g * t);
    if (Math.abs(g - w) < w * 0.0001) return [e * (1 + g * t), e * t, -e * g * g * t, e * (1 - g * t)];
    if (g < w) {
        const o = Math.sqrt(w * w - g * g), s = Math.sin(o * t) / o, q = Math.cos(o * t);
        return [e * (q + g * s), e * s, -e * w * w * s, e * (q - g * s)];
    }
    const r = Math.sqrt(g * g - w * w), a = -g + r, b = -g - r, x = Math.exp(a * t), y = Math.exp(b * t);
    return [(a * y - b * x) / (a - b), (x - y) / (a - b), a * b * (y - x) / (a - b), (a * x - b * y) / (a - b)];
}

// A sheet with n points along each side: dx, dy is how far each hangs behind
function sheet(n) {
    const zero = () => new Array(n * n).fill(0);
    return { n: n, dx: zero(), dy: zero(), vx: zero(), vy: zero() };
}
// The window went from box a to box b: [x, y, width, height]. grab: where a finger holds it, from 0 to 1
function push(m, a, b, intensity, grab) {
    const n = m.n, most = Math.max(16, Math.min(160, Math.min(b[2], b[3]) * 0.25));
    const l = b[0] - a[0], r = l + b[2] - a[2], t = b[1] - a[1], u = t + b[3] - a[3];
    const far = grab ? Math.max(0.001, Math.hypot(Math.max(grab[0], 1 - grab[0]), Math.max(grab[1], 1 - grab[1]))) : 1;
    if (l === 0 && r === 0 && t === 0 && u === 0) return;
    const sag = Array.from({ length: n }, (_, i) => 0.45 + 0.55 * Math.sin(i / (n - 1) * Math.PI));
    for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) {
        const U = x / (n - 1), V = y / (n - 1), i = y * n + x;
        const hold = intensity * (grab ? Math.min(1, Math.hypot(U - grab[0], V - grab[1]) / far) : 1);
        m.dx[i] -= hold * (l * sag[y] + l * (1 - U) + r * U);
        m.dy[i] -= hold * (t * sag[x] + t * (1 - V) + u * V);
        const long = Math.hypot(m.dx[i], m.dy[i]);
        if (long > most) { m.dx[i] *= most / long; m.dy[i] *= most / long; }
    }
}
// Lets it swing for t seconds; says how far from rest it still is
function swing(m, k, c, t) {
    const s = spring(k, c, t);
    let most = 0;
    for (let i = 0; i < m.dx.length; i++) {
        const x = m.dx[i], y = m.dy[i];
        m.dx[i] = s[0] * x + s[1] * m.vx[i]; m.vx[i] = s[2] * x + s[3] * m.vx[i];
        m.dy[i] = s[0] * y + s[1] * m.vy[i]; m.vy[i] = s[2] * y + s[3] * m.vy[i];
        most = Math.max(most, Math.abs(m.dx[i]), Math.abs(m.dy[i]), Math.abs(m.vx[i]) * 0.03, Math.abs(m.vy[i]) * 0.03);
    }
    return most;
}
// Where the point (U, V) of box b is now
function at(m, b, U, V) {
    const n = m.n, x = Math.min(n - 2, Math.floor(U * (n - 1))), y = Math.min(n - 2, Math.floor(V * (n - 1)));
    const p = U * (n - 1) - x, q = V * (n - 1) - y, i = y * n + x;
    const in4 = d => (d[i] * (1 - p) + d[i + 1] * p) * (1 - q) + (d[i + n] * (1 - p) + d[i + n + 1] * p) * q;
    return [b[0] + b[2] * U + in4(m.dx), b[1] + b[3] * V + in4(m.dy)];
}

// The line on a fabric's button: how far a window swings over one second, from -1 to 1
function trace(fabric, points) {
    const cloth = mix(1, 1, fabric[0], fabric[1]).gust, steps = 240, all = [];
    const go = spring(1100, 66, 1 / steps), s = spring(cloth.k, cloth.c, 1 / steps);
    let place = -1, speed = 0, d = 0, v = 0, most = 0;
    for (let i = 0; i <= steps; i++) {
        all.push(d);
        most = Math.max(most, Math.abs(d));
        const next = go[0] * place + go[1] * speed;
        speed = go[2] * place + go[3] * speed;
        d += next - place; place = next;
        const old = d;
        d = s[0] * old + s[1] * v; v = s[2] * old + s[3] * v;
    }
    return Array.from({ length: points }, (_, i) => all[Math.round(i * steps / (points - 1))] / most);
}
