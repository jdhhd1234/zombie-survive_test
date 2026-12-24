class_name BloodView
extends Node3D
## 유닛이 죽을 때(CrowdSystem.get_death_events) 네모난 핏방울을 튀기고
## 바닥에 도트 핏자국을 남긴다. 세게 맞거나 깔릴수록 많이 튄다.

const SHADER: Shader = preload("res://assets/shaders/blood_pixels.gdshader")
const MAX_DROPS: int = 4000
const MAX_POOLS: int = 1500
const MIN_DROPS: int = 10
const MAX_BURST: int = 44
const OVERKILL_PER_DROP: float = 18.0
const DROP_SIZES := Vector2(0.06, 0.17)
const POOL_SIZES := Vector2(1.0, 1.9)
const POOL_GROWTH: float = 1.7  # 깔려 죽은 자리의 핏자국 배율
const POOL_HEIGHT: float = 0.07
const POOL_PIXELS: int = 16
const COLORS: Array[Color] = [
    Color(0.62, 0.02, 0.02), Color(0.42, 0.01, 0.02), Color(0.78, 0.06, 0.04),
]

var _drops: MultiMesh
var _pools: MultiMesh
var _material: ShaderMaterial
var _clock: float = 0.0
var _next_drop: int = 0
var _next_pool: int = 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
    _rng.seed = 41
    _material = ShaderMaterial.new()
    _material.shader = SHADER
    var dot := QuadMesh.new()
    dot.material = _material
    _drops = _add_layer(dot, MAX_DROPS, true)
    _pools = _add_layer(_pool_mesh(), MAX_POOLS, false)


## 지금까지 남은 핏자국 수
func pool_count() -> int:
    return _pools.visible_instance_count


## events: DEATH_EVENT_FIELDS개씩 (x, z, 방향, 종류, 남아돈 피해)
func add_deaths(events: PackedFloat32Array) -> void:
    var fields := CrowdSystem.DEATH_EVENT_FIELDS
    for i in range(0, events.size() - fields + 1, fields):
        var overkill := events[i + 4]
        var at := Vector3(events[i], 0.0, events[i + 1])
        var burst := mini(
                MAX_BURST, MIN_DROPS + int(overkill / OVERKILL_PER_DROP))
        for drop in burst:
            _add_drop(at, burst)
        _add_pool(at, overkill >= CorpseView.CRUSH_OVERKILL)


func _process(delta: float) -> void:
    _clock += delta
    _material.set_shader_parameter("clock", _clock)


func _add_drop(at: Vector3, burst: int) -> void:
    var angle := _rng.randf_range(0.0, TAU)
    var reach := _rng.randf_range(0.4, 2.2 + burst * 0.08)
    # 태어난 시각은 변환의 y에 넣는다. custom data는 정밀도가 절반이라 시각을 못 담는다.
    _drops.set_instance_transform(_next_drop,
            Transform3D(Basis.IDENTITY, Vector3(at.x, _clock, at.z)))
    _drops.set_instance_custom_data(_next_drop, Color(
            sin(angle) * reach, _rng.randf_range(1.0, 6.0),
            cos(angle) * reach,
            _rng.randf_range(DROP_SIZES.x, DROP_SIZES.y)))
    _drops.set_instance_color(
            _next_drop, COLORS[_rng.randi_range(0, COLORS.size() - 1)])
    _next_drop = (_next_drop + 1) % MAX_DROPS
    _drops.visible_instance_count = maxi(
            _drops.visible_instance_count, _next_drop)


func _add_pool(at: Vector3, crushed: bool) -> void:
    var size := _rng.randf_range(POOL_SIZES.x, POOL_SIZES.y)
    if crushed:
        size *= POOL_GROWTH
    var basis := Basis(Vector3.UP, _rng.randf_range(0.0, TAU))
    # 겹친 핏자국이 서로 깜빡이지 않게 높이를 조금씩 달리한다.
    var spot := at + Vector3.UP * (POOL_HEIGHT + (_next_pool % 8) * 0.003)
    _pools.set_instance_transform(_next_pool, Transform3D(
            basis.scaled(Vector3(size, 1.0, size)), spot))
    _pools.set_instance_color(
            _next_pool, COLORS[_next_pool % 2].darkened(0.25))
    _next_pool = (_next_pool + 1) % MAX_POOLS
    _pools.visible_instance_count = maxi(
            _pools.visible_instance_count, _next_pool)


func _add_layer(mesh: Mesh, capacity: int, custom: bool) -> MultiMesh:
    var multimesh := MultiMesh.new()
    multimesh.transform_format = MultiMesh.TRANSFORM_3D
    multimesh.use_colors = true
    multimesh.use_custom_data = custom
    multimesh.mesh = mesh
    multimesh.instance_count = capacity
    multimesh.visible_instance_count = 0
    var instance := MultiMeshInstance3D.new()
    instance.multimesh = multimesh
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    instance.custom_aabb = Scenario.VIEW_BOX
    add_child(instance)
    return multimesh


## 가장자리가 들쭉날쭉한 도트 얼룩
func _pool_mesh() -> Mesh:
    var image := Image.create_empty(
            POOL_PIXELS, POOL_PIXELS, false, Image.FORMAT_RGBA8)
    var middle := (POOL_PIXELS - 1) * 0.5
    for y in POOL_PIXELS:
        for x in POOL_PIXELS:
            var gap := Vector2(x - middle, y - middle).length() / middle
            if gap < 0.5 + _rng.randf() * 0.45:
                image.set_pixel(x, y, Color.WHITE)
    var material := StandardMaterial3D.new()
    material.albedo_texture = ImageTexture.create_from_image(image)
    material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
    material.vertex_color_use_as_albedo = true
    material.roughness = 0.6
    var plane := PlaneMesh.new()
    plane.size = Vector2.ONE
    plane.material = material
    return plane
