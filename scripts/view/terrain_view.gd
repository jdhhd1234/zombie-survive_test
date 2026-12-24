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

var _shapes: Array[PackedVector3Array] = []  # 띠마다 삼각형 꼭짓점


func build(map: CityMap) -> void:
    _add_ground(map.core)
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


func _add_ground(map: MapGenerator) -> void:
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
    material.set_shader_parameter("origin", Vector2(
            CrowdSystem.MAP_ORIGIN_X, CrowdSystem.MAP_ORIGIN_Z))
    material.set_shader_parameter("extent", Vector2(
            CrowdSystem.MAP_SIZE_X, CrowdSystem.MAP_SIZE_Z))
    var plane := PlaneMesh.new()
    plane.size = GROUND_SIZE
    plane.material = material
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
