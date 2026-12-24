shader_type spatial;
// 튀는 피 조각. 위치 계산을 GPU에서 하므로 조각이 많아도 CPU는 생길 때만 일한다.
// 인스턴스 변환의 y = 태어난 시각, INSTANCE_CUSTOM = (속도 x, y, z, 크기)
render_mode unshaded, shadows_disabled;
uniform float clock = 0.0;
uniform float life = 5.0;
const float START = 1.1;
const float GRAVITY = 9.0; // 가속도의 절반
const float FLOOR = 0.1;

void vertex() {
	float birth = MODEL_MATRIX[3].y;
	float age = clock - birth;
	vec3 speed = INSTANCE_CUSTOM.xyz;
	float land = (speed.y + sqrt(speed.y * speed.y + 4.0 * GRAVITY * (START - FLOOR)))
			/ (2.0 * GRAVITY);
	float t = clamp(age, 0.0, land);
	vec3 offset = speed * t;
	offset.y = START + speed.y * t - GRAVITY * t * t - birth;
	float size = INSTANCE_CUSTOM.w * (1.0 - smoothstep(life - 1.0, life, age));
	// 늘 카메라를 보는 정사각형이라 화면에서 도트 하나로 보인다.
	vec3 corner = INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y;
	VERTEX = corner * size + offset;
}

void fragment() {
	ALBEDO = COLOR.rgb;
}
