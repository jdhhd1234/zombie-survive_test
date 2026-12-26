extends SceneTree
## 리그가 있는 유닛 GLB를 MultiMesh용 메시와 본 행렬 텍스처로 굽는다.
##
## godot --headless --path . --script res://tools/bake_units.gd
## 뒤에 "-- 이름"을 붙이면 그 유닛만 굽는다.
##
## 입력: assets/models/v2/units/{name}_lod0~3.glb (같은 리그, LOD 0에 클립)
## 출력: assets/models/v2/units/baked/
##   {name}_bones.res      본 행렬 텍스처 (RGBAH, 가로 본 수 × 3, 세로 프레임)
##   {name}_lod{n}.res     CUSTOM0에 본 번호와 가중치를 담은 메시.
##                         메타 "clips"에 CrowdSystem.set_unit_clips 표를,
##                         "bones"와 "joints"에 본 이름과 시작점을 담는다.

const SOURCE_DIR: String = "res://assets/models/v2/units/"
const OUT_DIR: String = "res://assets/models/v2/units/baked/"
const NEAR_SHADER: String = "res://assets/shaders/unit_near.gdshader"
const FAR_SHADER: String = "res://assets/shaders/unit_far.gdshader"
const LOD_FILES: int = 4
const FPS: float = 30.0
const MAX_FRAMES: int = 2048

# CrowdSystem.POSE_* 순서: 대기, 이동, 사격, 이동 사격, 재장전, 부상,
# 작업, 공격, 탐색, 감지, 엄폐 진입, 엄폐, 엄폐 사격, 무전 요청, 무전 수신,
# 붕대 감기, 앉은 부상병. 빈 문자열은 클립이 없는 자리다.
# 축소한 AI는 대기~작업, 공격만 쓴다. 나머지 자리는 비워 둔다.
const NO_EXTRA: Array[String] = ["", "", "", "", "", "", "", "", ""]
const POSE_CLIPS: Dictionary = {
    "infantry": [
        "idle_stand", "move_fwd", "fire_stand", "fire_walk",
        "reload_stand", "wounded_walk", "", "",
    ] + NO_EXTRA,
    "engineer": [
        "idle_stand", "move_fwd", "fire_stand", "fire_walk",
        "reload_stand", "wounded_walk", "repair", "",
    ] + NO_EXTRA,
    "zombie": ["idle_sway", "move_fwd", "", "", "", "", "", "bite"]
    + NO_EXTRA,
    "boomer": ["idle_sway", "move_fwd", "", "", "", "", "", "bite"]
    + NO_EXTRA,
    "flybat": ["idle_sway", "move_fwd", "", "", "", "", "", "bite"]
    + NO_EXTRA,
    "fester": ["idle_sway", "move_fwd", "", "", "", "", "", "bite"]
    + NO_EXTRA,
    "civilian": ["idle_stand", "move_fwd", "", "", "", "", "", ""]
    + NO_EXTRA,
}
# 이동 클립의 기준 속도(m/s). docs/asset_brief_v2.md 2장과 같다.
const MOVE_SPEEDS: Dictionary = {
    "infantry": 6.0, "engineer": 6.0, "zombie": 3.6, "civilian": 4.0,
    "boomer": 3.2, "flybat": 9.0, "fester": 6.0,
}
const FIRE_WALK_SPEED: float = 2.5
const WOUNDED_SPEED: float = 2.0
const ONE_SHOT_CLIPS: Array[String] = [
    "reload_stand", "alert_aim", "cover_dive",
]

var _failed: bool = false


func _process(_delta: float) -> bool:
    # 노드 전역 변환과 애니메이션 적용은 트리가 돌기 시작한 뒤에 된다.
    _bake_all()
    return true


func _bake_all() -> void:
    DirAccess.make_dir_recursive_absolute(
            ProjectSettings.globalize_path(OUT_DIR))
    var baked := 0
    var only := OS.get_cmdline_user_args()
    for unit_name: String in POSE_CLIPS:
        if not only.is_empty() and not unit_name in only:
            continue
        if not FileAccess.file_exists(SOURCE_DIR + unit_name + "_lod0.glb"):
            continue
        _bake_unit(unit_name)
        baked += 1
    print("baked units: %d" % baked)
    if _failed:
        quit(1)
    else:
        quit(0)


