shader_type spatial;
// 부서지는 건물. 폴리곤마다 내구도와 떨어지는 시각을 state_tex에서 읽어 GPU에서 움직인다.
// CUSTOM0 = (폴리곤 중심 x, y, z, 폴리곤 번호), state_tex = (내구도, 떨어지는 시각)
render_mode cull_disabled, specular_disabled;
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform highp sampler2D state_tex : filter_nearest, repeat_disable;
uniform float clock = 0.0;
uniform float pile = 0.09; // 쌓인 잔해의 높이(원래 높이에 대한 비율)
const int WIDTH = 256;
const float GRAVITY = 4.9; // 가속도의 절반
const vec3 DUST = vec3(0.40, 0.37, 0.33);

varying float wear;
varying float fallen;
varying vec3 spot;

float hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

mat3 turn(vec3 axis, float angle) {
	float s = sin(angle);
	float c = cos(angle);
	float k = 1.0 - c;
	return mat3(
		vec3(k * axis.x * axis.x + c, k * axis.x * axis.y + axis.z * s, k * axis.x * axis.z - axis.y * s),
		vec3(k * axis.x * axis.y - axis.z * s, k * axis.y * axis.y + c, k * axis.y * axis.z + axis.x * s),
		vec3(k * axis.x * axis.z + axis.y * s, k * axis.y * axis.z - axis.x * s, k * axis.z * axis.z + c));
}

void vertex() {
	int id = int(CUSTOM0.w + 0.5);
	vec4 state = texelFetch(state_tex, ivec2(id % WIDTH, id / WIDTH), 0);
	vec3 center = CUSTOM0.xyz;
	vec3 local = VERTEX - center;
	float n = CUSTOM0.w;
	wear = 1.0 - state.r;
	fallen = 0.0;
	spot = VERTEX;
	if (state.g >= 0.0 && clock > state.g) {
		// 떨어진 폴리곤은 돌면서 떨어져 바닥에 흩어지고 그대로 남는다.
		float age = clock - state.g;
		float rest = 0.05 + hash(n + 3.1) * center.y * pile;
		float land = sqrt(max(center.y - rest, 0.0) / GRAVITY);
		float t = min(age, land);
		vec3 axis = normalize(vec3(hash(n) - 0.5, hash(n + 1.7) - 0.5, hash(n + 2.3) - 0.5) + 0.001);
		mat3 spin = turn(axis, t * (1.0 + 5.0 * hash(n + 5.0)));
		local = spin * local;
		NORMAL = spin * NORMAL;
		vec2 away = center.xz * 0.12 + vec2(hash(n + 7.0) - 0.5, hash(n + 8.0) - 0.5) * 2.4;
		center.xz += away * t;
		center.y -= GRAVITY * t * t;
		fallen = 1.0;
	} else {
		local *= 1.0 - 0.10 * wear;
	}
	VERTEX = center + local;
	VERTEX.y = max(VERTEX.y, 0.03);
}

void fragment() {
	vec3 color = texture(albedo_tex, UV).rgb * albedo_color.rgb;
	// 내구도가 줄수록 그을리고 금이 간다.
	vec3 cell = floor(spot * 3.0);
	float grain = hash(cell.x + cell.y * 57.0 + cell.z * 113.0);
	float crack = step(1.0 - wear * 0.35, grain) * (1.0 - fallen);
	color *= 1.0 - 0.25 * wear * (1.0 - fallen);
	color = mix(color, color * 0.4, crack);
	color = mix(color, DUST * (0.75 + 0.5 * grain), fallen * 0.6);
	if (!FRONT_FACING) {
		color = mix(DUST * 0.35, DUST * (0.6 + 0.4 * grain), fallen);
	}
	ALBEDO = color;
	ROUGHNESS = 1.0;
}
