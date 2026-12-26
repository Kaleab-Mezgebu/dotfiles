#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix; float qt_Opacity;
    float time;             // seconds since the start
    vec2 res;               // size in pixels
    vec4 bg; vec4 c1; vec4 c2; vec4 ink;    // the theme: background, accent, second accent, text
    vec4 v;                 // whatever this design needs
};
const float PI = 3.14159265, TAU = 6.2831853;
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p); f = f * f * f * (f * (f * 6. - 15.) + 10.);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
vec2 way(vec2 i) { vec3 q = fract(vec3(i.xyx) * vec3(.1031, .1030, .0973)); q += dot(q, q.yzx + 33.33); return fract((q.xx + q.yz) * q.zy) * 2.4 - 1.2; }
float smoothNoise(vec2 p) {     // rounder than noise(), about -.7 to .7
    vec2 i = floor(p), f = fract(p), u = f * f * f * (f * (f * 6. - 15.) + 10.);
    return mix(mix(dot(way(i), f), dot(way(i + vec2(1, 0)), f - vec2(1, 0)), u.x),
               mix(dot(way(i + vec2(0, 1)), f - vec2(0, 1)), dot(way(i + vec2(1, 1)), f - vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) { float a = .5, s = 0.; for (int i = 0; i < 4; i++) { s += a * noise(p); p = p * 2.03 + 17.1; a *= .5; } return s; }
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
vec2 place() { return vec2((qt_TexCoord0.x - .5) * res.x / res.y, .5 - qt_TexCoord0.y); }   // up is up; height is 1
void show(vec3 c) {         // a little noise, so dark gradients have no visible steps
    float n = hash(gl_FragCoord.xy + fract(time) * 61.) + hash(gl_FragCoord.yx + 11. + fract(time) * 37.) - 1.;
    fragColor = vec4(max(c + n * 1.3 / 255., 0.), 1.) * qt_Opacity;
}
