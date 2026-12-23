shader_type canvas_item;
// 3D 화면을 굵은 픽셀로 다시 뽑고 색을 어둡고 차갑게 맞춘다. UI에는 닿지 않는다.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_nearest;
uniform float pixel_size = 2.0;
uniform float levels = 32.0;
uniform vec3 shadow_tint : source_color = vec3(0.42, 0.55, 0.68);
uniform vec3 light_tint : source_color = vec3(1.0, 0.94, 0.84);
uniform float saturation = 0.82;
uniform float vignette = 0.35;

void fragment() {
	vec2 size = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 cell = floor(SCREEN_UV * size / pixel_size);
	vec3 color = texture(screen, (cell + 0.5) * pixel_size / size).rgb;
	float luma = dot(color, vec3(0.3, 0.59, 0.11));
	color = mix(vec3(luma), color, saturation);
	color *= mix(shadow_tint, light_tint, smoothstep(0.0, 0.7, luma)) * 1.08;
	// 이웃 픽셀끼리 어긋나게 깎아 색 띠가 도트 무늬로 보이게 한다.
	float dither = (mod(cell.x + 2.0 * mod(cell.y, 2.0), 4.0) - 1.5) / 4.0;
	color = floor(color * levels + 0.5 + dither * 0.35) / levels;
	vec2 edge = SCREEN_UV - 0.5;
	COLOR = vec4(color * (1.0 - vignette * dot(edge, edge) * 2.0), 1.0);
}
