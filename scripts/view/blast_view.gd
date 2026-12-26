class_name BlastView
extends Node3D
## 포구 화염, 포탄 폭발, 차량과 부머의 큰 폭발, 무너지는 건물의 먼지.
## 한 번 터지고 스스로 사라지는 입자로 그린다.

signal shook(at: Vector3, strength: float)  # 카메라를 흔들 만큼 큰 폭발

const FIRE_COLOR := Color(1.0, 0.45, 0.08)
const CORE_COLOR := Color(1.0, 0.92, 0.6)
const SMOKE_COLOR := Color(0.6, 0.57, 0.52, 0.55)
const DUST_COLOR := Color(0.62, 0.54, 0.42, 0.7)
const DIRT_COLOR := Color(0.24, 0.19, 0.14)
const BLACK_SMOKE := Color(0.13, 0.12, 0.115, 0.6)
const GORE_COLOR := Color(0.5, 0.05, 0.03)
const ACID_COLOR := Color(0.75, 0.9, 0.2)
const EMBER_COLOR := Color(1.0, 0.5, 0.12)
const SCORCH_COLOR := Color(0.05, 0.045, 0.04, 0.85)
const MAX_SCORCHES: int = 48
const LIGHT_TIME: float = 0.18
const LIGHT_ENERGY: float = 6.0
# 항공 폭탄의 섬광과 떨어진 자리에 남는 불
const BOMB_FLASH_TIME: float = 0.6
const BOMB_FLASH_ENERGY: float = 14.0
const BOMB_BURN_TIME: float = 9.0
const BOMB_SMOKE := Color(0.17, 0.15, 0.135, 0.82)
const WALL_COLOR := Color(0.44, 0.37, 0.28, 0.85)
# 버섯구름의 갓이 피어나는 때와, 반지름에 대한 높이
const CAP_REACH: float = 20.0  # 이보다 큰 폭탄만 갓이 핀다
const CAP_DELAY: float = 0.4
const CAP_RISE: float = 1.25
const RING_TIME: float = 0.45

var _soft_texture: GradientTexture2D
var _scorches: Array[MeshInstance3D] = []
var _marked: int = 0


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


## 기관포탄이나 미사일처럼 작은 폭발
func explode_small(at: Vector3) -> void:
    var center := at + Vector3.UP * 0.5
    var fire := _puff(center, FIRE_COLOR, 10, 0.28, 1.7, 2)
    _aim(fire, Vector3.UP, 85.0, 2.0, 7.0)
    var smoke := _puff(center, SMOKE_COLOR, 8, 1.2, 2.0)
    _aim(smoke, Vector3.UP, 60.0, 1.0, 4.0)
    _aim(_chunks(center, DIRT_COLOR, 7, 0.16), Vector3.UP, 55.0, 4.0, 11.0)


## 항공 폭탄. reach는 피해 반지름이고, 클수록 불기둥, 버섯구름, 흔들림이 크다.
func explode_bomb(at: Vector3, reach: float) -> void:
    var size := reach / 8.0
    var center := at + Vector3.UP * 2.0
    _fireball(center, size)
    # 불기둥이 솟고 그 뒤로 검은 연기가 버섯처럼 오른다.
    var pillar := _puff(center, FIRE_COLOR, 26, 1.1, 3.4 * size, 2)
    _aim(pillar, Vector3.UP, 13.0, 9.0 * size, 21.0 * size)
    pillar.damping_min = 8.0 * size
    pillar.damping_max = 14.0 * size
    var column := _puff(center, BOMB_SMOKE, 34, 9.0, 6.5 * size)
    _aim(column, Vector3.UP, 9.0, 4.0 * size, 17.0 * size)
    column.damping_min = 5.0 * size
    column.damping_max = 6.0 * size
    var cloud := _puff(center, BOMB_SMOKE, 24, 7.0, 7.5 * size)
    _aim(cloud, Vector3.UP, 75.0, 3.0 * size, 9.0 * size)
    cloud.damping_min = 4.0 * size
    cloud.damping_max = 6.0 * size
    if reach > CAP_REACH:
        var cap := create_tween()
        cap.tween_interval(CAP_DELAY)
        cap.tween_callback(_mushroom_cap.bind(
                at + Vector3.UP * reach * CAP_RISE, size))
    # 먼지가 땅을 훑으며 고리처럼 밀려난다.
    var wall := _puff(
            at + Vector3.UP * 1.5, WALL_COLOR, 60, 4.2, 5.4 * size)
    _aim(wall, Vector3.RIGHT, 180.0, reach * 1.5, reach * 2.1)
    wall.flatness = 1.0
    wall.damping_min = reach * 0.9
    wall.damping_max = reach * 1.2
    _aim(_chunks(center, DIRT_COLOR, 46, 0.2 * size), Vector3.UP, 48.0,
            9.0 * size, 17.0 * size)
    _aim(_chunks(center, EMBER_COLOR, 26, 0.12 * size, true), Vector3.UP,
            62.0, 8.0 * size, 16.0 * size)
    _shockwave(at, reach * 1.5)
    _shockwave(at + Vector3.UP * reach * 0.12, reach * 0.9)
    _flash(center + Vector3.UP * reach * 0.3, reach * 6.0,
            BOMB_FLASH_ENERGY, BOMB_FLASH_TIME)
    _scorch(at, reach * 0.75)
    burn(at + Vector3.UP * 0.6, BOMB_BURN_TIME)
    shook.emit(at, 0.55 * size)


