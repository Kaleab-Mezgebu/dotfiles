#version 440
// A real candle: wax that glows from inside, a melted pool, drops that ran down, a flame with its blue foot, on a dark polished table.
// It is as tall as the time that is left.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; vec2 size; float time; float tall; float lit; float smoke; float sway; float mid; vec4 wax; vec4 warm; };
const float FOOT = 52.0, R = 37.0, RY = 7.6;
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { return noise(p) * 0.55 + noise(p * 2.1 + 7.0) * 0.3 + noise(p * 4.3 + 3.0) * 0.15; }
// The rim melted unevenly
float wave(float a) { return (noise(vec2(cos(a) * 1.1 + 4.0, sin(a) * 1.1 + 9.0)) - 0.5) * 9.0; }
float smax(float a, float b, float k) { float h = clamp(0.5 + 0.5 * (a - b) / k, 0.0, 1.0); return mix(b, a, h) + k * h * (1.0 - h); }
// How far the wax stands out: s goes round the candle, d is the depth under the rim
float bump(float s, float d) {
    float h = (fbm(vec2(s * 0.035, d * 0.012) + 5.0) - 0.5) * 2.6;
    for (int i = 0; i < 8; i++) {
        float k = float(i), at = -58.0 + k * 16.6 + (hash(vec2(k, 3.0)) - 0.5) * 11.0, len = min(tall * 0.86, 8.0 + 118.0 * pow(hash(vec2(k, 9.0)), 1.7)), w = 3.0 + 2.4 * hash(vec2(k, 5.0));
        float path = at + (noise(vec2(d * 0.03, k * 7.0)) - 0.5) * 5.0, t = clamp(d / max(len, 1.0), 0.0, 1.0);
        float wide = w * (1.15 - 0.42 * t + 0.62 * smoothstep(0.74, 1.0, t)), y = max(0.0, d - len); float q = length(vec2(s - path, y)) / wide;
        h = smax(h, sqrt(max(0.0, 1.0 - q * q)) * wide * 0.95, 1.6);
    }
    return h;
}
vec3 inside(float d) { return vec3(1.00 * exp(-d / 118.0), 0.72 * exp(-d / 84.0), 0.37 * exp(-d / 44.0)); }       // red light travels furthest through wax
vec4 over(vec4 a, vec4 b) { return b + a * (1.0 - b.a); }

