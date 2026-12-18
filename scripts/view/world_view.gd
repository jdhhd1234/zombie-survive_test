class_name WorldView
extends Node3D
## 지면, 도로, 구역 표시, 건물을 배치하고 구역 상태를 색으로 보여준다.

const INFESTED := Color(0.85, 0.15, 0.1, 0.22)
const CONTROLLED := Color(0.2, 0.75, 0.3, 0.18)
const BASE := Color(0.2, 0.45, 0.9, 0.18)
const ROAD := Color(0.24, 0.24, 0.25)

# 2차 개편으로 추가한 장식 에셋. 파일이 없으면 배치하지 않는다.
const DECOR: Array[String] = [
    "props/base_gate", "props/watchtower", "props/gabion_wall",
    "props/gabion_corner", "props/sandbag_corner", "props/military_tent",
    "props/crate_stack", "props/barrel_cluster", "props/concrete_barrier",
    "props/chainlink_fence", "props/street_lamp", "props/traffic_light",
    "props/debris_pile", "props/tree_dead", "vehicles/military_truck",
    "vehicles/patrol_vehicle", "vehicles/wrecked_bus",
    "vehicles/wrecked_police_car",
]

# 지나갈 수 있는 장식(문은 통로, 가로등·신호등·나무는 기둥이 가늘다).
const PASSABLE: Array[String] = [
    "props/base_gate", "props/street_lamp", "props/traffic_light",
    "props/tree_dead",
]
# 막기는 하지만 몸을 숨길 수 없는 것(철망, 천막).
const NO_COVER: Array[String] = [
    "props/chainlink_fence", "props/military_tent",
]

var _overlays: Array[StandardMaterial3D] = []
var _labels: Array[Label3D] = []
var _placements: Dictionary = {}


func build(zones: Array[Zone], library: AssetLibrary) -> void:
    _add_plane(Vector3(200, 0, 0), Vector2(1000, 520),
            Color(0.55, 0.49, 0.38), 0.0)
    _add_roads()
    for zone in zones:
        _add_zone_overlay(zone, library.font)
        _plan_buildings(zone)
    _plan_base_walls()
    _plan_road_props()
    _plan_base_props()
    _plan_city_props(zones)
    for model in _placements:
        # 기존 에셋은 파일이 없어도 대체 도형으로 그리고, 장식은 있을 때만 그린다.
        if model in DECOR and not library.has_model(model):
            continue
        _add_models(library, model, _placements[model])


## 배치한 건물과 소품을 유닛의 충돌, 길찾기, 엄폐물로 등록한다.
func register_obstacles(crowd: CrowdSystem, library: AssetLibrary) -> void:
    crowd.clear_obstacles()
    for model in _placements:
        if model in PASSABLE:
            continue
        if model in DECOR and not library.has_model(model):
            continue
        var size := library.model_size(model)
        for placement: Transform3D in _placements[model]:
            crowd.add_obstacle(placement.origin, Vector2(size.x, size.z),
                    placement.basis.get_euler().y, not model in NO_COVER)


func refresh(zones: Array[Zone]) -> void:
    for zone in zones:
        var color := INFESTED
        if zone.controlled:
            color = CONTROLLED
        if zone.id == Scenario.BASE_ZONE and zone.controlled:
            color = BASE
        _overlays[zone.id].albedo_color = color
        _labels[zone.id].text = _label_text(zone)


func _label_text(zone: Zone) -> String:
    var lines: PackedStringArray = [zone.display_name]
    if zone.zombies > 0:
        lines.append("좀비 %d" % zone.zombies)
    if zone.civilians > 0:
        lines.append("생존자 %d" % zone.civilians)
    if zone.controlled and zone.supply_left() > 0.0:
        lines.append("수색 가능 물자 %d" % int(zone.supply_left()))
    if not zone.facility.is_empty():
        if zone.restored:
            lines.append("%s 가동" % zone.facility_name())
        else:
            lines.append("%s 정지 (%d%%)" % [
                zone.facility_name(), int(zone.repair * 100.0)])
    return "\n".join(lines)