## 기둥 꼭대기에서 옆으로 퍼지는 버섯구름의 갓. 속에는 아직 불이 있다.
func _mushroom_cap(at: Vector3, size: float) -> void:
    var fire := _puff(at, FIRE_COLOR, 14, 0.9, 5.0 * size, 2)
    _aim(fire, Vector3.UP, 180.0, 1.0 * size, 4.0 * size)
    fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
    fire.emission_sphere_radius = 2.6 * size
    var cap := _puff(at, BOMB_SMOKE, 34, 9.0, 8.5 * size)
    _aim(cap, Vector3.RIGHT, 180.0, 3.0 * size, 9.0 * size)
    cap.flatness = 0.75
    cap.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
    cap.emission_sphere_radius = 2.0 * size
    cap.damping_min = 3.0 * size
    cap.damping_max = 5.0 * size


## 폭탄이 떨어진 자리의 그을음. 오래된 것부터 지운다.
func _scorch(at: Vector3, reach: float) -> void:
    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    material.albedo_color = SCORCH_COLOR
    material.albedo_texture = _soft_texture
    var plane := PlaneMesh.new()
    plane.size = Vector2.ONE * reach * 2.0
    plane.material = material
    var mark := MeshInstance3D.new()
    mark.mesh = plane
    mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    # 겹친 자국끼리 깜빡이지 않게 조금씩 높인다.
    mark.position = Vector3(at.x, 0.07 + 0.002 * (_marked % MAX_SCORCHES),
            at.z)
    add_child(mark)
    _marked += 1
    _scorches.append(mark)
    if _scorches.size() > MAX_SCORCHES:
        _scorches.pop_front().queue_free()


## 미사일 꼬리의 연기 한 점
func smoke_dot(at: Vector3) -> void:
    _aim(_puff(at, SMOKE_COLOR, 3, 1.4, 1.6), Vector3.UP, 180.0, 0.0, 0.6)


## 전차가 부서지거나 세워 둔 차가 터질 때
func explode_vehicle(at: Vector3) -> void:
    var center := at + Vector3.UP
    _fireball(center, 1.5)
    var smoke := _puff(center + Vector3.UP * 1.5, BLACK_SMOKE, 34, 4.5, 6.0)
    _aim(smoke, Vector3.UP, 28.0, 4.0, 11.0)
    smoke.damping_min = 1.5
    smoke.damping_max = 3.0
    _aim(_chunks(center, Color(0.1, 0.1, 0.1), 30, 0.34), Vector3.UP, 65.0,
            9.0, 21.0)
    _shockwave(at, 9.0)
    _flash(center + Vector3.UP * 2.0, 40.0)
    shook.emit(at, 0.8)


## 부머의 폭발: 불덩이, 살점, 산성 체액, 바닥을 훑는 충격파
func explode_boomer(at: Vector3) -> void:
    var center := at + Vector3.UP * 1.2
    _fireball(center, 2.0)
    var acid := _puff(center, ACID_COLOR, 26, 0.7, 2.6, 3)
    _aim(acid, Vector3.UP, 88.0, 7.0, 19.0)
    acid.gravity = Vector3.DOWN * 14.0
    _aim(_chunks(center, GORE_COLOR, 46, 0.3), Vector3.UP, 75.0, 8.0, 22.0)
    var smoke := _puff(center, BLACK_SMOKE, 40, 4.0, 7.0)
    _aim(smoke, Vector3.UP, 45.0, 3.0, 12.0)
    smoke.damping_min = 2.0
    smoke.damping_max = 4.0
    _shockwave(at, 15.0)
    _flash(center + Vector3.UP * 2.0, 55.0)
    shook.emit(at, 1.2)


