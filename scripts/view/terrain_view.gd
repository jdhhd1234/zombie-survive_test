class_name TerrainView
extends Node3D
## 맵 생성기가 정한 땅, 도로, 철도, 차선을 그린다.

enum Ribbon { SIDEWALK, ASPHALT, RAIL_BED, STEEL }

const TEXTURES: String = "res://assets/textures/ground/"
const GROUND_SIZE := Vector2(7000.0, 5000.0)
# 띠마다 (높이, 텍스처, 색, 텍스처 한 장의 크기)
const RIBBONS: Dictionary = {
    Ribbon.SIDEWALK: [0.02, "concrete", Color(0.9, 0.9, 0.9),
            8.0],
    Ribbon.RAIL_BED: [0.022, "dirt", Color(0.72, 0.72, 0.75), 6.0],
    Ribbon.ASPHALT: [0.03, "asphalt", Color.WHITE, 14.0],
    Ribbon.STEEL: [0.06, "concrete", Color(0.55, 0.5, 0.48), 8.0],
}
# 바닥 표시마다 (크기, 색)
const MARKS: Dictionary = {
    StreetDresser.Mark.YELLOW: [Vector2(0.3, 3.0), Color(0.68, 0.56, 0.24)],
    StreetDresser.Mark.WHITE: [Vector2(0.22, 2.6), Color(0.66, 0.66, 0.62)],
    StreetDresser.Mark.TIE: [Vector2(2.6, 0.32), Color(0.2, 0.16, 0.13)],
}
const CUL_DE_SAC_RADIUS: float = 9.5
const DISC_SIDES: int = 14
const RAIL_BED_WIDTH: float = 5.0
const RAIL_GAUGE: float = 1.44
const RAIL_WIDTH: float = 0.14

const HILL_SIZE := Vector2(9000.0, 7500.0)
const HILL_STEP: float = 30.0
const HILL_GAP: float = 125.0  # 작전 지역 끝에서 산기슭까지

const WATER_HEIGHT: float = 0.012
const FENDER_SIZE := Vector3(0.35, 0.95, 4.0)  # 다리 난간 한 칸
const FENDER_COLOR := Color(0.62, 0.59, 0.53)
# 현수교. 탑은 다리 길이의 이 비율 자리에 선다
const TOWER_SHARES: Array[float] = [0.17, 0.83]
const TOWER_HEIGHT: float = 19.0
const TOWER_REACH: float = 6.2
const TOWER_COLOR := Color(0.5, 0.37, 0.26)
const CABLE_COLOR := Color(0.3, 0.29, 0.27)
const CABLE_PARTS: int = 28

var _shapes: Array[PackedVector3Array] = []  # 띠마다 삼각형 꼭짓점


func build(map: CityMap) -> void:
    _add_ground(map)
    if map.survey != null:
        for shore in map.survey.shores:
            _add_water(shore)
        _add_fenders(map.survey.fenders)
        if map.region.has_hills:
            _add_hills()
        if not map.survey.suspension.is_empty():
            _add_suspension(map.survey.suspension)
    _shapes.resize(Ribbon.size())
    for road in map.core.get_road_count():
        _shape_road(map.core, road)
    for layer: int in RIBBONS:
        _add_ribbon(_shapes[layer], RIBBONS[layer])


## 바닥 표시 하나의 메시. 자리는 CityMap.marks에 있다.
func mark_mesh(kind: int) -> Mesh:
    var material := StandardMaterial3D.new()
    material.albedo_color = MARKS[kind][1]
    material.roughness = 1.0
    var plane := PlaneMesh.new()
    plane.size = MARKS[kind][0]
    plane.material = material
    return plane


func _shape_road(core: MapGenerator, road: int) -> void:
    var points := core.get_road_points(road)
    if core.get_road_rank(road) == MapGenerator.ROAD_RAIL:
        _shape_strip(points, 0.0, RAIL_BED_WIDTH, Ribbon.RAIL_BED)
        for side: float in [-0.5, 0.5]:
            _shape_strip(points, RAIL_GAUGE * side, RAIL_WIDTH, Ribbon.STEEL)
        return
    var width := core.get_road_width(road)
    var curb := TexasRules.SIDEWALK_WIDTH
    _shape_strip(points, 0.0, width + curb * 2.0, Ribbon.SIDEWALK)
    _shape_strip(points, 0.0, width, Ribbon.ASPHALT)
    if core.is_cul_de_sac(road):
        var end := points[points.size() - 1]
        _shape_disc(end, CUL_DE_SAC_RADIUS + curb, Ribbon.SIDEWALK)
        _shape_disc(end, CUL_DE_SAC_RADIUS, Ribbon.ASPHALT)


