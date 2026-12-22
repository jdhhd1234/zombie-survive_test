class_name SquadMarkers
extends Node3D
## 분대 이름표와 선택 표시.

const SELECTED := Color(1.0, 0.85, 0.2)
const IDLE := Color(0.92, 0.95, 1.0)
# 이보다 멀면 겹쳐서 읽을 수 없으므로 선택한 분대 이름만 보인다.
const LABEL_DISTANCE: float = 200.0

var _labels: Array[Label3D] = []
var _ring: MeshInstance3D


func setup(squads: Array[Squad], font: Font) -> void:
    for squad in squads:
        var label := Label3D.new()
        label.font = font
        label.font_size = 24
        label.outline_size = 8
        label.pixel_size = 0.0012
        label.fixed_size = true
        label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        label.no_depth_test = true
        add_child(label)
        _labels.append(label)

    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.albedo_color = SELECTED
    var torus := TorusMesh.new()
    torus.inner_radius = 9.0
    torus.outer_radius = 10.0
    torus.material = material
    _ring = MeshInstance3D.new()
    _ring.mesh = torus
    _ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _ring.visible = false
    add_child(_ring)


func refresh(squads: Array[Squad], crowd: CrowdSystem, selected: int) -> void:
    _ring.visible = false
    var camera := get_viewport().get_camera_3d()
    for squad in squads:
        var label := _labels[squad.id]
        var center := crowd.get_group_center(squad.id)
        var near := camera.position.distance_to(center) < LABEL_DISTANCE
        label.visible = squad.soldiers > 0 and (near or squad.id == selected)
        if not label.visible:
            continue
        label.position = center + Vector3(0, 4, 0)
        label.text = squad.display_name
        label.modulate = IDLE
        if squad.id == selected:
            label.modulate = SELECTED
        if squad.id == selected:
            _ring.position = center + Vector3(0, 0.3, 0)
            # 확대하면 고리가 병사 한 명을 둘러쌀 만큼 작아진다.
            var ring_scale := clampf(
                    camera.position.distance_to(center) / 150.0, 0.12, 1.0)
            _ring.scale = Vector3.ONE * ring_scale
            _ring.visible = true