func _bake_unit(unit_name: String) -> void:
    var scene := _load_scene(SOURCE_DIR + unit_name + "_lod0.glb")
    if scene == null:
        return
    var skin_node := _find_skinned(scene)
    var player := _find_player(scene)
    if skin_node == null or player == null:
        _fail("%s: skinned mesh or AnimationPlayer missing" % unit_name)
        scene.free()
        return
    var skeleton := skin_node.get_node(skin_node.skeleton) as Skeleton3D
    var to_root := (scene.global_transform.affine_inverse()
            * skin_node.global_transform)
    var binds := _bind_poses(skin_node.skin, skeleton)

    var table := PackedFloat32Array()
    var poses: Array[Transform3D] = []
    var clip_names: Array = POSE_CLIPS[unit_name]
    for pose in clip_names.size():
        var clip: String = clip_names[pose]
        var start := poses.size() / skeleton.get_bone_count()
        var count := 0
        if clip != "" and player.has_animation(clip):
            count = _sample(player, skeleton, clip, to_root, binds, poses)
        elif clip != "":
            print("%s: clip %s missing, falls back to idle" % [
                unit_name, clip])
        var loop := 1.0
        if clip in ONE_SHOT_CLIPS:
            loop = 0.0
        table.append_array(PackedFloat32Array([
            start, count, _ref_speed(unit_name, pose), loop]))

    var frames := poses.size() / skeleton.get_bone_count()
    if frames == 0 or frames > MAX_FRAMES:
        _fail("%s: %d frames (need 1..%d)" % [unit_name, frames, MAX_FRAMES])
        scene.free()
        return
    var texture := _bone_texture(poses, skeleton.get_bone_count(), frames)
    var texture_path := OUT_DIR + unit_name + "_bones.res"
    ResourceSaver.save(texture, texture_path)
    texture = load(texture_path)
    print("%s: %d bones, %d frames" % [
        unit_name, skeleton.get_bone_count(), frames])

    for lod in LOD_FILES:
        var lod_scene := scene
        var lod_path := "%s%s_lod%d.glb" % [SOURCE_DIR, unit_name, lod]
        if lod > 0:
            # 아직 만들지 않은 LOD는 건너뛴다. 게임은 이전 정적 메시를 쓴다.
            if not FileAccess.file_exists(lod_path):
                continue
            lod_scene = _load_scene(lod_path)
        if lod_scene == null:
            continue
        var mesh := _bake_mesh(lod_scene, skeleton, lod, texture)
        if lod > 0:
            lod_scene.free()
        if mesh == null:
            _fail("%s lod%d: mesh bake failed" % [unit_name, lod])
            continue
        mesh.set_meta("clips", table)
        mesh.set_meta("bones", _bone_names(skeleton))
        mesh.set_meta("joints", _joints(binds))
        ResourceSaver.save(mesh, "%s%s_lod%d.res" % [OUT_DIR, unit_name, lod])
    scene.free()


func _ref_speed(unit_name: String, pose: int) -> float:
    if pose == CrowdSystem.POSE_MOVE:
        return MOVE_SPEEDS[unit_name]
    if pose == CrowdSystem.POSE_FIRE_MOVE:
        return FIRE_WALK_SPEED
    if pose == CrowdSystem.POSE_WOUNDED:
        return WOUNDED_SPEED
    return 0.0


func _sample(
        player: AnimationPlayer, skeleton: Skeleton3D, clip: String,
        to_root: Transform3D, binds: Array[Transform3D],
        poses: Array[Transform3D]) -> int:
    var length := player.get_animation(clip).length
    # 반복 클립은 끝 프레임(= 첫 프레임)을 빼고, 단발 클립은 끝까지 담는다.
    var count := maxi(1, roundi(length * FPS))
    if clip in ONE_SHOT_CLIPS:
        count += 1
    player.play(clip)
    for frame in count:
        player.seek(minf(frame / FPS, length), true)
        for bone in skeleton.get_bone_count():
            poses.append(to_root * skeleton.get_bone_global_pose(bone)
                    * binds[bone])
    player.stop()
    return count


func _bone_texture(
        poses: Array[Transform3D], bones: int, frames: int) -> ImageTexture:
    var image := Image.create_empty(bones * 3, frames, false,
            Image.FORMAT_RGBAH)
    for frame in frames:
        for bone in bones:
            var t := poses[frame * bones + bone]
            for row in 3:
                image.set_pixel(bone * 3 + row, frame, Color(
                        t.basis.x[row], t.basis.y[row], t.basis.z[row],
                        t.origin[row]))
    return ImageTexture.create_from_image(image)


func _bind_poses(skin: Skin, skeleton: Skeleton3D) -> Array[Transform3D]:
    # 텍스처 열은 스켈레톤 본 번호를 따른다. 스킨에 없는 본은 항등 행렬이다.
    var binds: Array[Transform3D] = []
    binds.resize(skeleton.get_bone_count())
    binds.fill(Transform3D.IDENTITY)
    for bind in skin.get_bind_count():
        var bone := _bind_bone(skin, bind, skeleton)
        if bone >= 0:
            binds[bone] = skin.get_bind_pose(bind)
    return binds


## 래그돌이 쓰는 본 이름과, 메시 좌표에서 본이 시작하는 자리
func _bone_names(skeleton: Skeleton3D) -> PackedStringArray:
    var names: PackedStringArray = []
    for bone in skeleton.get_bone_count():
        names.append(skeleton.get_bone_name(bone))
    return names


