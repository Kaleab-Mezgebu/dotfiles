#version 440
// The sky outside: any hour, any weather, seen through a window you can wipe
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix; float qt_Opacity;
    vec2 size; float time;
    float alt;          // how high the sun is, -1 to 1
    vec2 sun;           // where it is in the picture
    float cloud; float rain; float snow; float fog; float wind; float flash; float mist; float ground; float moon;
    vec4 tint;
};
layout(binding = 1) uniform sampler2D wipe;
layout(binding = 2) uniform sampler2D breath;

float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float hash1(float p) { return fract(sin(p * 127.1) * 43758.5453); }
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { float v = 0.0, a = 0.5; for (int i = 0; i < 4; i++) { v += a * noise(p); p = p * 2.03 + 17.1; a *= 0.5; } return v / 0.9375; }
float ridge(float x, float k) { return noise(vec2(x * 1.7 + k * 9.1, k)) * 0.6 + noise(vec2(x * 4.3 + k * 3.7, k + 4.0)) * 0.28 + noise(vec2(x * 11.0, k + 8.0)) * 0.06; }

float hill(float x, float k) { return 0.70 + k * 0.095 - ridge(x * (0.55 + k * 0.32) + k * 5.0, k + 1.0) * (0.27 - k * 0.05); }

