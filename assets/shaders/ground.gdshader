shader_type spatial;
// 땅 전체. C++ 맵 생성기가 만든 그림(콘크리트, 흙, 무성함)으로 네 텍스처를 섞는다.
render_mode specular_disabled;
uniform sampler2D mask_tex : repeat_disable, filter_linear;
uniform sampler2D grass_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D dirt_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D concrete_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec2 origin;
uniform vec2 extent;
uniform vec3 dry_tint : source_color = vec3(1.0, 0.95, 0.88);
uniform vec3 lush_tint : source_color = vec3(0.8, 0.88, 0.76);
uniform float bare_share = 0.0;
varying vec2 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 uv = (place - origin) / extent;
	// 그림 밖은 거울처럼 접어 들판이 이어지게 하고, 도시의 콘크리트는 뺀다.
	vec2 folded = 1.0 - abs(mod(uv, 2.0) - 1.0);
	vec3 mask = texture(mask_tex, folded).rgb;
	mask.r *= step(distance(uv, folded), 0.001);
	// 크기와 방향이 다른 두 장을 섞어 반복되는 무늬를 감춘다.
	vec2 turned = vec2(place.x * 0.8 - place.y * 0.6, place.x * 0.6 + place.y * 0.8);
	vec3 grass = mix(texture(grass_tex, place / 9.0).rgb, texture(grass_tex, turned / 31.0).rgb, 0.55);
	grass *= mix(dry_tint, lush_tint, mask.b);
	vec3 dirt = mix(texture(dirt_tex, place / 11.0).rgb, texture(dirt_tex, turned / 37.0).rgb, 0.5);
	// 밝은 곳부터 흙이 드러나게 해 경계를 얼룩지게 한다.
	float bare = smoothstep(0.35, 0.65, mask.g + bare_share + (dirt.r - 0.5) * 0.7);
	vec3 color = mix(grass, dirt, bare);
	color = mix(color, texture(concrete_tex, place / 12.0).rgb, smoothstep(0.3, 0.9, mask.r + (grass.g - 0.35) * 0.5));
	ALBEDO = color;
	ROUGHNESS = 1.0;
}
