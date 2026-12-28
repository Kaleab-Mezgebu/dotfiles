#version 440
// The world in dots: bright where the sun is up, quiet where people sleep
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; vec2 size; vec2 sun; vec4 day; vec4 night; vec4 glow; float shift; };
layout(binding = 1) uniform sampler2D land;
const float R = 0.01745329;
float height(vec2 uv) { float lon = (fract(uv.x + shift) * 360.0 - 180.0) * R, lat = (79.0 - uv.y * 135.0) * R; return sin(lat) * sin(sun.y * R) + cos(lat) * cos(sun.y * R) * cos(lon - sun.x * R); }
void main() {
    vec2 uv = qt_TexCoord0, grid = vec2(216.0, 81.0), cell = size / grid;
    float off = fract(shift * grid.x), gx = uv.x * grid.x + off;
    vec2 id = vec2(floor(gx), floor(uv.y * grid.y)), c = vec2(fract(gx), fract(uv.y * grid.y)) - 0.5;
    vec2 mid = vec2((id.x + 0.5 - off) / grid.x, (id.y + 0.5) / grid.y);
    float is = step(0.5, texture(land, vec2(fract(mid.x + shift), mid.y)).r);
    float a = height(mid), lit = smoothstep(-0.12, 0.22, a);
    float r = length(c * cell), dot1 = smoothstep(0.0, -1.0, r - min(cell.x, cell.y) * mix(0.33, 0.42, lit));
    float h = height(uv), air = smoothstep(-0.05, 1.0, h) * 0.11 + exp(-pow((h - 0.0) / 0.09, 2.0)) * 0.05;
    vec4 col = vec4(day.rgb, 1.0) * air;
    float dusk = exp(-pow((a - 0.03) / 0.11, 2.0));
    vec3 ink = mix(mix(night.rgb, day.rgb, lit), glow.rgb, dusk * 0.75);
    float strength = is * dot1 * mix(0.44, 0.66 + 0.34 * smoothstep(0.2, 1.0, a), lit);
    col = mix(col, vec4(ink, 1.0), strength);
    // The sun, straight above this point
    vec2 s = vec2(fract((sun.x + 180.0) / 360.0 - shift), (79.0 - sun.y) / 135.0), d = (uv - s); d.x -= floor(d.x + 0.5); float q = length(d * size);
    col += vec4(glow.rgb, 1.0) * (exp(-q / 38.0) * 0.30 + exp(-q / 12.0) * 0.35); col = mix(col, vec4(mix(glow.rgb, vec3(1.0), 0.65), 1.0), smoothstep(10.0, 9.0, q));
    vec2 e = min(uv, 1.0 - uv); fragColor = col * qt_Opacity * smoothstep(0.0, 0.16, e.y) * smoothstep(0.0, 0.03, e.x);
}
