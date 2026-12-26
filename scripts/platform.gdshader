shader_type spatial;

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
	ALBEDO = mix(mix(body, accent, rim), vec3(1.0), pad);
	EMISSION = accent * (rim * 0.78 + halo * 0.19) + vec3(pad * (0.075 + bevel * 0.85));
	METALLIC = metal * (1.0 - pad);
	ROUGHNESS = mix(0.9, 0.84, pad);
	SPECULAR = 0.18;
}
