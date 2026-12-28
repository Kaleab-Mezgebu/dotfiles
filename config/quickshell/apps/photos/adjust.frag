#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; float light; float contrast; float warmth; float colour; float fade; float vignette; vec4 part; };
layout(binding = 1) uniform sampler2D source;
void main() {
    vec2 uv = part.xy + qt_TexCoord0 * part.zw; vec4 t = texture(source, uv); vec3 c = t.a > 0.0 ? t.rgb / t.a : vec3(0.0);
    c = pow(max(c, vec3(0.0)), vec3(exp2(-light * 0.9)));                                     // brighter without burning the bright parts
    vec3 s = c * c * (3.0 - 2.0 * c); c = contrast >= 0.0 ? mix(c, s, contrast * 0.85) : mix(c, vec3(0.5) + (c - 0.5) * 0.45, -contrast);
    c *= vec3(1.0 + warmth * 0.16, 1.0 + warmth * 0.025, 1.0 - warmth * 0.18);
    float g = dot(c, vec3(0.299, 0.587, 0.114)), much = max(max(c.r, c.g), c.b) - min(min(c.r, c.g), c.b);
    c = colour >= 0.0 ? mix(vec3(g), c, 1.0 + colour * (1.0 - much * 0.6)) : mix(vec3(g), c, 1.0 + colour);      // pale parts first
    c = mix(c, c * 0.84 + 0.10, fade); vec2 d = qt_TexCoord0 - 0.5; c *= 1.0 - vignette * smoothstep(0.12, 0.62, dot(d, d) * 1.5);
    fragColor = vec4(clamp(c, 0.0, 1.0) * t.a, t.a) * qt_Opacity;
}
