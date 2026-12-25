shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float lens_distortion : hint_range(0.0, 0.12) = 0.035;
uniform float chromatic_aberration : hint_range(0.0, 0.006) = 0.0012;
uniform float vignette_strength : hint_range(0.0, 0.7) = 0.28;
uniform float grain_strength : hint_range(0.0, 0.08) = 0.018;
uniform float sensor_noise : hint_range(0.0, 0.05) = 0.006;
uniform float scanline_strength : hint_range(0.0, 0.02) = 0.0025;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += vec2(dot(p, p + vec2(45.32)));
	return fract(p.x * p.y);
}

void fragment() {
	vec2 centered = SCREEN_UV * 2.0 - 1.0;
	float radius_sq = dot(centered, centered);

	// Мягкое широкоугольное искривление линзы нагрудной камеры.
	vec2 warped = centered * (1.0 + lens_distortion * radius_sq + 0.004 * radius_sq * radius_sq);
	vec2 uv = warped * 0.5 + 0.5;
	vec2 ca = centered * chromatic_aberration * radius_sq;

	float rr = textureLod(screen_texture, clamp(uv + ca, vec2(0.001), vec2(0.999)), 0.0).r;
	float gg = textureLod(screen_texture, clamp(uv, vec2(0.001), vec2(0.999)), 0.0).g;
	float bb = textureLod(screen_texture, clamp(uv - ca, vec2(0.001), vec2(0.999)), 0.0).b;
	vec3 col = vec3(rr, gg, bb);

	// Виньетка и лёгкое падение насыщенности по краям линзы.
	float edge = smoothstep(0.32, 1.42, radius_sq);
	float vignette = 1.0 - edge * vignette_strength;
	float edge_mix = edge * 0.12;
	float luminance = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(luminance), edge_mix);
	col *= vignette;

	// Очень слабое зерно и строковый шум сенсора: не превращать картинку в VHS.
	float grain = hash21(FRAGCOORD.xy + vec2(TIME * 37.0, TIME * 19.0)) - 0.5;
	float sensor = hash21(floor(FRAGCOORD.xy * 0.23) + floor(TIME * 11.0)) - 0.5;
	float scanline = sin(FRAGCOORD.y * 1.7 + TIME * 2.0);
	col += grain * grain_strength + sensor * sensor_noise + scanline * scanline_strength;
	col = max(col, vec3(0.0));

	COLOR = vec4(col, 1.0);
}