## 무너지는 건물의 먼지. height는 건물 높이다.
func dust(at: Vector3, height: float) -> void:
    var size := clampf(height * 0.55, 5.0, 18.0)
    var cloud := _puff(at, DUST_COLOR, 16, 5.5, size)
    _aim(cloud, Vector3.UP, 80.0, 2.0, 4.0 + height * 0.18)
    cloud.explosiveness = 0.35
    cloud.damping_min = 1.0
    cloud.damping_max = 2.5


## seconds 동안 불과 검은 연기를 낸다.
func burn(at: Vector3, seconds: float) -> void:
    var fire := _puff(at, FIRE_COLOR, 12, 0.7, 1.8, 2)
    _aim(fire, Vector3.UP, 20.0, 1.5, 3.5)
    var smoke := _puff(at + Vector3.UP, BLACK_SMOKE, 16, 4.0, 3.6)
    _aim(smoke, Vector3.UP, 12.0, 2.5, 4.5)
    for flame: CPUParticles3D in [fire, smoke]:
        flame.one_shot = false
        flame.explosiveness = 0.0
        flame.emitting = true
        var tween := flame.create_tween()
        tween.tween_interval(seconds)
        tween.tween_callback(flame.set_emitting.bind(false))
        tween.tween_interval(flame.lifetime)
        tween.tween_callback(flame.queue_free)


func _fireball(center: Vector3, size: float) -> void:
    var fire := _puff(center, FIRE_COLOR, 46, 0.75, 4.2 * size, 2)
    _aim(fire, Vector3.UP, 85.0, 5.0 * size, 14.0 * size)
    fire.damping_min = 6.0
    fire.damping_max = 12.0
    var core := _puff(center, CORE_COLOR, 18, 0.35, 3.6 * size, 3)
    _aim(core, Vector3.UP, 85.0, 2.0 * size, 8.0 * size)


## 바닥을 따라 퍼지는 고리
func _shockwave(at: Vector3, reach: float) -> void:
    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    material.albedo_color = Color(CORE_COLOR, 0.75)
    var torus := TorusMesh.new()
    torus.inner_radius = 0.86
    torus.outer_radius = 1.0
    torus.rings = 40
    torus.ring_segments = 4
    torus.material = material
    var ring := MeshInstance3D.new()
    ring.mesh = torus
    ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    ring.position = at + Vector3.UP * 0.4
    add_child(ring)
    var tween := create_tween().set_parallel()
    tween.tween_property(ring, "scale", Vector3(reach, 1.0, reach),
            RING_TIME).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
    tween.tween_property(material, "albedo_color:a", 0.0, RING_TIME)
    tween.chain().tween_callback(ring.queue_free)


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
    # 끄면 크기가 0인, 아직 나오지 않은 입자가 검은 원으로 그려진다.
    material.billboard_keep_scale = true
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
    return _chunks(at, DIRT_COLOR, 24, 0.22)


## 튀어 올랐다가 떨어지는 덩어리
func _chunks(
        at: Vector3, color: Color, amount: int, size: float,
        glowing: bool = false
) -> CPUParticles3D:
    var material := StandardMaterial3D.new()
    if glowing:
        material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.albedo_color = color
    var box := BoxMesh.new()
    box.size = Vector3.ONE * size
    box.material = material
    # 크게 튀는 덩어리일수록 오래 난다.
    var particles := _burst(at, box, amount, 1.6 + size * 0.7)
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


func _flash(
        at: Vector3, reach: float, energy: float = LIGHT_ENERGY,
        time: float = LIGHT_TIME
) -> void:
    var light := OmniLight3D.new()
    light.light_color = FIRE_COLOR
    light.light_energy = energy
    light.omni_range = reach
    light.position = at
    add_child(light)
    var tween := create_tween()
    tween.tween_property(light, "light_energy", 0.0, time)
    tween.tween_callback(light.queue_free)
