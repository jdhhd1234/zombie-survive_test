shader_type spatial;
// 화면 전체 사각형. 깊이로 땅과 건물의 위치를 되살려 아군 시야 밖을 어둡게 덮는다.
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D vision_tex : repeat_disable, filter_linear;
uniform vec2 origin;
uniform vec2 extent;
uniform vec4 dark : source_color = vec4(0.03, 0.05, 0.09, 0.5);

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, depth) * 2.0 - 1.0, 1.0);
	vec4 world = INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0);
	float seen = texture(vision_tex, (world.xz - origin) / extent).r;
	ALBEDO = dark.rgb;
	ALPHA = dark.a * (1.0 - smoothstep(0.25, 0.75, seen));
}
