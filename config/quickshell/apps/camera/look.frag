#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; float mirror; int kind; vec4 dark; vec4 bright; vec4 part; };
layout(binding = 1) uniform sampler2D source;
void main() {
    vec2 q = qt_TexCoord0; q.x = mix(q.x, 1.0 - q.x, mirror); vec2 uv = part.xy + q * part.zw; vec3 c = texture(source, uv).rgb; float g = dot(c, vec3(0.299, 0.587, 0.114)), s = g * g * (3.0 - 2.0 * g);
    if (kind == 1) { vec3 lo = dark.rgb * 0.8, hi = mix(bright.rgb, vec3(1.0), 0.35), mid = mix(dark.rgb, bright.rgb, 0.62); c = s < 0.5 ? mix(lo, mid, s * 2.0) : mix(mid, hi, s * 2.0 - 1.0); }        // in the colours of your theme
    else if (kind == 2) c = vec3(mix(g, s, 0.75));
    else if (kind == 3) { c = mix(vec3(g), c, 0.78); c = c * vec3(1.06, 0.99, 0.84) * 0.88 + vec3(0.085, 0.06, 0.07); }        // an old print
    else if (kind == 4) { c = mix(vec3(g), c, 1.35); vec3 t = c * c * (3.0 - 2.0 * c); c = mix(c, t, 0.6); c = mix(c, c * mix(vec3(0.82, 0.98, 1.10), vec3(1.10, 1.0, 0.86), g), 0.8); }      // like at the cinema
    fragColor = vec4(clamp(c, 0.0, 1.0), 1.0) * qt_Opacity;
}
