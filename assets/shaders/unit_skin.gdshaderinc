// 본 행렬 텍스처로 MultiMesh 유닛을 움직인다. TECH_RENDERING.md 5장 참고.
// 메시 CUSTOM0 = (본 A, 본 B, 가중치 A, 가중치 B)
// INSTANCE_CUSTOM = (프레임 A, 프레임 B, 보간 비율, 색조 번호)
uniform highp sampler2D bone_tex : filter_nearest, repeat_disable;
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform bool use_vertex_color = false;

mat4 read_bone(int bone, int frame) {
	int x = bone * 3;
	vec4 r0 = texelFetch(bone_tex, ivec2(x, frame), 0);
	vec4 r1 = texelFetch(bone_tex, ivec2(x + 1, frame), 0);
	vec4 r2 = texelFetch(bone_tex, ivec2(x + 2, frame), 0);
	return transpose(mat4(r0, r1, r2, vec4(0.0, 0.0, 0.0, 1.0)));
}

mat4 read_pose(vec4 skin, int frame) {
#ifdef UNIT_FAR
	return read_bone(int(skin.x + 0.5), frame);
#else
	return read_bone(int(skin.x + 0.5), frame) * skin.z
			+ read_bone(int(skin.y + 0.5), frame) * skin.w;
#endif
}

void vertex() {
	mat4 pose = read_pose(CUSTOM0, int(INSTANCE_CUSTOM.x + 0.5));
#ifndef UNIT_FAR
	mat4 next_pose = read_pose(CUSTOM0, int(INSTANCE_CUSTOM.y + 0.5));
	pose = pose * (1.0 - INSTANCE_CUSTOM.z) + next_pose * INSTANCE_CUSTOM.z;
#endif
	VERTEX = (pose * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(mat3(pose) * NORMAL);
}

void fragment() {
	vec3 color = texture(albedo_tex, UV).rgb * albedo_color.rgb;
	if (use_vertex_color) {
		color *= COLOR.rgb;
	}
	ALBEDO = color;
	ROUGHNESS = 1.0;
}