vec3 outside(vec2 uv) {
    float ratio = size.x / size.y, day = smoothstep(-0.12, 0.35, alt), night = 1.0 - smoothstep(-0.32, -0.02, alt), low = exp(-pow((alt - 0.02) / 0.17, 2.0));
    float h = clamp(1.0 - uv.y, 0.0, 1.0);
    vec3 top = mix(vec3(0.075, 0.11, 0.21), vec3(0.20, 0.45, 0.72), day), bottom = mix(vec3(0.17, 0.215, 0.35), vec3(0.70, 0.85, 0.93), day);
    top = mix(top, vec3(0.045, 0.075, 0.165), night); bottom = mix(bottom, vec3(0.155, 0.225, 0.37), night);
    top = mix(top, vec3(0.23, 0.27, 0.47), low * 0.6); bottom = mix(bottom, vec3(0.97, 0.66, 0.44), low * 0.85);
    vec3 col = mix(bottom, top, pow(h, 0.85));
    col = mix(col, vec3(0.86, 0.47, 0.45), low * 0.35 * exp(-pow((h - 0.42) / 0.2, 2.0)));
    float grey = dot(col, vec3(0.3, 0.59, 0.11));
    col = mix(col, vec3(grey) * vec3(0.88, 0.95, 1.03) * mix(1.0, 0.8, rain), cloud * 0.72);
    // Stars
    if (night > 0.01) {
        vec2 g = uv * size / 26.0, id = floor(g); float r = hash(id);
        vec2 c = fract(g) - vec2(0.2 + 0.6 * hash(id + 3.1), 0.2 + 0.6 * hash(id + 7.7));
        float s = smoothstep(0.075, 0.0, length(c)) * step(0.72, r) * (0.35 + 0.65 * hash(id + 1.3)) * (0.75 + 0.25 * sin(time * (1.0 + r * 2.0) + r * 40.0));
        col += s * night * (1.0 - cloud * 0.95) * smoothstep(0.1, 0.5, h);
    }
    // The sun, or the moon in its phase
    vec2 d = (uv - sun) * vec2(ratio, 1.0); float r = length(d), up = smoothstep(-0.2, 0.0, alt);
    vec3 warm = mix(vec3(1.0, 0.63, 0.36), vec3(1.0, 0.95, 0.83), smoothstep(0.0, 0.5, alt));
    float clear = 1.0 - smoothstep(0.35, 0.92, cloud) * 0.97;
    col += warm * (exp(-r * 3.2) * 0.42 + exp(-r * 13.0) * 0.4) * up * clear;
    col = mix(col, warm * 1.06, smoothstep(0.052, 0.049, r) * up * clear);
    if (night > 0.3 && moon >= 0.0) {
        vec2 m = (uv - vec2(0.8, 0.24)) * vec2(ratio, 1.0) / 0.043; float in1 = smoothstep(1.03, 0.97, length(m));
        float k = cos(moon * 6.28318), edge = sqrt(max(0.0, 1.0 - m.y * m.y)), side = moon < 0.5 ? m.x : -m.x;
        float lit = smoothstep(-0.06, 0.06, side - k * edge);
        vec3 face = vec3(0.93, 0.93, 0.87) * (0.86 + 0.14 * noise(m * 2.6 + 5.0));
        col += (exp(-length(m) * 0.55) * 0.16) * night * (1.0 - smoothstep(0.3, 1.0, cloud) * 0.8);
        col = mix(col, max(col, face), in1 * (0.03 + 0.97 * lit) * night * (1.0 - smoothstep(0.35, 0.85, cloud)));
    }
    // Clouds
    if (cloud > 0.01) {
        float deep = 0.55 + uv.y * 1.9;                      // flatter and smaller towards the horizon
        vec2 p = vec2((uv.x - 0.5) * ratio * 1.25 * (0.8 + uv.y * 0.75) + time * (0.006 + wind * 0.03), uv.y * 2.1 * deep + 3.0);
        float n = fbm(p + fbm(p * 2.1 + 4.0) * 0.55), over = fbm(p + vec2(0.05, -0.16) + fbm(p * 2.1 + vec2(4.1, 3.7)) * 0.55);
        float line = 0.80 - cloud * 0.62, cover = smoothstep(line, line + 0.2, n), thick = smoothstep(line, line + 0.55, n);
        float sunny = clamp(0.62 + (n - over) * 3.2, 0.0, 1.0);          // the side turned to the light
        vec3 bright = mix(vec3(0.21, 0.27, 0.40), vec3(1.0, 1.0, 1.0), day), shade = mix(vec3(0.085, 0.11, 0.185), vec3(0.60, 0.67, 0.76), day);
        bright = mix(bright, vec3(1.0, 0.76, 0.60), low * 0.75); shade = mix(shade, vec3(0.46, 0.38, 0.50), low * 0.7);
        shade *= 1.0 - 0.36 * max(rain, smoothstep(0.8, 1.0, cloud) * 0.6); bright *= 1.0 - 0.30 * max(rain, smoothstep(0.8, 1.0, cloud) * 0.7);
        col = mix(col, mix(shade, bright, sunny * (1.0 - thick * 0.55)), cover * 0.93 * smoothstep(0.02, 0.34, h));
    }
    col = mix(col, mix(vec3(0.16, 0.19, 0.25), vec3(0.76, 0.80, 0.83), day), fog * 0.8);
    col += flash * vec3(0.55, 0.6, 0.75);
    // Hills, with a few lit windows after dark
    if (ground > 0.0) for (int i = 0; i < 3; i++) {
        float k = float(i), y = hill(uv.x * ratio, k);
        float in1 = smoothstep(0.0, 1.6 / size.y, uv.y - y);
        vec3 near = mix(vec3(0.045, 0.07, 0.10), mix(vec3(0.17, 0.27, 0.22), tint.rgb * 0.42, 0.45), day * 0.92 + 0.05);
        near = mix(near, vec3(0.90, 0.93, 0.95) * (0.12 + 0.88 * day), snow * 0.8);
        vec3 far = mix(near, col, (0.68 - k * 0.27) * (0.8 + 0.2 * fog) + fog * 0.24);
        far = mix(far, far * 0.82 + warm * 0.08 * low, clamp((uv.y - y) * 5.0, 0.0, 1.0));
        if (i > 0) {
            float f = size.y / 30.0 * (1.0 - k * 0.12), gx = uv.x * ratio * f, cx = floor(gx); vec2 g = vec2(gx, (uv.y - hill((cx + 0.5) / f, k)) * f), id = floor(g);
            float on = step(0.935, hash(id + k * 11.0)) * step(1.0, g.y) * step(g.y, 5.0);
            vec2 q = abs(fract(g) - 0.5); float w = smoothstep(0.13, 0.05, max(q.x, q.y * 0.8)) + exp(-dot(q, q) * 26.0) * 0.4;
            far += vec3(1.0, 0.72, 0.36) * on * w * smoothstep(0.1, -0.12, alt) * (0.75 + 0.25 * sin(time * 0.6 + id.x * 5.0)) * (1.0 - fog * 0.6);
        }
        col = mix(col, far, in1 * ground);
    }
    // Rain falling outside, and snow
    if (rain > 0.01) for (int i = 0; i < 2; i++) {
        float k = float(i); vec2 p = uv * vec2(ratio, 1.0) * (1.0 + k * 0.6); p.x += p.y * (0.05 + wind * 0.22);
        vec2 g = vec2(p.x * 62.0, p.y * 3.2 - time * (4.6 + k)); g.y += hash1(floor(g.x) + k * 31.0) * 9.0;
        float s = step(1.0 - rain * 0.42, hash(floor(g) + k * 5.0)) * smoothstep(0.5, 0.42, abs(fract(g.x) - 0.5) + 0.38) * smoothstep(0.0, 0.7, fract(g.y)) * smoothstep(1.0, 0.92, fract(g.y));
        col += s * 0.13 * (0.35 + day * 0.65);
    }
    if (snow > 0.01) for (int i = 0; i < 5; i++) {
        float k = float(i), z = 7.0 + k * 4.5; vec2 p = uv * vec2(ratio, 1.0) * z;
        p.y -= time * (0.75 + 0.12 * k) * (1.0 + 0.2 * k); p.x += sin(time * 0.5 + k * 2.0 + floor(p.y) * 1.3) * 0.32 + time * wind * 1.1;
        vec2 id = floor(p); float r = hash(id + k * 17.0);
        vec2 c = fract(p) - vec2(0.3 + 0.4 * hash(id + 2.0), 0.3 + 0.4 * hash(id + 9.0));
        col = mix(col, vec3(0.97, 0.98, 1.0) * (0.45 + 0.55 * day), step(1.0 - snow * 0.7, r) * smoothstep(0.13, 0.04, length(c)) * (0.85 - k * 0.1));
    }
    return col;
}

