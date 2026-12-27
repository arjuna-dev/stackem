shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

uniform vec2 half_size;
varying vec2 position_xz;

void vertex() {
	position_xz = VERTEX.xz;
}

void fragment() {
	vec2 offset = abs(position_xz) - half_size;
	float distance_to_pad = length(max(offset, vec2(0.0)));
	float fade = 1.0 - smoothstep(0.0, 1.2, distance_to_pad);
	ALBEDO = vec3(0.94, 0.98, 1.0);
	ALPHA = 0.75 * fade * exp(-distance_to_pad * 2.8);
}
