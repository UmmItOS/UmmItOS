#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    float thickness;
    vec2 size;
    vec4 stops;
    vec4 c0;
    vec4 c1;
    vec4 c2;
    vec4 c3;
};

void main() {
    vec2 p = qt_TexCoord0 * size;
    vec2 q = abs(p - size * 0.5) - size * 0.5 + radius;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    float px = fwidth(d); // one screen pixel, so the edge stays sharp through the zoom and any scale
    float cover = clamp(0.5 - d / px, 0.0, 1.0) - clamp(0.5 - (d + thickness) / px, 0.0, 1.0);

    if (cover <= 0.0)
        discard; // the quad is the whole card: do not blend all of it for a thin edge

    float t = dot(p, size) / dot(size, size);
    vec4 colour = mix(c0, c1, clamp((t - stops.x) / (stops.y - stops.x), 0.0, 1.0));
    colour = mix(colour, c2, clamp((t - stops.y) / (stops.z - stops.y), 0.0, 1.0));
    colour = mix(colour, c3, clamp((t - stops.z) / (stops.w - stops.z), 0.0, 1.0));

    fragColor = colour * cover * qt_Opacity;
}
