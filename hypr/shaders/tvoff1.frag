#version 300 es
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

void main() {
    float s = 0.22;
    float y = (v_texcoord.y - 0.5) / s + 0.5;
    if (y < 0.0 || y > 1.0) { fragColor = vec4(0.0, 0.0, 0.0, 1.0); return; }
    vec3 v = texture(tex, vec2(v_texcoord.x, y)).rgb * 1.5 + 0.25;
    fragColor = vec4(clamp(v, 0.0, 1.0), 1.0);
}
