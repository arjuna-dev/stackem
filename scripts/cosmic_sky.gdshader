shader_type sky;

uniform vec3 deep_space : source_color = vec3(0.0235, 0.0314, 0.0706);
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;

// Continuous spherical coordinates for the gas, including both poles.
float cloud(vec3 p) {
	vec3 weight = p * p;
	weight /= dot(weight, vec3(1.0));
	return dot(weight, vec3(texture(clouds, p.yz).r,
		texture(clouds, p.zx).r, texture(clouds, p.xy).r));
}

vec3 hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float star_field(vec3 p, float phase) {
	vec3 seed = hash(floor(p));
	vec3 offset = fract(p) - 0.5 - (seed - 0.5) * 0.7;
	float pulse = 0.86 + 0.14 * sin(TIME * (0.48 + seed.y) + seed.z * 83.0);
	float d = dot(offset, offset);
	return pulse * (0.10 + pow(seed.x, 6.0)) *
		(exp(-d * phase) + 0.07 * exp(-d * phase * 0.11));
}

void sky() {
	vec3 d = EYEDIR;
	if (AT_CUBEMAP_PASS) {
		// Soft blue reflections. Bright stars should never sparkle on the tower.
		COLOR = deep_space + vec3(0.027, 0.038, 0.085) * (1.0 + d.y);
	} else {
		float t = TIME * 0.0015;
		vec3 p = d * 0.78 + vec3(0.54, 0.24, 0.33);
		float gas = cloud(p + vec3(t, -t, 0.0));
		float wisps = cloud(p * 2.8 + vec3(0.0, t, -t));
		float dust = cloud(p * 6.6 + vec3(-t, 0.0, t));
		float curve = dot(d, normalize(vec3(0.49, 0.67, -0.56))) + (gas - 0.5) * 0.78;
		float density = exp(-curve * curve * 7.0) * smoothstep(0.24, 0.83, gas * 0.68 + wisps * 0.32);
		float ribbon = exp(-abs(curve + (wisps - 0.5) * 0.32) * 12.0);
		vec3 violet = vec3(0.135, 0.057, 0.325);
		vec3 blue = vec3(0.022, 0.091, 0.34);
		vec3 teal = vec3(0.013, 0.183, 0.209);
		vec3 gas_color = mix(blue, violet, smoothstep(-0.3, 0.35, d.x + gas - 0.5));
		gas_color = mix(gas_color, teal, smoothstep(0.1, 0.68, d.z + wisps - 0.5));
		float stars = star_field(d * 61.0, 700.0) + 0.57 * star_field(d * 135.0, 270.0);
		// Compatibility renders sky output directly in sRGB. Linearize the
		// supplied background before adding nebula and starlight intensities.
		vec3 base = deep_space;
		#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		base = pow((base + 0.055) / 1.055, vec3(2.4));
		#endif
		COLOR = base + gas_color * (0.05 + density * (0.30 + ribbon * dust * 2.0))
			+ stars * vec3(0.77, 0.88, 1.0);
		#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		COLOR = max(1.055 * pow(COLOR, vec3(1.0 / 2.4)) - 0.055, vec3(0.0));
		#endif
	}
}
