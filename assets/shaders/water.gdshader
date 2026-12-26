shader_type spatial;
// 강과 못. 어두운 물 위로 잔물결 두 겹이 천천히 흐른다.
render_mode specular_disabled;
uniform vec3 deep : source_color = vec3(0.13, 0.2, 0.19);
uniform vec3 crest : source_color = vec3(0.3, 0.38, 0.35);
varying vec2 place;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float slow = noise(place / 17.0 + vec2(TIME * 0.05, 0.0));
	float ripple = noise(vec2(place.x * 0.35 + TIME * 0.25, place.y * 0.9));
	float glint = smoothstep(0.62, 0.8, ripple * 0.6 + slow * 0.45);
	ALBEDO = mix(deep * (0.8 + slow * 0.4), crest, glint * 0.6);
	ROUGHNESS = 0.4;
}
