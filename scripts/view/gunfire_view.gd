class_name GunfireView
extends Node3D
## 사격 기록(CrowdSystem.get_shot_events)을 총구 화염, 탄 궤적, 피격 효과로 그린다.
## 한 발은 화염 -> 날아가는 탄 -> 맞은 곳의 피 또는 흙먼지 순서로 보인다.

const FLASH_TEXTURE_PATH: String = "res://assets/vfx/muzzle_flash_sheet.png"
const FLASH_FRAMES: int = 4
const MAX_SHOTS: int = 384

const MUZZLE_HEIGHT: float = 1.35
const MUZZLE_FORWARD: float = 1.0
const HIT_HEIGHT: float = 1.1
const MISS_HEIGHT: float = 0.05

const FLASH_TIME: float = 0.07
const FLASH_SIZE: float = 1.7
const TRACER_SPEED: float = 260.0
const TRACER_LENGTH: float = 4.0
const TRACER_WIDTH: float = 0.06
const IMPACT_TIME: float = 0.45
const BLOOD_SIZE: float = 0.9
const DUST_SIZE: float = 1.4

const FLASH_COLOR := Color(1.0, 0.72, 0.32)
const TRACER_COLOR := Color(1.0, 0.66, 0.2, 0.9)
const BLOOD_COLOR := Color(0.5, 0.04, 0.02, 0.9)
const DUST_COLOR := Color(0.66, 0.6, 0.5, 0.7)

var sound: BattleSound = null

var _shots: Array[ShotEffect] = []
var _flashes: MultiMesh
var _tracers: MultiMesh
var _impacts: MultiMesh
var _rng := RandomNumberGenerator.new()


## 한 발의 화면 효과. 데이터만 담는다.
class ShotEffect:
    var start: Vector3
    var end: Vector3
    var hit: bool
    var age: float = 0.0
    var travel_time: float
    var flash_frame: int
    var spin: float


func _ready() -> void:
    _rng.seed = 7
    _flashes = _add_layer(_make_flash_mesh())
    _tracers = _add_layer(_make_tracer_mesh())
    _impacts = _add_layer(_make_impact_mesh())


## events: SHOT_EVENT_FIELDS개씩 (쏜 x, z, 맞은 곳 x, z, 명중 여부, 표적 높이)
func add_shots(events: PackedFloat32Array) -> void:
    var fields := CrowdSystem.SHOT_EVENT_FIELDS
    var muzzles: Array[Vector3] = []
    for i in range(0, events.size() - fields + 1, fields):
        if _shots.size() >= MAX_SHOTS:
            _shots.pop_front()
        var from := Vector3(events[i], 0.0, events[i + 1])
        var to := Vector3(events[i + 2], 0.0, events[i + 3])
        var to_height := Vector3.UP * events[i + 5]
        _shots.append(_make_shot(from, to + to_height, events[i + 4] > 0.5))
        muzzles.append(from)
    if sound != null:
        sound.volley(muzzles)


## 총구와 맞은 곳의 높이까지 아는 한 발(전차 기관총과 포탄)
func add_tracer(start: Vector3, end: Vector3, hit: bool) -> void:
    if _shots.size() >= MAX_SHOTS:
        _shots.pop_front()
    _shots.append(_new_shot(start, end, hit))


## 지금 총구 화염이 보이는 사격 수
func flash_count() -> int:
    return _flashes.visible_instance_count


func _process(delta: float) -> void:
    var alive: Array[ShotEffect] = []
    for shot in _shots:
        shot.age += delta
        if shot.age < shot.travel_time + IMPACT_TIME:
            alive.append(shot)
    _shots = alive
    _draw_flashes()
    _draw_tracers()
    _draw_impacts()


func _make_shot(from: Vector3, to: Vector3, hit: bool) -> ShotEffect:
    var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
    var forward := Vector3.FORWARD
    if flat.length() > 0.01:
        forward = flat.normalized()
    var start := from + forward * MUZZLE_FORWARD + Vector3.UP * MUZZLE_HEIGHT
    var height := MISS_HEIGHT
    if hit:
        height = HIT_HEIGHT
    return _new_shot(start, to + Vector3.UP * height, hit)


func _new_shot(start: Vector3, end: Vector3, hit: bool) -> ShotEffect:
    var shot := ShotEffect.new()
    shot.start = start
    shot.end = end
    shot.hit = hit
    shot.travel_time = shot.start.distance_to(shot.end) / TRACER_SPEED
    shot.flash_frame = _rng.randi_range(0, FLASH_FRAMES - 1)
    shot.spin = _rng.randf_range(0.0, TAU)
    return shot