func _add_roads() -> void:
    _add_plane(Vector3(205, 0, 0), Vector2(530, 10), ROAD, 0.02)
    for x in [135.0, 245.0, 355.0, 465.0]:
        _add_plane(Vector3(x, 0, 0), Vector2(10, 220), ROAD, 0.02)


func _add_zone_overlay(zone: Zone, font: Font) -> void:
    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    var plane := PlaneMesh.new()
    plane.size = zone.rect.size
    plane.material = material
    var overlay := MeshInstance3D.new()
    overlay.mesh = plane
    overlay.position = zone.center() + Vector3(0, 0.05, 0)
    overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(overlay)
    _overlays.append(material)

    var label := Label3D.new()
    label.font = font
    label.font_size = 28
    label.outline_size = 8
    label.pixel_size = 0.0012
    label.fixed_size = true
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.no_depth_test = true
    label.position = zone.center() + Vector3(0, 24, 0)
    add_child(label)
    _labels.append(label)


func _plan_buildings(zone: Zone) -> void:
    var c := zone.center()
    match zone.id:
        Scenario.BASE_ZONE:
            _place("buildings/command_post", c + Vector3(0, 0, -35), 0.0)
            _place("buildings/barracks", c + Vector3(-36, 0, -36), 0.0)
            _place("buildings/barracks", c + Vector3(36, 0, -36), 0.0)
            _place("buildings/field_hospital", c + Vector3(-38, 0, 0), 90.0)
            _place("buildings/supply_depot", c + Vector3(38, 0, 2), 90.0)
        1, 4:
            for i in 9:
                var model := "buildings/house_a"
                if (i + zone.id) % 2 == 0:
                    model = "buildings/house_b"
                var offset := Vector3(-32 + (i % 3) * 32, 0,
                        -32 + (i / 3) * 32)
                _place(model, c + offset, 90.0 * ((i * 7 + zone.id) % 4))
        2:
            _place("buildings/office", c + Vector3(-25, 0, -25), 0.0)
            _place("buildings/office", c + Vector3(25, 0, 25), 90.0)
            _place("buildings/shop", c + Vector3(25, 0, -25), 180.0)
            _place("buildings/shop", c + Vector3(-25, 0, 25), 0.0)
        3:
            _place("buildings/office", c + Vector3(-22, 0, -22), 0.0)
            _place("buildings/office", c + Vector3(22, 0, -22), 0.0)
            _place("buildings/field_hospital", c + Vector3(0, 0, 25), 0.0)
            _place("buildings/shop", c + Vector3(-28, 0, 28), 90.0)
        5:
            _place("buildings/power_plant", c, 0.0)
        6:
            _place("buildings/water_plant", c, 0.0)


func _plan_base_walls() -> void:
    for i in 20:
        var along := -57.0 + i * 6.0
        _place("props/wall_segment", Vector3(along, 0, -58), 0.0)
        _place("props/wall_segment", Vector3(along, 0, 58), 0.0)
        _place("props/wall_segment", Vector3(-58, 0, along), 90.0)
        # 동쪽 벽은 도시로 나가는 정문을 비운다.
        if absf(along) > 9.0:
            _place("props/wall_segment", Vector3(58, 0, along), 90.0)
    for z in [-8.0, 8.0]:
        _place("props/sandbags", Vector3(64, 0, z), 90.0)


func _plan_road_props() -> void:
    for i in 12:
        var x := 80.0 + i * 33.0
        var side := -3.0
        if i % 2 == 0:
            side = 3.0
        _place("props/wrecked_car", Vector3(x, 0, side),
                90.0 + 15.0 * (i % 5) - 30.0)


