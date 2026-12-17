class_name CrowdView
extends Node3D
## CrowdSystem이 만든 버퍼를 종류와 LOD별 MultiMesh로 그린다.

var _crowd: CrowdSystem
var _multimeshes: Array[MultiMesh] = []


func setup(crowd: CrowdSystem, library: AssetLibrary) -> void:
    _crowd = crowd
    for kind in CrowdSystem.UNIT_KIND_COUNT:
        var clips := library.unit_clips(kind)
        if not clips.is_empty():
            crowd.set_unit_clips(kind, clips)
        for lod in CrowdSystem.LOD_COUNT:
            var multimesh := MultiMesh.new()
            multimesh.transform_format = MultiMesh.TRANSFORM_3D
            # custom data = 애니메이션 프레임 (unit_skin.gdshaderinc)
            multimesh.use_custom_data = true
            multimesh.mesh = library.unit_mesh(kind, lod)
            var instance := MultiMeshInstance3D.new()
            instance.multimesh = multimesh
            instance.cast_shadow = (
                    GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
            # 컬링은 C++에서 하므로 엔진의 AABB 계산을 막는다.
            instance.custom_aabb = AABB(
                    Vector3(-200, -10, -300), Vector3(900, 60, 600))
            add_child(instance)
            _multimeshes.append(multimesh)


func _process(delta: float) -> void:
    var camera := get_viewport().get_camera_3d()
    if _crowd == null or camera == null:
        return
    _crowd.update_render(
            camera, get_viewport().get_visible_rect().size.y, delta)

    var index := 0
    for kind in CrowdSystem.UNIT_KIND_COUNT:
        for lod in CrowdSystem.LOD_COUNT:
            _upload(_multimeshes[index], kind, lod)
            index += 1


func _upload(multimesh: MultiMesh, kind: int, lod: int) -> void:
    var capacity := _crowd.get_capacity(kind, lod)
    if multimesh.instance_count != capacity:
        multimesh.instance_count = capacity
    var count := _crowd.get_visible_count(kind, lod)
    if count > 0:
        multimesh.buffer = _crowd.get_buffer(kind, lod)
    multimesh.visible_instance_count = count
