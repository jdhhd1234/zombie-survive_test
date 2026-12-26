class_name AssetLibrary
extends RefCounted
## glb 에셋을 메시 하나로 읽는다. 파일이 없으면 임시 도형을 돌려준다.

const MODEL_ROOT: String = "res://assets/models/"
# tools/bake_units.gd가 만든 애니메이션 메시. 있으면 정적 메시 대신 쓴다.
const BAKED_ROOT: String = "res://assets/models/v2/units/baked/"
const FONT_PATH: String = "res://assets/fonts/NanumGothic-Regular.ttf"
const UNIT_NAMES: Array[String] = [
    "infantry", "engineer", "zombie", "civilian", "boomer", "flybat",
    "fester",
]
const UNIT_COLORS: Array[Color] = [
    Color(0.33, 0.40, 0.25),
    Color(0.80, 0.62, 0.18),
    Color(0.45, 0.55, 0.40),
    Color(0.30, 0.45, 0.72),
    Color(0.70, 0.40, 0.15),
    Color(0.45, 0.18, 0.18),
    Color(0.60, 0.50, 0.62),
]
const UNIT_LOD_FILES: int = 4
const BLOCK_HEIGHT: float = 0.85  # 지붕이 기운 만큼 상자를 낮춘다

# 임시 도형 크기 (가로, 높이, 세로)
const MODEL_SIZES: Dictionary = {
    "buildings/command_post": Vector3(16, 6, 12),
    "buildings/barracks": Vector3(24, 5, 10),
    "buildings/field_hospital": Vector3(16, 5, 10),
    "buildings/supply_depot": Vector3(20, 6, 14),
    "buildings/power_plant": Vector3(30, 18, 24),
    "buildings/water_plant": Vector3(30, 10, 24),
    "buildings/house_a": Vector3(10, 6, 8),
    "buildings/house_b": Vector3(12, 7, 9),
    "buildings/shop": Vector3(18, 6, 12),
    "buildings/office": Vector3(16, 20, 16),
    "props/wall_segment": Vector3(6, 3, 0.6),
    "props/sandbags": Vector3(3, 1, 1),
    "props/wrecked_car": Vector3(4.5, 1.5, 1.8),
    "props/concrete_barrier": Vector3(3, 0.9, 0.6),
    "props/gabion_wall": Vector3(3, 2, 1),
    "props/gabion_corner": Vector3(1, 2, 1),
    "props/sandbag_corner": Vector3(2, 1, 2),
    "props/base_gate": Vector3(8, 4, 1),
    "props/watchtower": Vector3(3, 7, 3),
    "props/chainlink_fence": Vector3(4, 2.2, 0.1),
    "props/debris_pile": Vector3(4, 1, 3),
    "props/street_lamp": Vector3(0.6, 6, 0.6),
    "props/traffic_light": Vector3(0.6, 5, 3),
    "props/crate_stack": Vector3(2, 1.5, 2),
    "props/barrel_cluster": Vector3(1.5, 1.2, 1.5),
    "props/military_tent": Vector3(6, 3, 5),
    "props/tree_dead": Vector3(4, 7, 4),
    "vehicles/military_truck": Vector3(8, 3.2, 2.5),
    "vehicles/patrol_vehicle": Vector3(5.5, 2.4, 2.4),
    "vehicles/wrecked_bus": Vector3(12, 3.2, 2.6),
    "vehicles/wrecked_police_car": Vector3(4.8, 1.6, 1.9),
}
# 2차 개편 에셋은 v2 아래에 있다. 같은 이름이면 v2를 먼저 쓴다.
const V2_ROOT: String = "res://assets/models/v2/"

var font: Font = load(FONT_PATH)
var _cache: Dictionary = {}


func unit_mesh(kind: int, lod: int) -> Mesh:
    # shortcut: LOD 4(임포스터) 자리에 LOD 3 메시를 쓴다. 임포스터를 만들면 교체.
    var file_lod := mini(lod, UNIT_LOD_FILES - 1)
    var baked := _baked_mesh(kind, file_lod)
    if baked != null:
        return baked
    var path := "%sunits/%s_lod%d.glb" % [
        MODEL_ROOT, UNIT_NAMES[kind], file_lod]
    var mesh := _load_mesh(path)
    if mesh == null:
        mesh = _capsule(UNIT_COLORS[kind])
    return mesh


## CrowdSystem.set_unit_clips에 넘길 표. 구운 메시가 없으면 빈 배열이다.
func unit_clips(kind: int) -> PackedFloat32Array:
    var baked := _baked_mesh(kind, 0)
    if baked == null or not baked.has_meta("clips"):
        return PackedFloat32Array()
    return baked.get_meta("clips")