func _draw_flashes() -> void:
    var count := 0
    for shot in _shots:
        if shot.age >= FLASH_TIME:
            continue
        var fade := 1.0 - shot.age / FLASH_TIME
        var size := FLASH_SIZE * (0.7 + 0.3 * fade)
        _flashes.set_instance_transform(count, Transform3D(
                Basis.from_scale(Vector3.ONE * size), shot.start))
        _flashes.set_instance_color(count, FLASH_COLOR * fade)
        var frame := (shot.flash_frame + 0.5) / FLASH_FRAMES
        _flashes.set_instance_custom_data(
                count, Color(shot.spin, 0.0, frame, 0.0))
        count += 1
    _flashes.visible_instance_count = count


func _draw_tracers() -> void:
    var count := 0
    for shot in _shots:
        if shot.age >= shot.travel_time:
            continue
        var path := shot.end - shot.start
        var total := path.length()
        if total < 0.01:
            continue
        var head := minf(total, shot.age * TRACER_SPEED + TRACER_LENGTH)
        var tail := maxf(0.0, head - TRACER_LENGTH)
        var direction := path / total
        var center := shot.start + direction * (head + tail) * 0.5
        var basis := Basis.looking_at(direction, _up_for(direction))
        basis = basis.scaled_local(
                Vector3(TRACER_WIDTH, TRACER_WIDTH, head - tail))
        _tracers.set_instance_transform(count, Transform3D(basis, center))
        _tracers.set_instance_color(count, TRACER_COLOR)
        count += 1
    _tracers.visible_instance_count = count


func _draw_impacts() -> void:
    var count := 0
    for shot in _shots:
        var age := shot.age - shot.travel_time
        if age < 0.0:
            continue
        var life := age / IMPACT_TIME
        var color := DUST_COLOR
        var size := DUST_SIZE * (0.4 + 0.6 * life)
        if shot.hit:
            color = BLOOD_COLOR
            size = BLOOD_SIZE * (0.5 + 0.5 * life)
        color.a *= 1.0 - life
        var rise := Vector3.UP * life * 0.4
        _impacts.set_instance_transform(count, Transform3D(
                Basis.from_scale(Vector3.ONE * size), shot.end + rise))
        _impacts.set_instance_color(count, color)
        _impacts.set_instance_custom_data(
                count, Color(shot.spin, 0.0, 0.0, 0.0))
        count += 1
    _impacts.visible_instance_count = count


func _up_for(direction: Vector3) -> Vector3:
    if absf(direction.dot(Vector3.UP)) > 0.99:
        return Vector3.RIGHT
    return Vector3.UP


func _add_layer(mesh: Mesh) -> MultiMesh:
    var multimesh := MultiMesh.new()
    multimesh.transform_format = MultiMesh.TRANSFORM_3D
    multimesh.use_colors = true
    multimesh.use_custom_data = true
    multimesh.mesh = mesh
    multimesh.instance_count = MAX_SHOTS
    multimesh.visible_instance_count = 0
    var instance := MultiMeshInstance3D.new()
    instance.multimesh = multimesh
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    # 효과는 맵 어디에서나 생기므로 엔진의 AABB 계산을 막는다.
    instance.custom_aabb = Scenario.VIEW_BOX
    add_child(instance)
    return multimesh


func _make_flash_mesh() -> Mesh:
    var material := _effect_material(BaseMaterial3D.BLEND_MODE_ADD)
    material.albedo_texture = load(FLASH_TEXTURE_PATH)
    material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
    material.particles_anim_h_frames = FLASH_FRAMES
    material.particles_anim_v_frames = 1
    material.particles_anim_loop = false
    var quad := QuadMesh.new()
    quad.material = material
    return quad


func _make_tracer_mesh() -> Mesh:
    # 더하기 혼합은 밝은 땅 위에서 하얗게 날아가므로 일반 혼합으로 칠한다.
    var material := _effect_material(BaseMaterial3D.BLEND_MODE_MIX)
    var box := BoxMesh.new()
    box.material = material
    return box


func _make_impact_mesh() -> Mesh:
    var gradient := Gradient.new()
    gradient.set_color(0, Color(1, 1, 1, 1))
    gradient.set_color(1, Color(1, 1, 1, 0))
    gradient.add_point(0.45, Color(1, 1, 1, 0.55))
    var texture := GradientTexture2D.new()
    texture.gradient = gradient
    texture.fill = GradientTexture2D.FILL_RADIAL
    texture.fill_from = Vector2(0.5, 0.5)
    texture.fill_to = Vector2(1.0, 0.5)
    texture.width = 64
    texture.height = 64
    var material := _effect_material(BaseMaterial3D.BLEND_MODE_MIX)
    material.albedo_texture = texture
    material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
    var quad := QuadMesh.new()
    quad.material = material
    return quad


func _effect_material(
        blend: BaseMaterial3D.BlendMode
) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    material.blend_mode = blend
    material.vertex_color_use_as_albedo = true
    material.cull_mode = BaseMaterial3D.CULL_DISABLED
    material.disable_receive_shadows = true
    return material
