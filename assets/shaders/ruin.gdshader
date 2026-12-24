shader_type spatial;
// 부서지는 건물. 덩어리의 자리와 회전, 내구도는 C++ RuinSystem이 계산해 state_tex로 넘긴다.
// CUSTOM0 = (덩어리 중심 x, y, z, 번호), state_tex = 덩어리마다 (자리 xyz, 내구도), (회전)
render_mode cull_disabled, specular_disabled;
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform highp sampler2D state_tex : filter_nearest, repeat_disable;
uniform bool concrete = false; // 부서져야 드러나는 콘크리트 속살
const int WIDTH = 256;
const vec3 DUST = vec3(0.40, 0.37, 0.33);

varying float wear;
varying float fallen;
varying vec3 spot;

float hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

vec3 turned(vec4 q, vec3 v) {
	return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}

void vertex() {
	int texel = int(CUSTOM0.w + 0.5) * 2;
	vec4 place = texelFetch(state_tex, ivec2(texel % WIDTH, texel / WIDTH), 0);
	vec4 turn = texelFetch(state_tex, ivec2((texel + 1) % WIDTH, (texel + 1) / WIDTH), 0);
	wear = 1.0 - place.w;
	fallen = step(place.w, 0.0);
	spot = VERTEX;
	VERTEX = place.xyz + turned(turn, VERTEX - CUSTOM0.xyz);
	NORMAL = turned(turn, NORMAL);
	VERTEX.y = max(VERTEX.y, 0.03);
}

void fragment() {
	vec3 cell = floor(spot * 3.0);
	float grain = hash(cell.x + cell.y * 57.0 + cell.z * 113.0);
	vec3 color = texture(albedo_tex, UV).rgb * albedo_color.rgb;
	if (concrete || !FRONT_FACING) {
		color = DUST * (0.7 + 0.35 * grain);
	}
	// 내구도가 줄수록 그을리고 금이 간다.
	float crack = step(1.0 - wear * 0.35, grain) * (1.0 - fallen);
	color *= 1.0 - 0.25 * wear * (1.0 - fallen);
	color = mix(color, color * 0.4, crack);
	color = mix(color, DUST * (0.75 + 0.5 * grain), fallen * 0.35);
	ALBEDO = color;
	ROUGHNESS = 1.0;
}
