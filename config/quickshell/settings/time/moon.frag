#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; float full; float size; vec4 ink; vec4 dark; };
void main() {
    vec2 p = (qt_TexCoord0 - .5) * size; float R = size * .5 - 1.;
    float ball = smoothstep(.75, -.75, length(p) - R);
    // The edge between light and dark is half an ellipse; the lit part grows from the right
    float half_ = sqrt(max(R * R - p.y * p.y, 0.)), edge = half_ * (1. - 2. * clamp(full, 0., 1.));
    float bright = full <= .002 ? 0. : full >= .998 ? 1. : smoothstep(-.8, .8, p.x - edge);
    vec4 c = mix(dark, ink, bright);
    fragColor = c * ball * qt_Opacity;
}