vec4 candle(vec2 p, float top, float glow) {
    vec4 col = vec4(0.0); vec3 white = mix(vec3(0.93, 0.885, 0.80), wax.rgb, 0.30);
    float x = p.x / R, bow = sqrt(max(0.0, 1.0 - x * x)), af = atan(-bow, x), ab = atan(bow, x);
    float front = top - RY * bow + wave(af), back = top + RY * bow + wave(ab), low = FOOT - RY * 0.9 * bow;
    float th = asin(clamp(x, -1.0, 1.0)), s = th * R, d = max(0.0, front - p.y);
    // ---- The outside
    float h = bump(s, d), edge = R + bump(x > 0.0 ? 1.48 * R : -1.48 * R, d) * 0.7;
    float body = smoothstep(edge + 0.7, edge - 0.7, abs(p.x)) * smoothstep(low - 0.7, low + 0.7, p.y) * smoothstep(front + 0.8, front - 0.8, p.y);
    if (body > 0.002) {
        float e = 1.1, hs = bump(s + e, d) - h, hd = bump(s, d + e) - h; vec3 n = normalize(vec3(sin(th) - cos(th) * hs / e, hd / e, max(0.12, cos(th)) + sin(th) * hs / e));
        vec3 key = normalize(vec3(-0.62, 0.42, 0.66)), fill = normalize(vec3(0.8, 0.1, 0.4));
        float a = max(0.0, dot(n, key) * 0.75 + 0.25), b = max(0.0, dot(n, fill)); vec3 room = vec3(0.60, 0.66, 0.78) * (a * 0.52 + 0.075) + vec3(0.36, 0.30, 0.27) * b * 0.16;
        room = mix(room * vec3(1.62, 1.44, 1.18) + 0.06, room * 0.62, lit);
        vec3 skin = white * room; float thick = 1.0 - clamp(h, 0.0, 6.0) * 0.045;
        vec3 deep = inside(d * thick); float face = 0.50 + 0.50 * pow(bow, 0.8); deep *= face * (0.92 + 0.16 * fbm(p * 0.045)) * (0.84 + 0.16 * n.z);
        skin += deep * glow * 1.02; skin += vec3(1.0, 0.72, 0.42) * glow * max(0.0, n.y) * exp(-d / 46.0) * 0.55;                                   // light that falls over the rim
        float spec = pow(max(0.0, dot(n, normalize(key + vec3(0.0, 0.0, 1.0)))), 46.0); skin += vec3(0.86, 0.90, 1.0) * spec * 0.16; skin += vec3(1.0, 0.8, 0.55) * pow(max(0.0, dot(n, normalize(vec3(0.05, 0.85, 0.5)))), 24.0) * glow * exp(-d / 40.0) * 0.4;
        skin *= 1.0 - 0.45 * exp(-(p.y - low) / 7.0); skin *= 0.985 + 0.03 * hash(floor(p * 2.0));
        col = vec4(skin, 1.0) * body;
    }
    // ---- Into the melted top
    float ring = smoothstep(R + 0.6, R - 0.8, abs(p.x)) * smoothstep(front - 0.8, front + 0.8, p.y) * smoothstep(back + 0.8, back - 0.8, p.y);
    if (ring > 0.002) {
        float ri = R - 5.5, xi = p.x / ri, bi = sqrt(max(0.0, 1.0 - xi * xi)), level = top - 5.0; vec3 lip = white * mix(0.74, 0.20, lit) + vec3(1.0, 0.76, 0.46) * glow * 0.92;
        float near = front + 2.6 * bow + 0.6, far = back - 1.8;                                                                       // the thickness of the wall, near and far
        float hole = smoothstep(ri + 0.6, ri - 0.8, abs(p.x)) * smoothstep(near - 0.7, near + 0.7, p.y) * smoothstep(far + 0.6, far - 0.6, p.y);
        float pb = level + (RY - 1.6) * bi, wet = smoothstep(pb + 0.7, pb - 0.7, p.y); vec3 wall = white * mix(0.52, 0.12, lit) + vec3(1.0, 0.70, 0.36) * glow * (0.95 - 0.02 * abs(p.x));
        vec2 t = vec2(p.x, (p.y - level) * 4.2); float away = length(t); vec3 pool = white * mix(0.60, 0.10, lit) + vec3(1.0, 0.60, 0.24) * glow * (0.34 + 0.62 * exp(-away / 13.0));
        float mirror = exp(-pow((p.x - 1.2 * sin(p.y * 1.9 + time * 1.3)) / 3.2, 2.0)) * smoothstep(level + 1.5, level - 1.0, p.y); pool += vec3(1.0, 0.86, 0.58) * mirror * glow * 0.85;                  // the flame in the liquid wax
        pool += vec3(0.7, 0.8, 1.0) * 0.10 * smoothstep(0.80, 0.97, away / ri) * (1.0 - 0.6 * lit);
        vec3 c = mix(lip, mix(wall, pool, wet), hole); col = over(col, vec4(c, 1.0) * ring);
    }
    // ---- The wick: bent, burnt, with an ember
    float wy = (p.y - (top - 5.0)) / 19.0; if (wy > -0.1 && wy < 1.1) {
        float bend = 3.6 * wy * wy - 0.6 * wy, w = mix(1.55, 1.05, wy) + 0.25 * noise(vec2(p.y * 0.9, 2.0)); float a = smoothstep(w + 0.65, w - 0.45, abs(p.x - bend)) * smoothstep(-0.06, 0.02, wy) * smoothstep(1.03, 0.97, wy);
        vec3 c = mix(vec3(0.30, 0.22, 0.15) * (0.4 + glow), vec3(0.045, 0.038, 0.035), smoothstep(0.05, 0.4, wy)); float hot = max(lit, smoke * 0.9); c += vec3(1.0, 0.33, 0.07) * hot * smoothstep(0.62, 1.0, wy) * (0.75 + 0.25 * noise(vec2(time * 5.0, p.y * 0.6)));
        col = over(col, vec4(c, 1.0) * a);
    }
    return col;
}

