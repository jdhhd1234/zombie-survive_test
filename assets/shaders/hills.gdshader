shader_type spatial;
// 도시를 둘러싼 사막의 산. 골짜기(valley) 안에서는 땅 밑에 숨고, 멀어질수록 솟는다.
render_mode specular_disabled;
uniform sampler2D dirt_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec2 valley_center;
uniform vec2 valley_half;
uniform float peak = 330.0;
uniform vec3 rock : source_color = vec3(0.56, 0.47, 0.41);
uniform vec3 sand : source_color = vec3(0.86, 0.82, 0.74);
uniform vec3 scrub : source_color = vec3(0.6, 0.62, 0.46);
varying vec3 spot;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
			mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

float hill(vec2 at) {
	vec2 away = max(abs(at - valley_center) - valley_half, vec2(0.0));
	// 산기슭의 선이 네모나지 않게 흔든다.
	float gap = length(away) - 60.0 * noise(at / 130.0);
	float rise = smoothstep(0.0, 900.0, gap);
	float ridge = 1.0 - abs(noise(at / 420.0) * 2.0 - 1.0);
	float shape = 0.25 + 0.55 * ridge * ridge + 0.2 * noise(at / 150.0);
	float bumps = (noise(at / 60.0) - 0.4) * 22.0 * smoothstep(20.0, 200.0, gap);
	return -3.0 + smoothstep(0.0, 30.0, gap) * 3.2 + rise * shape * peak + bumps;
}

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world.y = hill(world.xz);
	VERTEX.y = world.y;
	spot = world;
}

void fragment() {
	// 면마다 하나의 법선을 써서 깎인 바위처럼 보이게 한다.
	vec3 flat_normal = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	NORMAL = flat_normal;
	float up = normalize((INV_VIEW_MATRIX * vec4(flat_normal, 0.0)).xyz).y;
	vec3 grain = texture(dirt_tex, spot.xz / 40.0).rgb;
	vec3 color = mix(rock, sand, smoothstep(0.72, 0.93, up));
	float bush = smoothstep(0.62, 0.72, noise(spot.xz / 7.0)) * smoothstep(0.7, 0.9, up);
	color = mix(color, scrub, bush * 0.7);
	ALBEDO = color * grain;
	ROUGHNESS = 1.0;
}
