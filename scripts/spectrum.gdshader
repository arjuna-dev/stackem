shader_type spatial;
render_mode cull_disabled;

uniform vec3 body : source_color;
uniform vec3 accent : source_color;

void fragment() {
	// Curved profiles need a luminous silhouette even on a mesh with no creases.
	float grazing = 1.0 - clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0);
	float rim = smoothstep(0.67, 0.96, grazing);
	ALBEDO = body + accent * 0.055;
	EMISSION = accent * (0.017 + rim * 1.5 + pow(grazing, 3.0) * 0.18);
	METALLIC = 0.65;
	ROUGHNESS = 0.32;
}
