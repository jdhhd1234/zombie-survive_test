shader_type spatial;
// 길과 철도의 면. 월드 좌표로 텍스처를 입혀 겹친 면이 서로 구별되지 않는다.
render_mode specular_disabled, cull_disabled;
uniform sampler2D surface_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
uniform float tile = 10.0;
varying vec2 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	ALBEDO = texture(surface_tex, place / tile).rgb * tint;
	ROUGHNESS = 1.0;
}