void main() {
    vec2 uv = qt_TexCoord0; float ratio = size.x / size.y; vec2 bend = vec2(0.0); float drop = 0.0, spark = 0.0;
    float wiped = clamp(texture(wipe, uv).r * 1.25, 0.0, 1.0);
    // Drops on the glass: still ones, and ones that run down
    float wet = max(rain, 0.0);
    if (wet > 0.02) {
        vec2 q = uv * vec2(ratio, 1.0) * 15.0, id = floor(q); float r = hash(id + 0.7), life = fract(time * 0.035 * (0.5 + r) + r * 9.0);
        vec2 c = fract(q) - 0.5 - (vec2(hash(id + 4.0), hash(id + 6.0)) - 0.5) * 0.55; float rad = (0.07 + 0.17 * hash(id + 8.0)) * smoothstep(0.0, 0.12, life) * smoothstep(1.0, 0.86, life);
        float a = step(1.0 - wet * 0.72, r) * smoothstep(rad, rad * 0.72, length(c)); bend += c * a * -0.75; drop = max(drop, a); spark += a * smoothstep(0.09, 0.0, length(c + rad * 0.42)) * 0.55;
        for (int i = 0; i < 2; i++) {
            float k = float(i); vec2 g = uv * vec2(ratio * (7.5 + k * 4.0), 1.0); float col = floor(g.x), s = hash1(col + k * 57.0 + 3.0);
            float t = time * (0.05 + 0.07 * s) + s * 19.0, y = fract(t + 0.028 * sin(t * 34.0)) * 1.35 - 0.12, x = 0.5 + 0.24 * sin(uv.y * 13.0 + s * 30.0) * s;
            float on = step(1.0 - wet * 0.55, hash1(col * 1.7 + floor(t) * 3.1 + k)); vec2 e = vec2((fract(g.x) - x) / (7.5 + k * 4.0), uv.y - y);
            float head = smoothstep(0.0125, 0.0085, length(e * vec2(1.0, 0.72))) * on;
            float trail = smoothstep(0.0055, 0.0, abs(e.x)) * smoothstep(-0.30, 0.0, e.y) * step(e.y, 0.0) * on;
            bend += e * head * -7.0 + vec2(e.x * trail * -5.0, 0.0); drop = max(drop, max(head, trail * 0.55)); wiped = max(wiped, max(head, trail)); spark += head * smoothstep(0.006, 0.0, length(e + vec2(0.003, 0.004))) * 0.7;
        }
    }
    vec3 col = outside(uv + bend * 0.2);
    col = mix(col, col * 1.12 + 0.02, drop) + spark * (0.42 + 0.4 * smoothstep(-0.2, 0.4, alt)) + drop * vec3(0.05, 0.06, 0.08);
    // Mist on the inside of the glass
    float own = smoothstep(0.10, 0.85, texture(breath, uv).r * (0.55 + 0.9 * fbm(uv * vec2(ratio, 1.0) * 5.0 + 3.0))), blown = max(mist, own);
    if (blown > 0.01) {
        float cloudy = 0.8 + 0.2 * fbm(uv * vec2(ratio, 1.0) * 3.0), m = blown * cloudy * (1.0 - wiped);
        vec3 veil = mix(vec3(0.20, 0.235, 0.30), vec3(0.74, 0.79, 0.83), smoothstep(-0.2, 0.35, alt));
        // Fresh breath is milky and made of the finest drops
        float fine = hash(floor(uv * size / 1.6)); veil = mix(veil, mix(vec3(0.40, 0.455, 0.53), vec3(0.90, 0.93, 0.95), smoothstep(-0.2, 0.35, alt)) * (0.93 + 0.11 * fine), own);
        col = mix(col, mix(veil, col, 0.22 - 0.14 * own) + (hash(uv * size) - 0.5) * 0.025, m * 0.86);
        float rim = smoothstep(0.12, 0.42, wiped) * smoothstep(0.88, 0.5, wiped); col += rim * (blown * 0.05 + own * 0.10);
    }
    col = mix(col, col * (0.62 + 0.55 * tint.rgb), 0.18);
    col += (hash(uv * size + 0.5) - 0.5) / 160.0;
    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0) * qt_Opacity;
}
