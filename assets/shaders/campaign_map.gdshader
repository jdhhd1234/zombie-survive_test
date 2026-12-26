shader_type canvas_item;
// 작전 지역 지도의 땅과 바다. 잡음으로 높낮이를 만들고 북서쪽에서 비춘다.
// UV는 지도 전체에서 (0~1), rain은 동쪽일수록 축축한 땅이다.
uniform bool is_sea = false;
uniform float light = 1.0;
uniform vec2 pixels = vec2(480.0, 300.0);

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

float height(vec2 p) {
	float sum = 0.0;
	float size = 0.5;
	for (int i = 0; i < 5; i++) {
		sum += noise(p) * size;
		p = p * 2.03 + 17.0;
		size *= 0.5;
	}
	return sum;
}

void fragment() {
	vec2 at = floor(UV * pixels) / pixels;
	vec2 p = at * vec2(16.0, 10.0);
	if (is_sea) {
		float wave = height(p * 1.4);
		COLOR = vec4(mix(vec3(0.035, 0.07, 0.10), vec3(0.06, 0.12, 0.16), wave), 1.0);
	} else {
		float here = height(p);
		float slope = here - height(p + vec2(-0.09, -0.09));
		float rain = clamp((at.x - 0.42) * 2.4 + (here - 0.5) * 0.8, 0.0, 1.0);
		vec3 dry = vec3(0.36, 0.29, 0.20);
		vec3 wet = vec3(0.17, 0.22, 0.13);
		vec3 land = mix(dry, wet, rain) * (0.72 + here * 0.5);
		// 메마른 서쪽일수록 산이 험하다.
		land *= 1.0 + slope * mix(9.0, 3.5, rain);
		COLOR = vec4(land * light, 1.0);
	}
}
