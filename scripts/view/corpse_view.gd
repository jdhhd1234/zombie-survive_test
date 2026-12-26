class_name CorpseView
extends Node3D
## 좀비가 죽은 자리에 시체를 눕힌다. 같은 자리에서 죽으면 위로 쌓인다.
## 병사와 생존자는 곧 좀비로 일어나고 부머는 산산조각 나므로 시체를 남기지 않는다.
## 하나가 좀비 한 종류를 맡는다.
## 유닛에 부딪힌 시체만 래그돌(C++ CorpseSystem)이 되어 밀려나고, 멎으면 잠든다.
## 래그돌은 본 행렬을 텍스처 한 줄에 담아 따로 그린다.

const MAX_CORPSES: int = 1200  # 넘으면 가장 오래된 시체가 사라진다
const CRUSH_OVERKILL: float = 500.0  # 남아돈 피해가 이보다 크면 깔려 죽은 것이다
const CELL: float = 1.3  # 이 칸마다 쌓인 수를 센다
const LAYER: float = 0.24
const MAX_LAYERS: int = 7
const SCATTER: float = 0.35
const CRUSHED_THICKNESS: float = 0.35
const FLAT_SHARE: float = 0.5  # 차에 깔려 죽은 좀비 가운데 납작해지는 비율
# 본 이름의 앞부분 -> 래그돌에서 따라갈 몸의 부분. 나머지 본은 몸통을 따른다
const PARTS: Dictionary = {
    "head": CorpseSystem.PART_HEAD, "neck": CorpseSystem.PART_HEAD,
    "upper_arm.L": CorpseSystem.PART_ARM_L,
    "forearm.L": CorpseSystem.PART_ARM_L, "hand.L": CorpseSystem.PART_ARM_L,
    "upper_arm.R": CorpseSystem.PART_ARM_R,
    "forearm.R": CorpseSystem.PART_ARM_R, "hand.R": CorpseSystem.PART_ARM_R,
    "thigh.L": CorpseSystem.PART_LEG_L, "shin.L": CorpseSystem.PART_LEG_L,
    "foot.L": CorpseSystem.PART_LEG_L, "thigh.R": CorpseSystem.PART_LEG_R,
    "shin.R": CorpseSystem.PART_LEG_R, "foot.R": CorpseSystem.PART_LEG_R,
}
# CorpseSystem의 관절 순서대로, 그 자리에서 시작하는 본. 머리는 정수리까지 올린다
const JOINTS: Array[String] = [
    "pelvis", "upper_arm.L", "upper_arm.R", "head", "hand.L", "hand.R",
    "foot.L", "foot.R", "thigh.L", "thigh.R",
]
const HEAD_TOP := Vector3(0.0, 0.2, 0.0)
const VIEW_RANGE: float = 420.0
# 시체 메시의 LOD와 그 LOD를 쓰는 가장 먼 카메라 거리. LOD 3은 누우면 형태가 깨진다
const LODS: Array[int] = [1, 2]
const NEAR_RANGE: float = 55.0
# 구운 좀비 동작에서 자세를 고를 프레임 범위(걷기와 물기)
const POSE_FRAMES := Vector2i(60, 113)
const FLYBAT_FRAMES := Vector2i(18, 30)
const NOWHERE := Vector2i(1 << 30, 0)  # 칸에 놓이지 않은 시체(래그돌, 납작한 것)
const TINT := Color(0.62, 0.5, 0.48)

var kind: int = Balance.KIND_ZOMBIE
var capacity: int = MAX_CORPSES
var ragdolls: int = 72
var core := CorpseSystem.new()

var _corpses: MultiMesh
var _instance := MultiMeshInstance3D.new()
var _meshes: Array[Mesh] = []
var _skins: Array[Material] = []
var _cells: Array[Vector2i] = []  # 시체 번호마다 놓인 칸
var _heights: Dictionary = {}  # 칸 -> 쌓인 수
var _next: int = 0
var _dolls: MultiMeshInstance3D = null
var _doll_bones: ImageTexture = null
var _bone_count: int = 0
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
    core.setup(capacity, ragdolls)
    if _meshes[0].has_meta("joints"):
        _setup_ragdolls(_meshes[0])


