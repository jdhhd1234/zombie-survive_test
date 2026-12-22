class_name HordeView
extends Node3D
## 좀비가 울부짖어 동료에게 병사 위치를 알릴 때(CrowdSystem.get_shout_events)
## 지면에 붉은 파동을 그린다. 경보가 무리 사이로 번지는 모습이 보인다.

const MAX_RINGS: int = 256
const RING_TIME: float = 0.9
const RING_START: float = 1.0
const RING_END: float = 9.0
const RING_COLOR := Color(0.9, 0.12, 0.08, 0.55)

var _ages: PackedFloat32Array = []
var _positions: PackedVector3Array = []
var _rings: MultiMesh


func _ready() -> void:
    _rings = MultiMesh.new()
    _rings.transform_format = MultiMesh.TRANSFORM_3D
    _rings.use_colors = true
    _rings.mesh = _make_ring_mesh()
    _rings.instance_count = MAX_RINGS
    _rings.visible_instance_count = 0
    var instance := MultiMeshInstance3D.new()
    instance.multimesh = _rings
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    instance.custom_aabb = AABB(
            Vector3(-200, -10, -300), Vector3(900, 60, 600))
    add_child(instance)


## events: 울부짖은 좀비 위치 x, z
func add_shouts(events: PackedFloat32Array) -> void:
    for i in range(0, events.size() - 1, 2):
        if _ages.size() >= MAX_RINGS:
            _ages.remove_at(0)
            _positions.remove_at(0)
        _ages.append(0.0)
        _positions.append(Vector3(events[i], 0.08, events[i + 1]))


func _process(delta: float) -> void:
    var count := 0
    var kept_ages: PackedFloat32Array = []
    var kept_positions: PackedVector3Array = []
    for i in _ages.size():
        var age := _ages[i] + delta
        if age >= RING_TIME:
            continue
        kept_ages.append(age)
        kept_positions.append(_positions[i])
        var life := age / RING_TIME
        var radius := lerpf(RING_START, RING_END, life)
        _rings.set_instance_transform(count, Transform3D(
                Basis.from_scale(Vector3(radius, 1.0, radius)),
                _positions[i]))
        var color := RING_COLOR
        color.a *= 1.0 - life
        _rings.set_instance_color(count, color)
        count += 1
    _ages = kept_ages
    _positions = kept_positions
    _rings.visible_instance_count = count


func _make_ring_mesh() -> Mesh:
    var gradient := Gradient.new()
    gradient.set_color(0, Color(1, 1, 1, 0))
    gradient.set_color(1, Color(1, 1, 1, 0))
    gradient.add_point(0.82, Color(1, 1, 1, 0.15))
    gradient.add_point(0.93, Color(1, 1, 1, 1))
    var texture := GradientTexture2D.new()
    texture.gradient = gradient
    texture.fill = GradientTexture2D.FILL_RADIAL
    texture.fill_from = Vector2(0.5, 0.5)
    texture.fill_to = Vector2(1.0, 0.5)
    texture.width = 128
    texture.height = 128
    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    material.vertex_color_use_as_albedo = true
    material.albedo_texture = texture
    material.disable_receive_shadows = true
    var plane := PlaneMesh.new()
    plane.size = Vector2(2.0, 2.0)
    plane.material = material
    return plane
