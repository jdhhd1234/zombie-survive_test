class_name SquadMarkers
extends Node3D
## 선택한 병사 발밑의 고리. 이름과 수는 작전 지도(OpsMap)가 보여준다.

const COLOR := Color(1.0, 0.85, 0.2)
const RADIUS: float = 0.9
const MAX_GROWTH: float = 3.0

var _rings: MultiMesh


func setup(squads: Array[Squad]) -> void:
    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.albedo_color = COLOR
    var torus := TorusMesh.new()
    torus.inner_radius = RADIUS - 0.14
    torus.outer_radius = RADIUS
    torus.rings = 16
    torus.ring_segments = 4
    torus.material = material
    _rings = MultiMesh.new()
    _rings.transform_format = MultiMesh.TRANSFORM_3D
    _rings.mesh = torus
    _rings.instance_count = squads.size()
    _rings.visible_instance_count = 0
    var instance := MultiMeshInstance3D.new()
    instance.multimesh = _rings
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    instance.custom_aabb = Scenario.VIEW_BOX
    add_child(instance)


func refresh(
        squads: Array[Squad], crowd: CrowdSystem, selection: UnitSelection
) -> void:
    var camera := get_viewport().get_camera_3d()
    var count := 0
    for squad_id in selection.ids:
        if squads[squad_id].soldiers == 0:
            continue
        var at := crowd.get_group_center(squad_id) + Vector3.UP * 0.15
        # 멀리서도 고른 병사가 보이게 고리를 키운다.
        var growth := clampf(
                camera.position.distance_to(at) / 60.0, 1.0, MAX_GROWTH)
        _rings.set_instance_transform(count, Transform3D(
                Basis.from_scale(Vector3.ONE * growth), at))
        count += 1
    _rings.visible_instance_count = count
