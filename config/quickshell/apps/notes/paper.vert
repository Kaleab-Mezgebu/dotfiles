#version 440
// A sheet that gets crumpled into a ball and thrown away
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 uv;
layout(location = 1) out vec3 at;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; vec2 size; float fold; vec2 ball; float turn; float radius; };
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
void main() {
    uv = qt_MultiTexCoord0;
    vec2 mid = size * 0.5, p = uv * size - mid;
    float early = smoothstep(0.0, 0.45, fold), late = smoothstep(0.15, 1.0, fold), far = length(p) / length(mid);
    // Bent first, corners ahead of the middle, then everything goes into the ball
    vec2 bend = (vec2(noise(uv * 5.0 + 3.0), noise(uv * 5.0 + 11.0)) - 0.5) * 120.0 * early * (1.0 - late * 0.5);
    float k = clamp(late * (1.25 + far * 0.5) - far * 0.18, 0.0, 1.0); k = k * k * (3.0 - 2.0 * k);
    float a = noise(uv * 6.0 + 21.0) * 12.566, r = sqrt(smoothstep(0.16, 0.74, noise(uv * 7.0 + 5.0))); vec2 q = vec2(cos(a), sin(a)) * min(r, 1.0) * radius * (0.80 + 0.30 * noise(vec2(cos(a), sin(a)) * 2.6 + 8.0));
    vec2 o = mix(p * (1.0 - 0.18 * early) + bend, q, k);
    float c = cos(turn), s = sin(turn); o = mix(o, mat2(c, s, -s, c) * o, k);
    at = vec3(q / radius, k);
    gl_Position = qt_Matrix * vec4(mid + ball + o, 0.0, 1.0);
}
