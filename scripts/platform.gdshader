shader_type spatial;

uniform bool cosmic;
uniform vec3 landing : source_color;
uniform float landing_glow;
uniform vec3 body : source_color;
uniform vec3 accent : source_color;
uniform vec3 size;
uniform vec2 inner_size = vec2(0.0);
uniform float metal = 0.18;

varying vec3 local;
varying vec3 face;

void vertex() {
	local = VERTEX;
	face = NORMAL;
}

void fragment() {
	vec2 edge = size.xz * 0.5 - abs(local.xz);
	float dist = face.y > 0.5 ? min(edge.x, edge.y) : size.y * 0.5 - local.y;
	float aa = max(0.002, fwidth(dist) * 0.6);
	float width = min(size.y * 0.32, 0.28);
	float rim = 1.0 - smoothstep(width - aa, width + aa, dist);
	float halo = exp(-dist * 2.1);
	vec2 border = inner_size * 0.5 - abs(local.xz);
	float inset = min(border.x, border.y);
	float pad_aa = max(0.002, fwidth(inset) * 0.6);
	float pad = face.y > 0.5 && inner_size.x > 0.0 ? smoothstep(-pad_aa, pad_aa, inset) : 0.0;
	float bevel = 1.0 - smoothstep(0.0, 0.065, inset);
	// The same landing finish covers the coplanar marker and raised start pads.
	// Keep lighting active so stacked pieces still cast contact shadows.
	bool raised = inner_size.x > 0.0 && inner_size == size.xz;
	// Carry the landing marker onto the front lip for side-on cameras.
	float span = abs(face.z) > 0.5 ? border.x : border.y;
	float stripe = abs(face.y) < 0.5 && inner_size.x > 0.0 && span > 0.0 ? rim : 0.0;
	float surface_mask = raised ? 1.0 : max(pad, stripe);
	vec3 shell = mix(body, accent, rim);
	vec3 light = accent * (rim * 0.78 + halo * 0.19);
	float polish = 0.9;
	if (cosmic) {
		// Project each square edge onto the unit circle. A single highlight
		// makes one continuous lap in twelve seconds, including at corners.
		vec2 radial = normalize(local.xz / size.xz + vec2(0.00001));
		float phase = TIME * 0.5235988;
		float pulse = pow(max(dot(radial, vec2(cos(phase), sin(phase))), 0.0), 28.0);
		float corner = exp(-max(edge.x, edge.y) * 1.8);
		float scale = max(width, 0.001);
		float rail = 1.0 - smoothstep(0.27 * scale - aa, 0.27 * scale + aa, abs(dist - scale));
		float trim = 1.0 - smoothstep(0.095 * scale - aa, 0.095 * scale + aa, abs(dist - 1.7 * scale));
		float under = face.y < 0.5 ? exp(-max(0.0, size.y - dist) * 4.0) : 0.0;
		vec3 violet = vec3(0.39, 0.09, 0.93);
		shell = body * (0.7 + 0.45 * halo) + landing * (0.35 * trim + 0.14 * rim);
		light = violet * (rail * (0.72 + pulse) + halo * 0.18 + corner * 0.52 + under * 0.26);
		light += landing * (0.10 * trim + rail * (pulse * 0.44 + corner * 0.35));
		// Keep each player's arena accent visible on the outer lip.
		light += accent * rim * 0.32;
		polish = mix(0.77, 0.35, rim);
	}
	float spill = inner_size.x > 0.0 && face.y > 0.5 ? exp(-abs(inset) * 5.0) : 0.0;
	// Compatibility adds light in display space. Leave room for the
	// directional lights so the white surface retains its contact shadow.
	float diffuse = OUTPUT_IS_SRGB ? 0.37 : 0.49;
	ALBEDO = mix(shell, landing * diffuse, surface_mask);
	EMISSION = mix(light, landing * (landing_glow + stripe * 0.38), surface_mask) + landing * (pad * bevel * 0.50 + spill * 0.14);
	METALLIC = mix(metal, cosmic ? 0.22 : 0.02, surface_mask);
	ROUGHNESS = mix(polish, cosmic ? 0.68 : 0.80, surface_mask);
	SPECULAR = cosmic ? 0.16 : 0.18;
	// Concentrate HDR energy at the lip so the center still shows contact shadows.
	if (!cosmic && inner_size.x > 0.0) {
		vec3 white = vec3(0.94, 0.98, 1.0);
		float edge_distance = raised ? dist : inset;
		float band = 1.0 - smoothstep(0.0, 0.095 + aa, edge_distance);
		float led = max(band, stripe);
		float mask = raised ? 1.0 : max(pad, stripe);
		float outside = face.y > 0.5 && !raised ? exp(-length(min(border, vec2(0.0))) * 3.6) : 0.0;
		ALBEDO = mix(shell, white * diffuse, mask);
		EMISSION = mix(light, white * mix(0.45, stripe > 0.0 ? 0.50 : landing_glow, led), mask);
		EMISSION += white * outside * (1.0 - mask) * 0.64;
		METALLIC = mix(metal, 0.0, mask);
		ROUGHNESS = mix(polish, 0.8, mask);
		SPECULAR = 0.18;
	}
}