void main() {
    vec2 p = (qt_TexCoord0 - vec2(mid, 1.0)) * size; p.y = -p.y; float top = FOOT + tall;
    // The air is never quite still
    float breath = 0.93 + 0.07 * noise(vec2(time * 2.1, 1.0)) - 0.09 * smoothstep(0.80, 1.0, noise(vec2(time * 1.3, 7.0))) * noise(vec2(time * 13.0, 4.0)), glow = lit * breath;
    vec2 fire = vec2(sway * 7.0, top + 46.0); vec4 col = vec4(0.0);
    // ---- Light on the wall and on the table
    float d = length((p - fire) * vec2(1.0, 0.95)), wall = (exp(-d / 74.0) * 0.30 + exp(-d / 210.0) * 0.20 + exp(-d / 520.0) * 0.07) * glow; wall *= 0.94 + 0.12 * fbm(p * 0.006 + 2.0);
    col = vec4(warm.rgb * vec3(1.0, 0.90, 0.80) * wall, wall * 0.55);
    float floor1 = smoothstep(FOOT + 9.0, FOOT + 3.0, p.y);
    if (floor1 > 0.0) {
        col *= 1.0 - 0.35 * floor1; vec2 q = vec2(p.x / (150.0 + tall * 0.42), (p.y - FOOT) / 40.0); float lie = exp(-dot(q, q)) * glow * (0.30 * exp(-tall / 520.0) + 0.05), grain = 0.86 + 0.14 * noise(vec2(p.x * 0.012, p.y * 0.55));
        col += vec4(warm.rgb * lie, lie * 0.7) * floor1 * grain;
        // The table is polished: the candle stands in it upside down, a little blurred
        vec2 m = vec2(p.x + (noise(vec2(p.y * 0.8, 3.0)) - 0.5) * 1.6, 2.0 * (FOOT - 2.0) - p.y); if (p.y < FOOT + 2.0) { vec4 r = candle(m, top, glow); float fade = 0.36 * exp(-(FOOT - p.y) / 34.0) * smoothstep(FOOT + 1.0, FOOT - 4.0, p.y); col = over(col, r * fade); }
        float under = exp(-pow(p.x / (R * 1.12), 4.0)) * exp(-pow((p.y - FOOT + 4.0) / 7.0, 2.0)); col = over(col, vec4(0.0, 0.0, 0.0, 0.62) * under);
    }
    col = over(col, candle(p, top, glow));
    // ---- The flame
    if (lit > 0.01) {
        float H = 88.0 * (0.25 + 0.75 * lit) * (0.965 + 0.07 * noise(vec2(time * 3.1, 5.0))) * (0.9 + 0.1 * breath), y0 = top + 3.0, y = (p.y - y0) / H;
        float lean = (noise(vec2(time * 0.9, 3.0)) - 0.5) * 7.0 + sway * 20.0, wob = (noise(vec2(time * 2.6 - y * 1.7, 9.0)) - 0.5) * 6.0; float cx = 1.4 + lean * y * y + wob * y * y * y, w = 12.2 * (0.55 + 0.45 * lit);
        if (y > -0.05 && y < 1.03) {
            float yy = clamp(y, 0.0, 1.0), r = w * 1.62 * pow(yy + 0.012, 0.44) * pow(1.0 - yy, 0.86) * (1.0 - 0.10 * sin(yy * 3.14)), q = abs(p.x - cx) / max(r, 0.05);
            float soft = mix(0.16, 0.42, yy), shape = smoothstep(1.0 + soft * 0.35, 1.0 - soft, q) * smoothstep(-0.02, 0.03, y);
            // Clear and dark round the wick, white-yellow above it, orange where it ends
            float core = smoothstep(0.17, 0.42, yy + (1.0 - q) * 0.10), rim = smoothstep(0.35, 1.0, q);
            vec3 light = mix(vec3(1.0, 0.945, 0.76), vec3(1.0, 0.80, 0.40), rim * 0.75 + 0.22 * smoothstep(0.72, 1.0, yy)); light = mix(light, vec3(1.0, 0.56, 0.17), smoothstep(0.62, 1.05, q) * 0.8);
            vec3 clear = mix(vec3(0.62, 0.30, 0.10), vec3(0.95, 0.55, 0.20), smoothstep(0.05, 0.28, yy)); vec3 c = mix(clear, light, core); float a = shape * mix(0.30 + 0.35 * smoothstep(0.02, 0.25, yy), 0.985, core);
            float blue = shape * smoothstep(0.30, 0.03, yy) * smoothstep(0.15, 0.95, q + 0.35 * smoothstep(0.10, 0.0, yy)); col = col * (1.0 - a) + vec4(c, 1.0) * a; col += vec4(0.10, 0.24, 0.95, 0.5) * blue * 0.62 * lit;
        }
        vec2 b = p - vec2(cx * 0.4 + 1.0, y0 + H * 0.45); float halo = exp(-length(b / vec2(17.0, 30.0)) * 1.55) * 0.44 + exp(-length(b) / 40.0) * 0.16; col += vec4(warm.rgb * vec3(1.0, 0.88, 0.72), 0.6) * halo * glow * 0.8;
    }
    // ---- Smoke, after it goes out
    if (smoke > 0.01) {
        float y = p.y - top - 14.0; if (y > 0.0) for (int i = 0; i < 2; i++) {
            float k = float(i), t = time * (1.0 + 0.13 * k), c = 3.0 + sin(y * 0.031 - t * 1.7 + k * 1.3) * (0.6 + y * 0.085) + (fbm(vec2(y * 0.016 - t * 0.5, t * 0.35 + k * 5.0)) - 0.5) * y * 0.42, w = 1.1 + y * 0.034 * (1.0 + k * 0.7);
            float s = exp(-pow((p.x - c) / w, 2.0)) * smoothstep(300.0, 10.0, y) * smoothstep(0.0, 10.0, y) * smoke * (0.42 - 0.16 * k) * (0.7 + 0.6 * noise(vec2(p.x * 0.06, y * 0.03 - t))); col = over(col, vec4(vec3(0.80, 0.83, 0.87), 1.0) * s);
        }
    }
    col += (hash(p + fract(time)) - 0.5) / 170.0 * step(0.004, col.a);
    fragColor = clamp(col, 0.0, 1.0) * qt_Opacity;
}
