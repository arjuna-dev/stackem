shader_type spatial;
varying vec3 slime_pos;
void vertex() { slime_pos = VERTEX; }
void fragment() {
    float flow = slime_pos.y * 4.0 + sin(slime_pos.x * 5.0 + slime_pos.z * 3.0 + TIME * 0.7) * 1.2;
    float swirls = sin(flow + sin(slime_pos.z * 8.0 - TIME * 0.5) * 1.3);
    float streaks = smoothstep(0.35, 0.9, sin(slime_pos.x * 11.0 + flow * 1.8));
    ALBEDO = mix(vec3(0.015, 0.08, 0.42), vec3(0.04, 0.72, 0.94), clamp(swirls * 0.35 + 0.5 + streaks * 0.2, 0.0, 1.0));
    ROUGHNESS = mix(0.26, 0.08, streaks);
    METALLIC = 0.15;
    SPECULAR = 0.8;
}
