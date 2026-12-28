#version 440
layout(location = 0) in vec2 uv;
layout(location = 1) in vec3 at;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; vec2 size; float fold; vec2 ball; float turn; float radius; };
layout(binding = 1) uniform sampler2D source;
vec2 hash2(vec2 p) { p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3))); return fract(sin(p) * 43758.5453); }
float facet(vec2 g, float on) {
    vec2 id = floor(g), f = fract(g), who = vec2(0.0); float a = 9.0, b = 9.0;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) { vec2 n = vec2(x, y), o = hash2(id + n), r = n + o - f; float d = dot(r, r); if (d < a) { b = a; a = d; who = id + n; } else if (d < b) b = d; }
    float crease = smoothstep(0.10, 0.0, sqrt(b) - sqrt(a)); vec2 lean = hash2(who + 5.0) - 0.5;
    return 1.0 + on * (lean.x * 0.55 + lean.y * 0.45 + dot(f - 0.5, lean) * 0.5) - on * crease * 0.22;
}
void main() {
    vec4 c = texture(source, uv);
    // Creases: every facet of the paper catches the light differently
    float on = smoothstep(0.0, 0.3, fold), ball1 = smoothstep(0.55, 0.95, at.z);
    // Folds of all sizes, long and crooked, the way paper gives in
    vec2 b = at.xy + 0.13 * sin(at.yx * 7.3 + vec2(0.4, 2.1)) + 0.06 * sin(at.yx * 17.0);
    float dents = 0.42 * facet(vec2(b.x * 1.5 + b.y * 0.7, b.y * 2.9 - b.x * 0.5) + 3.3, 1.0) + 0.36 * facet(vec2(b.x * 4.6 - b.y * 1.3, b.y * 2.3 + b.x) + 7.7, 1.1) + 0.22 * facet(b * 6.5 + 1.2, 1.2);
    float light = mix(facet(uv * vec2(7.0, 7.0 * size.y / size.x), on), dents, ball1);
    light += ball1 * (-at.x * 0.24 - at.y * 0.34 - dot(at.xy, at.xy) * 0.16 + 0.26);          // and the ball is round
    vec3 white = mix(c.rgb, vec3(0.80, 0.80, 0.77), 0.72);                                    // in your hand it is just paper
    fragColor = vec4(mix(c.rgb, white, ball1) * light + on * 0.075 * c.a, c.a) * qt_Opacity;
}