func model_mesh(model: String) -> Mesh:
    var mesh := _load_mesh(V2_ROOT + model + ".glb")
    if mesh == null:
        mesh = _load_mesh(MODEL_ROOT + model + ".glb")
    if mesh == null:
        mesh = _box(MODEL_SIZES.get(model, Vector3.ONE * 4.0))
    return mesh


## 아주 멀리서만 보이는 건물. 모델과 크기와 평균 색이 같은 상자다.
func block_mesh(model: String) -> Mesh:
    var mesh := model_mesh(model)
    var bounds := mesh.get_aabb()
    var color := Color(0.6, 0.57, 0.52)
    var skin := mesh.surface_get_material(0) as BaseMaterial3D
    if skin != null and skin.albedo_texture != null:
        var image := skin.albedo_texture.get_image()
        if image.is_compressed():
            image.decompress()
        image.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
        color = image.get_pixel(0, 0) * skin.albedo_color
    var box := BoxMesh.new()
    box.size = bounds.size * Vector3(1.0, BLOCK_HEIGHT, 1.0)
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 1.0
    var tool := SurfaceTool.new()
    var center := bounds.get_center()
    tool.append_from(box, 0, Transform3D(Basis.IDENTITY,
            Vector3(center.x, box.size.y * 0.5, center.z)))
    tool.set_material(material)
    return tool.commit()


## glb 경로를 모델 이름으로 바꾼다. assets/models의 glb가 아니면 빈 문자열이다.
static func model_name(path: String) -> String:
    if not path.begins_with(MODEL_ROOT) or path.get_extension() != "glb":
        return ""
    return path.trim_prefix(V2_ROOT).trim_prefix(MODEL_ROOT).get_basename()


func _baked_mesh(kind: int, lod: int) -> Mesh:
    var path := "%s%s_lod%d.res" % [BAKED_ROOT, UNIT_NAMES[kind], lod]
    if not ResourceLoader.exists(path):
        return null
    return load(path)


func _load_mesh(path: String) -> Mesh:
    if _cache.has(path):
        return _cache[path]
    var mesh: Mesh = null
    if ResourceLoader.exists(path):
        var scene: PackedScene = load(path)
        if scene != null:
            var root := scene.instantiate()
            mesh = _merge_meshes(root)
            root.free()
    _cache[path] = mesh
    return mesh


func _merge_meshes(root: Node) -> Mesh:
    # 노드가 여러 개인 에셋도 MultiMesh에 쓸 수 있게 메시 하나로 합친다.
    var merged := ArrayMesh.new()
    for node in root.find_children("*", "MeshInstance3D", true, false):
        var instance := node as MeshInstance3D
        if instance.mesh == null:
            continue
        var transform := _relative_transform(instance, root)
        for surface in instance.mesh.get_surface_count():
            var tool := SurfaceTool.new()
            tool.append_from(instance.mesh, surface, transform)
            tool.set_material(_plain_material(
                    instance.get_active_material(surface)))
            tool.commit(merged)
    if merged.get_surface_count() == 0:
        return null
    return merged


## 텍스처가 없는 모델(식물)은 꼭짓점 색으로 그린다.
func _plain_material(material: Material) -> Material:
    var plain := material as BaseMaterial3D
    if plain != null and plain.albedo_texture == null:
        plain.vertex_color_use_as_albedo = true
    return material


func _relative_transform(node: Node3D, root: Node) -> Transform3D:
    var transform := node.transform
    var parent := node.get_parent()
    while parent != null and parent != root:
        if parent is Node3D:
            transform = (parent as Node3D).transform * transform
        parent = parent.get_parent()
    return transform


func _capsule(color: Color) -> Mesh:
    var capsule := CapsuleMesh.new()
    capsule.radius = 0.3
    capsule.height = 1.8
    capsule.radial_segments = 8
    capsule.rings = 2
    return _offset_mesh(capsule, 0.9, color)


func _box(size: Vector3) -> Mesh:
    var box := BoxMesh.new()
    box.size = size
    return _offset_mesh(box, size.y * 0.5, Color(0.62, 0.6, 0.55))


func _offset_mesh(source: Mesh, lift: float, color: Color) -> Mesh:
    # 바닥이 원점에 오도록 올려서 실제 에셋과 같은 기준으로 맞춘다.
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    var tool := SurfaceTool.new()
    tool.append_from(source, 0, Transform3D(Basis(), Vector3(0, lift, 0)))
    tool.set_material(material)
    return tool.commit()