func _joints(binds: Array[Transform3D]) -> PackedVector3Array:
    var joints: PackedVector3Array = []
    for bind in binds:
        joints.append(bind.affine_inverse().origin)
    return joints


func _bind_bone(skin: Skin, bind: int, skeleton: Skeleton3D) -> int:
    var bone := skin.get_bind_bone(bind)
    if bone < 0:
        bone = skeleton.find_bone(skin.get_bind_name(bind))
    return bone


func _bake_mesh(
        scene: Node3D, skeleton: Skeleton3D, lod: int,
        bones_texture: Texture2D) -> ArrayMesh:
    var skin_node := _find_skinned(scene)
    if skin_node == null:
        return null
    var lod_skeleton := skin_node.get_node(skin_node.skeleton) as Skeleton3D
    var source := skin_node.mesh
    if source.get_surface_count() != 1:
        push_error("unit mesh must have exactly one surface")
        return null

    # 이 LOD의 스킨 번호를 LOD 0 스켈레톤 본 번호로 바꾼다.
    var bind_to_bone := PackedInt32Array()
    for bind in skin_node.skin.get_bind_count():
        var bone := _bind_bone(skin_node.skin, bind, lod_skeleton)
        bind_to_bone.append(
                skeleton.find_bone(lod_skeleton.get_bone_name(bone)))

    var arrays := source.surface_get_arrays(0)
    var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
    var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
    var vertex_count: int = arrays[Mesh.ARRAY_VERTEX].size()
    var per_vertex := bones.size() / vertex_count
    var custom := PackedFloat32Array()
    custom.resize(vertex_count * 4)
    for v in vertex_count:
        _write_skin(custom, v, bones, weights, per_vertex, bind_to_bone)

    arrays[Mesh.ARRAY_BONES] = null
    arrays[Mesh.ARRAY_WEIGHTS] = null
    arrays[Mesh.ARRAY_CUSTOM0] = custom
    var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT
            << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
            flags)
    mesh.surface_set_material(0, _material(
            source.surface_get_material(0), lod, bones_texture))
    return mesh


func _write_skin(
        custom: PackedFloat32Array, v: int, bones: PackedInt32Array,
        weights: PackedFloat32Array, per_vertex: int,
        bind_to_bone: PackedInt32Array) -> void:
    # 영향이 가장 큰 본 두 개만 남기고 합이 1이 되게 맞춘다.
    var first := -1
    var second := -1
    for k in per_vertex:
        var w := weights[v * per_vertex + k]
        if first < 0 or w > weights[v * per_vertex + first]:
            second = first
            first = k
        elif second < 0 or w > weights[v * per_vertex + second]:
            second = k
    var weight_a := weights[v * per_vertex + first]
    var weight_b := 0.0
    var bone_b := 0
    if second >= 0:
        weight_b = weights[v * per_vertex + second]
        bone_b = bind_to_bone[bones[v * per_vertex + second]]
    var total := maxf(weight_a + weight_b, 0.0001)
    custom[v * 4] = bind_to_bone[bones[v * per_vertex + first]]
    custom[v * 4 + 1] = bone_b
    custom[v * 4 + 2] = weight_a / total
    custom[v * 4 + 3] = weight_b / total


func _material(
        source: Material, lod: int, bones_texture: Texture2D) -> Material:
    var material := ShaderMaterial.new()
    if lod >= 2:
        material.shader = load(FAR_SHADER)
    else:
        material.shader = load(NEAR_SHADER)
    material.set_shader_parameter("bone_tex", bones_texture)
    var standard := source as BaseMaterial3D
    if standard != null:
        material.set_shader_parameter("albedo_color", standard.albedo_color)
        material.set_shader_parameter("albedo_tex", standard.albedo_texture)
        material.set_shader_parameter("use_vertex_color",
                standard.vertex_color_use_as_albedo)
    return material


func _load_scene(path: String) -> Node3D:
    var document := GLTFDocument.new()
    var state := GLTFState.new()
    if document.append_from_file(ProjectSettings.globalize_path(path),
            state) != OK:
        _fail("cannot read " + path)
        return null
    var scene := document.generate_scene(state) as Node3D
    # 전역 변환과 애니메이션 경로를 쓰려면 트리 안에 있어야 한다.
    root.add_child(scene)
    return scene


func _find_skinned(node: Node) -> MeshInstance3D:
    for child in node.find_children("*", "MeshInstance3D", true, false):
        var mesh_node := child as MeshInstance3D
        if mesh_node.skin != null:
            return mesh_node
    return null


func _find_player(node: Node) -> AnimationPlayer:
    var found := node.find_children("*", "AnimationPlayer", true, false)
    if found.is_empty():
        return null
    return found[0] as AnimationPlayer


func _fail(message: String) -> void:
    push_error(message)
    _failed = true