## pushers: 유닛마다 CorpseSystem.PUSHER_FIELDS개. 차마다 (앞, 뒤)에 쌓인 수를 돌려준다.
func push(delta: float, pushers: PackedFloat32Array) -> PackedInt32Array:
    core.step(delta, pushers)
    for slot in core.take_awakened():
        _leave_cell(slot)
        _corpses.set_instance_transform(slot,
                Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
    var returned := core.take_returned()
    for i in range(0, returned.size(), 4):
        var at := Vector3(returned[i + 1], 0.0, returned[i + 2])
        _put(int(returned[i]), at, returned[i + 3], false)
    for slot in core.take_flattened():
        var place := _corpses.get_instance_transform(slot)
        place.basis *= Basis.from_scale(
                Vector3(1.0, 1.0, CRUSHED_THICKNESS))
        place.origin.y = 0.26 * CRUSHED_THICKNESS
        _corpses.set_instance_transform(slot, place)
        _leave_cell(slot)
    return core.get_loads()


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
    if visible and _dolls != null and core.take_moved():
        _doll_bones.update(_bone_image())
    var level := 0
    if camera.distance > NEAR_RANGE:
        level = 1
    if _corpses.mesh != _meshes[level]:
        _corpses.mesh = _meshes[level]
        _instance.material_override = _skins[level]


func _lay(at: Vector3, heading: float, crushed: bool) -> void:
    var slot := _next
    if _cells.size() < capacity:
        _cells.append(NOWHERE)
    else:
        _leave_cell(slot)
    _next = (_next + 1) % capacity
    _corpses.visible_instance_count = _cells.size()
    _put(slot, at, heading, crushed and _rng.randf() < FLAT_SHARE)


## 시체를 칸에서 뺀다. 위에 쌓인 시체는 내려오지 않는다.
func _leave_cell(slot: int) -> void:
    var cell := _cells[slot]
    if cell == NOWHERE:
        return
    _heights[cell] -= 1
    if _heights[cell] <= 0:
        _heights.erase(cell)
    _cells[slot] = NOWHERE


func _put(slot: int, at: Vector3, heading: float, crushed: bool) -> void:
    var cell := _cell_of(at)
    _cells[slot] = cell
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
    var place := Transform3D(basis, spot)
    _corpses.set_instance_transform(slot, place)
    var frames := POSE_FRAMES
    if kind == Balance.KIND_FLYBAT:
        frames = FLYBAT_FRAMES
    var frame := _rng.randi_range(frames.x, frames.y)
    _corpses.set_instance_custom_data(slot, Color(frame, 0.0, 0.0, 0.0))
    core.place(slot, place, frame, crushed)


## 구운 메시의 본 정보로 래그돌의 뼈대와, 누운 자세에서 이어 갈 시작점을 만든다.
func _setup_ragdolls(mesh: Mesh) -> void:
    var bones: PackedStringArray = mesh.get_meta("bones")
    var heads: PackedVector3Array = mesh.get_meta("joints")
    _bone_count = bones.size()
    var parts: PackedInt32Array = []
    for bone in bones:
        parts.append(PARTS.get(bone, CorpseSystem.PART_TORSO))
    var rest: PackedVector3Array = []
    var used: PackedInt32Array = []
    for joint in JOINTS:
        used.append(bones.find(joint))
        rest.append(heads[used[-1]])
    rest[JOINTS.find("head")] += HEAD_TOP
    core.set_rig(parts, rest)

    var skin := mesh.surface_get_material(0) as ShaderMaterial
    var texture: Texture2D = skin.get_shader_parameter("bone_tex")
    var image := texture.get_image()
    var points: PackedVector3Array = []
    for frame in range(POSE_FRAMES.x, POSE_FRAMES.y + 1):
        for joint in CorpseSystem.DOLL_POINTS:
            points.append(_posed(image, used[joint], frame, rest[joint]))
    core.set_poses(points, POSE_FRAMES.x)
    _add_doll_mesh(mesh)


## 본 행렬 텍스처(세 텍셀이 행렬의 세 줄)로 점을 옮긴다.
func _posed(
        image: Image, bone: int, frame: int, point: Vector3
) -> Vector3:
    var moved := Vector3.ZERO
    for row in 3:
        var line := image.get_pixel(bone * 3 + row, frame)
        moved[row] = Vector3(line.r, line.g, line.b).dot(point) + line.a
    return moved


func _add_doll_mesh(mesh: Mesh) -> void:
    var dolls := MultiMesh.new()
    dolls.transform_format = MultiMesh.TRANSFORM_3D
    dolls.use_custom_data = true
    dolls.mesh = mesh
    dolls.instance_count = ragdolls
    for row in ragdolls:
        dolls.set_instance_transform(row, Transform3D.IDENTITY)
        dolls.set_instance_custom_data(row, Color(row, row, 0.0, 0.0))
    _doll_bones = ImageTexture.create_from_image(_bone_image())
    var skin: ShaderMaterial = _skins[0].duplicate()
    skin.set_shader_parameter("bone_tex", _doll_bones)
    _dolls = MultiMeshInstance3D.new()
    _dolls.multimesh = dolls
    _dolls.material_override = skin
    _dolls.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _dolls.custom_aabb = Scenario.VIEW_BOX
    add_child(_dolls)


func _bone_image() -> Image:
    return Image.create_from_data(_bone_count * 3, ragdolls, false,
            Image.FORMAT_RGBAF, core.get_bones())


func _cell_of(at: Vector3) -> Vector2i:
    return Vector2i((Vector2(at.x, at.z) / CELL).floor())
