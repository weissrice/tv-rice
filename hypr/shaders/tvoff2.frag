#version 300 es
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

void main() {
    float d = abs(v_texcoord.y - 0.5);
    float w = smoothstep(0.006, 0.0, d) * smoothstep(0.5, 0.15, abs(v_texcoord.x - 0.5));
    fragColor = vec4(vec3(w), 1.0);
}