## 꺾은선에서 옆으로 offset만큼 떨어진 띠
func _shape_strip(
        points: PackedVector2Array, offset: float, width: float, layer: int
) -> void:
    var left: PackedVector3Array = []
    var right: PackedVector3Array = []
    for i in points.size():
        var before := points[maxi(i - 1, 0)]
        var after := points[mini(i + 1, points.size() - 1)]
        var side := (after - before).normalized().orthogonal() * -1.0
        left.append(_lift(points[i] + side * (offset - width * 0.5)))
        right.append(_lift(points[i] + side * (offset + width * 0.5)))
    var corners: PackedVector3Array = []
    for i in points.size() - 1:
        corners.append_array([left[i], left[i + 1], right[i + 1],
                left[i], right[i + 1], right[i]])
    _shapes[layer].append_array(corners)


func _shape_disc(center: Vector2, radius: float, layer: int) -> void:
    var corners: PackedVector3Array = []
    for i in DISC_SIDES:
        corners.append(_lift(center))
        for turn: int in [i, i + 1]:
            corners.append(_lift(center + Vector2.from_angle(
                    TAU * turn / DISC_SIDES) * radius))
    _shapes[layer].append_array(corners)


func _lift(point: Vector2) -> Vector3:
    return Vector3(point.x, 0.0, point.y)


func _add_water(shore: PackedVector2Array) -> void:
    var corners: PackedVector3Array = []
    var normals: PackedVector3Array = []
    for index in Geometry2D.triangulate_polygon(shore):
        corners.append(_lift(shore[index]))
        normals.append(Vector3.UP)
    if corners.is_empty():
        push_warning("a shore could not be filled")
        return
    # 위에서 보이게 삼각형을 시계 방향으로 맞춘다.
    for i in range(0, corners.size(), 3):
        var turn := (corners[i + 1] - corners[i]).cross(
                corners[i + 2] - corners[i])
        if turn.y > 0.0:
            var last := corners[i + 1]
            corners[i + 1] = corners[i + 2]
            corners[i + 2] = last
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = corners
    arrays[Mesh.ARRAY_NORMAL] = normals
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var material := ShaderMaterial.new()
    material.shader = load("res://assets/shaders/water.gdshader")
    mesh.surface_set_material(0, material)
    _add_mesh(mesh, Vector3.UP * WATER_HEIGHT)


func _add_fenders(spots: Array[Transform3D]) -> void:
    if spots.is_empty():
        return
    var material := StandardMaterial3D.new()
    material.albedo_color = FENDER_COLOR
    var box := BoxMesh.new()
    box.size = FENDER_SIZE
    box.material = material
    var fenders := MultiMesh.new()
    fenders.transform_format = MultiMesh.TRANSFORM_3D
    fenders.mesh = box
    fenders.instance_count = spots.size()
    for i in spots.size():
        fenders.set_instance_transform(i, spots[i].translated(
                Vector3.UP * FENDER_SIZE.y * 0.5))
    var instance := MultiMeshInstance3D.new()
    instance.multimesh = fenders
    add_child(instance)


## 웨이코 현수교: 벽돌 탑 둘과 그 사이에 늘어진 줄
func _add_suspension(ends: PackedVector2Array) -> void:
    var brick := _flat_color(TOWER_COLOR)
    var steel := _flat_color(CABLE_COLOR)
    var ahead := (ends[1] - ends[0]).normalized()
    var side := ahead.orthogonal()
    var span := ends[0].distance_to(ends[1])
    var yaw := atan2(ahead.x, ahead.y)
    for share: float in TOWER_SHARES:
        var at := ends[0] + ahead * span * share
        for edge: float in [-1.0, 1.0]:
            _add_block(at + side * TOWER_REACH * edge, TOWER_HEIGHT * 0.5,
                    Vector3(3.0, TOWER_HEIGHT, 5.0), yaw, 0.0, brick)
        _add_block(at, TOWER_HEIGHT - 2.0,
                Vector3(TOWER_REACH * 2.0, 4.0, 4.2), yaw, 0.0, brick)
    for edge: float in [-1.0, 1.0]:
        var last := Vector3.ZERO
        for i in CABLE_PARTS + 1:
            var share := float(i) / CABLE_PARTS
            var at := ends[0] + ahead * span * share
            at += side * TOWER_REACH * edge
            var here := Vector3(at.x, _cable_height(share), at.y)
            if i > 0:
                var middle := (here + last) * 0.5
                _add_block(Vector2(middle.x, middle.z), middle.y,
                        Vector3(0.35, 0.35, here.distance_to(last)), yaw,
                        asin((last.y - here.y) / here.distance_to(last)),
                        steel)
            last = here


