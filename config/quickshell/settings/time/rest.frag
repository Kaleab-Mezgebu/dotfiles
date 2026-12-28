#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; float full; vec2 res; vec4 bg; vec4 glow; };
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void main() {
    vec2 p = (qt_TexCoord0 - .5) * 2.;
    float r = length(p * vec2(.86, .92)), edge = smoothstep(.35, 1.25, r);
    float low = smoothstep(.10, .62, p.y) * exp(-p.x * p.x * 3.6);              // darker where the words are
    float a = clamp(edge * .92 + low * .94 * (1. - edge * .92), 0., .95);
    vec3 c = bg.rgb * .55 + glow.rgb * .05 * exp(-dot(p - vec2(0, .95), p - vec2(0, .95)) * 2.);
    a += (hash(gl_FragCoord.xy) - .5) * 1.6 / 255.;
    fragColor = vec4(c * a, a) * qt_Opacity;
}