func _plan_base_props() -> void:
    # 동쪽 정문: 문 양옆의 빈칸을 방벽으로 채운다.
    _place("props/base_gate", Vector3(58, 0, 0), 90.0)
    for z in [-10.5, -7.5, 7.5, 10.5]:
        _place("props/gabion_wall", Vector3(58, 0, z), 90.0)
    for z in [-12.5, 12.5]:
        _place("props/sandbag_corner", Vector3(66, 0, z), 0.0)
    for x in [-55.0, 55.0]:
        for z in [-55.0, 55.0]:
            _place("props/watchtower", Vector3(x, 0, z), 0.0)
    for x in [-22.0, 0.0, 22.0]:
        _place("props/military_tent", Vector3(x, 0, 32), 0.0)
    for x in [34.0, 40.0, 46.0]:
        _place("props/crate_stack", Vector3(x, 0, 20), 0.0)
    _place("props/barrel_cluster", Vector3(30, 0, -16), 0.0)
    _place("props/barrel_cluster", Vector3(-30, 0, 18), 0.0)
    _place("vehicles/military_truck", Vector3(16, 0, 2), 90.0)
    _place("vehicles/military_truck", Vector3(16, 0, 12), 90.0)
    _place("vehicles/patrol_vehicle", Vector3(44, 0, -18), 90.0)
    # 도시로 나가는 길의 검문소
    _place("props/concrete_barrier", Vector3(70, 0, -3.5), 90.0)
    _place("props/concrete_barrier", Vector3(74, 0, 3.5), 90.0)


func _plan_city_props(zones: Array[Zone]) -> void:
    for i in 13:
        var x := 88.0 + i * 33.0
        var side := 7.0
        if i % 2 == 0:
            side = -7.0
        _place("props/street_lamp", Vector3(x, 0, side), 0.0)
    for x in [135.0, 245.0, 355.0, 465.0]:
        _place("props/traffic_light", Vector3(x + 7, 0, 7), 180.0)
        _place("props/traffic_light", Vector3(x - 7, 0, -7), 0.0)
    _place("vehicles/wrecked_bus", Vector3(300, 0, -1), 80.0)
    _place("vehicles/wrecked_police_car", Vector3(240, 0, 6), 35.0)
    _place("vehicles/wrecked_police_car", Vector3(362, 0, -6), 200.0)
    for at in [Vector3(185, 0, 7), Vector3(330, 0, -8), Vector3(420, 0, 6)]:
        _place("props/debris_pile", at, 0.0)
    for zone in zones:
        _plan_zone_props(zone)


func _plan_zone_props(zone: Zone) -> void:
    var c := zone.center()
    if zone.id == 1 or zone.id == 4:
        # 주택 사이 빈터에 마른 나무를 둔다.
        for offset in [Vector3(-16, 0, -16), Vector3(16, 0, 16),
                Vector3(16, 0, -16), Vector3(-16, 0, 16)]:
            _place("props/tree_dead", c + offset, 37.0 * zone.id)
    if zone.id == 5 or zone.id == 6:
        # 시설 둘레의 울타리. 한 칸이 4m다.
        for i in 11:
            var along := -20.0 + i * 4.0
            _place("props/chainlink_fence", c + Vector3(along, 0, -18), 0.0)
            _place("props/chainlink_fence", c + Vector3(along, 0, 18), 0.0)
        for i in 9:
            var along := -16.0 + i * 4.0
            _place("props/chainlink_fence", c + Vector3(-22, 0, along), 90.0)
            _place("props/chainlink_fence", c + Vector3(22, 0, along), 90.0)


func _place(model: String, at: Vector3, yaw_degrees: float) -> void:
    if not _placements.has(model):
        _placements[model] = []
    _placements[model].append(
            Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_degrees)), at))


func _add_models(
        library: AssetLibrary, model: String, transforms: Array
) -> void:
    var multimesh := MultiMesh.new()
    multimesh.transform_format = MultiMesh.TRANSFORM_3D
    multimesh.mesh = library.model_mesh(model)
    multimesh.instance_count = transforms.size()
    for i in transforms.size():
        multimesh.set_instance_transform(i, transforms[i])
    var instance := MultiMeshInstance3D.new()
    instance.multimesh = multimesh
    add_child(instance)


func _add_plane(
        center: Vector3, size: Vector2, color: Color, lift: float
) -> void:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 1.0
    var plane := PlaneMesh.new()
    plane.size = size
    plane.material = material
    var mesh := MeshInstance3D.new()
    mesh.mesh = plane
    mesh.position = center + Vector3(0, lift, 0)
    mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(mesh)
