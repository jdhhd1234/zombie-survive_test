class_name CorpseView
extends Node3D
## 좀비가 죽은 자리에 시체를 눕힌다. 같은 자리에서 죽으면 위로 쌓인다.
## 병사와 생존자는 곧 좀비로 일어나고 부머는 산산조각 나므로 시체를 남기지 않는다.
## 하나가 좀비 한 종류를 맡는다.
## shortcut: 시체는 길을 막지 않는다. 시체 더미를 장벽으로 쓰려면 C++ 충돌에 넣는다.

const MAX_CORPSES: int = 1200  # 넘으면 가장 오래된 시체가 사라진다
const CRUSH_OVERKILL: float = 500.0  # 남아돈 피해가 이보다 크면 깔려 죽은 것이다
const CELL: float = 1.3  # 이 칸마다 쌓인 수를 센다
const LAYER: float = 0.24
const MAX_LAYERS: int = 7
const SCATTER: float = 0.35
const CRUSHED_THICKNESS: float = 0.35
const VIEW_RANGE: float = 420.0
# 시체 메시의 LOD와 그 LOD를 쓰는 가장 먼 카메라 거리. LOD 3은 누우면 형태가 깨진다
const LODS: Array[int] = [1, 2]
const NEAR_RANGE: float = 55.0
# 구운 좀비 동작에서 자세를 고를 프레임 범위(걷기와 물기)
const POSE_FRAMES := Vector2i(60, 113)
const FLYBAT_FRAMES := Vector2i(18, 30)
const TINT := Color(0.62, 0.5, 0.48)

var kind: int = Balance.KIND_ZOMBIE
var capacity: int = MAX_CORPSES

var _corpses: MultiMesh
var _instance := MultiMeshInstance3D.new()
var _meshes: Array[Mesh] = []
var _skins: Array[Material] = []
var _cells: Array[Vector2i] = []  # 시체 번호마다 놓인 칸
var _heights: Dictionary = {}  # 칸 -> 쌓인 수
var _next: int = 0
var _rng := RandomNumberGenerator.new()


func setup(library: AssetLibrary) -> void:
    _rng.seed = 42
    _corpses = MultiMesh.new()
    _corpses.transform_format = MultiMesh.TRANSFORM_3D
    _corpses.use_custom_data = true
    for lod in LODS:
        var mesh := library.unit_mesh(kind, lod)
        var skin := mesh.surface_get_material(0).duplicate()
        if skin is ShaderMaterial:
            skin.set_shader_parameter("albedo_color", TINT)
        _meshes.append(mesh)
        _skins.append(skin)
    _corpses.mesh = _meshes[0]
    _corpses.instance_count = capacity
    _corpses.visible_instance_count = 0
    _instance.multimesh = _corpses
    _instance.material_override = _skins[0]
    _instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _instance.custom_aabb = Scenario.VIEW_BOX
    add_child(_instance)


func count() -> int:
    return _cells.size()


## at이 있는 칸에 쌓인 시체 수
func height_at(at: Vector3) -> int:
    return _heights.get(_cell_of(at), 0)


## events: DEATH_EVENT_FIELDS개씩 (x, z, 방향, 종류, 남아돈 피해)
func add_deaths(events: PackedFloat32Array) -> void:
    var fields := CrowdSystem.DEATH_EVENT_FIELDS
    for i in range(0, events.size() - fields + 1, fields):
        if int(events[i + 3]) == kind:
            _lay(Vector3(events[i], 0.0, events[i + 1]), events[i + 2],
                    events[i + 4] >= CRUSH_OVERKILL)


func refresh(camera: RtsCamera) -> void:
    visible = camera.distance < VIEW_RANGE
    var level := 0
    if camera.distance > NEAR_RANGE:
        level = 1
    if _corpses.mesh != _meshes[level]:
        _corpses.mesh = _meshes[level]
        _instance.material_override = _skins[level]


func _lay(at: Vector3, heading: float, crushed: bool) -> void:
    var cell := _cell_of(at)
    if _cells.size() < capacity:
        _cells.append(cell)
    else:
        _heights[_cells[_next]] -= 1
        if _heights[_cells[_next]] <= 0:
            _heights.erase(_cells[_next])
        _cells[_next] = cell
    var layer := mini(_heights.get(cell, 0), MAX_LAYERS)
    _heights[cell] = _heights.get(cell, 0) + 1

    # 등이나 배로 눕히고 조금씩 기울여 더미가 자연스럽게 보이게 한다.
    var fall := PI * 0.5
    if _rng.randf() < 0.5:
        fall = -fall
    var turn := heading + _rng.randf_range(-0.9, 0.9)
    var lean := _rng.randf_range(-0.12, 0.12) * minf(layer, 2.0)
    var thickness := 1.0
    if crushed:
        thickness = CRUSHED_THICKNESS
    var basis := (Basis(Vector3.UP, turn) * Basis(Vector3.BACK, lean)
            * Basis(Vector3.RIGHT, fall)
            * Basis.from_scale(Vector3(1.0, 1.0, thickness)))
    # 모델 원점은 발밑이므로 눕힌 뒤 몸통 가운데가 죽은 자리에 오게 당긴다.
    var middle := basis * Vector3(0.0, 0.9, 0.0)
    middle.y = 0.0
    var spot := at - middle + Vector3(
            _rng.randf_range(-SCATTER, SCATTER),
            0.26 * thickness + LAYER * layer,
            _rng.randf_range(-SCATTER, SCATTER))
    _corpses.set_instance_transform(_next, Transform3D(basis, spot))
    var frames := POSE_FRAMES
    if kind == Balance.KIND_FLYBAT:
        frames = FLYBAT_FRAMES
    _corpses.set_instance_custom_data(_next, Color(
            _rng.randi_range(frames.x, frames.y), 0.0, 0.0, 0.0))
    _next = (_next + 1) % capacity
    _corpses.visible_instance_count = _cells.size()


func _cell_of(at: Vector3) -> Vector2i:
    return Vector2i((Vector2(at.x, at.z) / CELL).floor())
