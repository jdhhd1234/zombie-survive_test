class_name BlastView
extends Node3D
## 전차포의 포구 화염과 포탄 폭발. 한 번 터지고 스스로 사라지는 입자로 그린다.

const FIRE_COLOR := Color(1.0, 0.45, 0.08)
const CORE_COLOR := Color(1.0, 0.92, 0.6)
const SMOKE_COLOR := Color(0.6, 0.57, 0.52, 0.55)
const DUST_COLOR := Color(0.62, 0.54, 0.42, 0.7)
const DIRT_COLOR := Color(0.24, 0.19, 0.14)
const LIGHT_TIME: float = 0.18

var _soft_texture: GradientTexture2D


func _ready() -> void:
    var gradient := Gradient.new()
    gradient.set_color(0, Color(1, 1, 1, 1))
    gradient.set_color(1, Color(1, 1, 1, 0))
    gradient.add_point(0.4, Color(1, 1, 1, 0.8))
    _soft_texture = GradientTexture2D.new()
    _soft_texture.gradient = gradient
    _soft_texture.fill = GradientTexture2D.FILL_RADIAL
    _soft_texture.fill_from = Vector2(0.5, 0.5)
    _soft_texture.fill_to = Vector2(1.0, 0.5)


func muzzle(at: Vector3, direction: Vector3) -> void:
    var smoke := _puff(at, SMOKE_COLOR, 18, 1.4, 1.8)
    _aim(smoke, direction, 22.0, 2.0, 9.0)
    smoke.damping_min = 5.0
    smoke.damping_max = 8.0
    # 포구 폭풍이 차 앞의 흙먼지를 일으킨다.
    var ground := Vector3(at.x, 0.3, at.z)
    var dust := _puff(ground, DUST_COLOR, 16, 1.2, 2.0)
    _aim(dust, Vector3.UP, 85.0, 2.0, 5.0)
    var fire := _puff(at, FIRE_COLOR, 18, 0.2, 1.5, 2)
    _aim(fire, direction, 12.0, 6.0, 24.0)
    var core := _puff(at, CORE_COLOR, 8, 0.12, 0.9, 3)
    _aim(core, direction, 6.0, 4.0, 16.0)
    _flash(at + direction, 14.0)


func explode(at: Vector3) -> void:
    var center := at + Vector3.UP * 0.6
    var fire := _puff(center, FIRE_COLOR, 30, 0.5, 3.6, 2)
    _aim(fire, Vector3.UP, 80.0, 4.0, 13.0)
    var core := _puff(center, CORE_COLOR, 12, 0.25, 3.0, 3)
    _aim(core, Vector3.UP, 80.0, 2.0, 7.0)
    var smoke := _puff(center, SMOKE_COLOR, 30, 2.8, 4.2)
    _aim(smoke, Vector3.UP, 55.0, 2.0, 8.0)
    smoke.damping_min = 2.0
    smoke.damping_max = 4.0
    var dirt := _dirt(center)
    _aim(dirt, Vector3.UP, 50.0, 8.0, 18.0)
    _flash(center + Vector3.UP, 26.0)


func _aim(
        particles: CPUParticles3D,
        direction: Vector3,
        spread: float,
        slow: float,
        fast: float,
) -> void:
    particles.direction = direction
    particles.spread = spread
    particles.initial_velocity_min = slow
    particles.initial_velocity_max = fast


func _puff(
        at: Vector3,
        color: Color,
        amount: int,
        lifetime: float,
        size: float,
        priority: int = 0,
) -> CPUParticles3D:
    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    # 불꽃은 연기보다 나중에 그려야 가려지지 않는다. 더하기 혼합은 밝은 땅에서 안 보인다.
    material.render_priority = priority
    material.vertex_color_use_as_albedo = true
    material.albedo_texture = _soft_texture
    material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
    material.disable_receive_shadows = true
    var quad := QuadMesh.new()
    quad.size = Vector2.ONE * size
    quad.material = material
    var particles := _burst(at, quad, amount, lifetime)
    var fade := Gradient.new()
    fade.set_color(0, color)
    fade.set_color(1, Color(color, 0.0))
    particles.color_ramp = fade
    particles.gravity = Vector3.UP * 0.6
    var growth := Curve.new()
    growth.add_point(Vector2(0.0, 0.4))
    growth.add_point(Vector2(1.0, 1.0))
    particles.scale_amount_curve = growth
    return particles


func _dirt(at: Vector3) -> CPUParticles3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = DIRT_COLOR
    var box := BoxMesh.new()
    box.size = Vector3.ONE * 0.22
    box.material = material
    var particles := _burst(at, box, 24, 1.3)
    particles.gravity = Vector3.DOWN * 18.0
    particles.scale_amount_min = 0.5
    particles.scale_amount_max = 1.5
    return particles


func _burst(
        at: Vector3, mesh: Mesh, amount: int, lifetime: float
) -> CPUParticles3D:
    var particles := CPUParticles3D.new()
    particles.mesh = mesh
    particles.amount = amount
    particles.lifetime = lifetime
    particles.one_shot = true
    particles.explosiveness = 0.95
    particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    particles.position = at
    particles.finished.connect(particles.queue_free)
    add_child(particles)
    particles.emitting = true
    return particles


func _flash(at: Vector3, reach: float) -> void:
    var light := OmniLight3D.new()
    light.light_color = FIRE_COLOR
    light.light_energy = 6.0
    light.omni_range = reach
    light.position = at
    add_child(light)
    var tween := create_tween()
    tween.tween_property(light, "light_energy", 0.0, LIGHT_TIME)
    tween.tween_callback(light.queue_free)