## 줄은 탑 꼭대기에서 가운데로 늘어지고, 탑 밖에서는 땅까지 곧게 내려온다.
func _cable_height(share: float) -> float:
    if share < TOWER_SHARES[0]:
        return lerpf(1.0, TOWER_HEIGHT, share / TOWER_SHARES[0])
    if share > TOWER_SHARES[1]:
        return lerpf(TOWER_HEIGHT, 1.0,
                (share - TOWER_SHARES[1]) / (1.0 - TOWER_SHARES[1]))
    var middle := (TOWER_SHARES[0] + TOWER_SHARES[1]) * 0.5
    var off := (share - middle) / (TOWER_SHARES[1] - middle)
    return lerpf(2.4, TOWER_HEIGHT, off * off)


func _flat_color(color: Color) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 1.0
    return material


func _add_block(
        at: Vector2, height: float, size: Vector3, yaw: float, pitch: float,
        material: Material
) -> void:
    var box := BoxMesh.new()
    box.size = size
    box.material = material
    var instance := MeshInstance3D.new()
    instance.mesh = box
    instance.transform = Transform3D(
            Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch),
            Vector3(at.x, height, at.y))
    add_child(instance)


func _add_ground(city: CityMap) -> void:
    var map := city.core
    var size := map.get_ground_size()
    var mask := Image.create_from_data(
            size.x, size.y, false, Image.FORMAT_RGB8, map.get_ground())
    var material := ShaderMaterial.new()
    material.shader = load("res://assets/shaders/ground.gdshader")
    material.set_shader_parameter(
            "mask_tex", ImageTexture.create_from_image(mask))
    for surface: String in ["grass", "dirt", "concrete"]:
        material.set_shader_parameter(
                surface + "_tex", load(TEXTURES + surface + ".png"))
    if city.survey != null:
        var tints: Array = RegionLook.TINTS[city.region.id]
        material.set_shader_parameter("dry_tint", tints[0])
        material.set_shader_parameter("lush_tint", tints[1])
        material.set_shader_parameter("bare_share",
                RegionLook.BARE.get(city.region.id, 0.0))
    var covered := map.get_ground_rect()
    material.set_shader_parameter("origin", covered.position)
    material.set_shader_parameter("extent", covered.size)
    var plane := PlaneMesh.new()
    plane.size = GROUND_SIZE
    plane.material = material
    var center := Scenario.AREA.get_center()
    _add_mesh(plane, Vector3(center.x, 0.0, center.y))


## 도시를 둘러싼 산. 모양은 셰이더가 만들고 유닛은 닿지 못한다.
func _add_hills() -> void:
    var material := ShaderMaterial.new()
    material.shader = load("res://assets/shaders/hills.gdshader")
    material.set_shader_parameter(
            "dirt_tex", load(TEXTURES + "dirt.png"))
    var valley := Scenario.AREA.grow(HILL_GAP)
    material.set_shader_parameter("valley_center", valley.get_center())
    material.set_shader_parameter("valley_half", valley.size * 0.5)
    var plane := PlaneMesh.new()
    plane.size = HILL_SIZE
    plane.subdivide_width = int(HILL_SIZE.x / HILL_STEP)
    plane.subdivide_depth = int(HILL_SIZE.y / HILL_STEP)
    plane.material = material
    # 셰이더가 꼭짓점을 들어 올리므로 상자를 미리 키워 잘리지 않게 한다.
    plane.custom_aabb = AABB(Vector3(-HILL_SIZE.x, -10.0, -HILL_SIZE.y) * 0.5,
            Vector3(HILL_SIZE.x, 700.0, HILL_SIZE.y))
    var center := Scenario.AREA.get_center()
    _add_mesh(plane, Vector3(center.x, 0.0, center.y))


func _add_ribbon(points: PackedVector3Array, look: Array) -> void:
    if points.is_empty():
        return
    var normals: PackedVector3Array = []
    normals.resize(points.size())
    normals.fill(Vector3.UP)
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = points
    arrays[Mesh.ARRAY_NORMAL] = normals
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var material := ShaderMaterial.new()
    material.shader = load("res://assets/shaders/paving.gdshader")
    material.set_shader_parameter(
            "surface_tex", load(TEXTURES + look[1] + ".png"))
    material.set_shader_parameter("tint", look[2])
    material.set_shader_parameter("tile", look[3])
    mesh.surface_set_material(0, material)
    _add_mesh(mesh, Vector3.UP * look[0])


func _add_mesh(mesh: Mesh, at: Vector3) -> void:
    var instance := MeshInstance3D.new()
    instance.mesh = mesh
    instance.position = at
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(instance)
