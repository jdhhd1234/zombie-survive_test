class_name WorldView
extends Node3D
## 건물과 소품을 세우고 구역 상태를 테두리 색으로 보여준다.
##
## 배치는 두 곳에서 할 수 있고 결과는 같다.
## - Godot 에디터: scenes/main.tscn의 World/Map에 assets/models의 glb를 끌어다 놓는다.
##   노드나 폴더에 그룹 "passable"(통과), "no_cover"(엄폐 불가)를 달 수 있다.
## - 코드: 아래 _place_from_code()에서 place()를 부른다.

const INFESTED := Color(0.75, 0.16, 0.1)
const CONTROLLED := Color(0.25, 0.65, 0.4)
const CRISIS := Color(1.0, 0.65, 0.15)
const BORDER_WIDTH: float = 0.7
# 블록 바닥: 주택가와 공원, 들판은 마른 잔디, 나머지는 콘크리트
const LAWN := Color(0.33, 0.35, 0.24)
const CONCRETE := Color(0.37, 0.38, 0.38)
const LAWN_BLOCKS: String = "RSPF"
const ROAD := Color(0.2, 0.205, 0.22)
const ROAD_HEIGHT: float = 0.015  # 장면의 도로(0.02)와 겹쳐도 깜박이지 않게
const DASH_COLOR := Color(0.72, 0.66, 0.42)
const DASH_STEP: float = 8.0

# 같은 모델이라도 이만한 칸마다 나눠 그려 화면 밖의 도시는 건너뛴다.
const CHUNK: float = 220.0
# 이보다 작은 소품은 멀리서 보이지 않으므로 그리지 않는다.
const SMALL_SIZE: float = 9.0
const SMALL_RANGE: float = 650.0

const PASSABLE_GROUP: StringName = &"passable"
const NO_COVER_GROUP: StringName = &"no_cover"

# 그룹을 달지 않아도 지나갈 수 있는 모델(문은 통로, 가로등·신호등·나무는 기둥이 가늘다).
const PASSABLE: Array[String] = [
    "props/base_gate", "props/street_lamp", "props/traffic_light",
    "props/tree_dead",
]
# 지나갈 수 있는 모델에서도 몸이 부딪히는 기둥(모델 좌표의 x, z).
# 긴 쪽을 지름으로 하는 원기둥이 된다.
const POSTS: Dictionary = {
    "props/base_gate": [
        Rect2(-4.0, -0.5, 0.6, 1.0), Rect2(3.4, -0.5, 0.6, 1.0),
    ],
    "props/street_lamp": [Rect2(-0.3, -0.3, 0.6, 0.6)],
    "props/traffic_light": [Rect2(-0.3, -1.5, 0.6, 0.6)],
    "props/tree_dead": [Rect2(-0.5, -0.5, 1.0, 1.0)],
}
# 그룹을 달지 않아도 몸을 숨길 수 없는 모델(철망, 천막).
const NO_COVER: Array[String] = [
    "props/chainlink_fence", "props/military_tent",
]

var _overlays: Array[StandardMaterial3D] = []
var _placements: Dictionary = {}  # 모델 -> 그릴 자리들
var _covers: Dictionary = {}  # 모델 -> 막고 엄폐도 되는 자리들
var _barriers: Dictionary = {}  # 모델 -> 막기만 하는 자리들


func build(zones: Array[Zone], library: AssetLibrary) -> void:
    for zone in zones:
        _add_zone_ground(zone)
    _collect_from_scene($Map, false, false)
    _place_from_code(zones)
    if not zones.is_empty():
        _add_roads()
        _add_block_grounds()
        _fill_city(zones, library)
    for model in _placements:
        _add_models(library, model, _placements[model])


## 배치한 건물과 소품을 유닛의 충돌, 길찾기, 엄폐물로 등록한다.
## margin(m)만큼 사방으로 부풀린다. 전차처럼 폭이 넓은 것의 길찾기에 쓴다.
func register_obstacles(
        crowd: CrowdSystem, library: AssetLibrary, margin: float = 0.0
) -> void:
    crowd.clear_obstacles()
    _register(crowd, library, _covers, true, margin)
    _register(crowd, library, _barriers, false, margin)
    # 전차(margin이 있는 지도)는 가는 기둥을 밟고 지나간다.
    if margin == 0.0:
        _register_posts(crowd)


func _register_posts(crowd: CrowdSystem) -> void:
    for model: String in POSTS:
        for placement: Transform3D in _placements.get(model, []):
            for post: Rect2 in POSTS[model]:
                var center := post.get_center()
                crowd.add_post(
                        placement * Vector3(center.x, 0.0, center.y),
                        maxf(post.size.x, post.size.y))


func _register(
        crowd: CrowdSystem,
        library: AssetLibrary,
        placements: Dictionary,
        cover: bool,
        margin: float,
) -> void:
    for model in placements:
        var bounds := library.model_mesh(model).get_aabb()
        for placement: Transform3D in placements[model]:
            var size := bounds.size * placement.basis.get_scale()
            crowd.add_obstacle(placement * bounds.get_center(),
                    Vector2(size.x, size.z) + Vector2.ONE * margin * 2.0,
                    placement.basis.get_euler().y, cover)


## 코드로 하나를 배치한다. model은 "props/sandbags"처럼 확장자를 뺀 이름이다.
func place(model: String, at: Vector3, yaw_degrees: float) -> void:
    _add_placement(model,
            Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_degrees)), at),
            false, false)


func refresh(zones: Array[Zone]) -> void:
    for zone in zones:
        var color := INFESTED
        match zone.status():
            Zone.Status.HELD:
                color = CONTROLLED
            Zone.Status.CRISIS:
                color = CRISIS
        _overlays[zone.id].albedo_color = color


## 구역 바닥판과 상태를 알리는 테두리
func _add_zone_ground(zone: Zone) -> void:
    var border := _flat(INFESTED)
    border.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    _overlays.append(border)
    var size := zone.rect.size
    for side: float in [-0.5, 0.5]:
        _add_plate(zone.center() + Vector3(0.0, 0.06, size.y * side),
                Vector2(size.x, BORDER_WIDTH), border)
        _add_plate(zone.center() + Vector3(size.x * side, 0.06, 0.0),
                Vector2(BORDER_WIDTH, size.y), border)
    if zone.id == Scenario.BASE_ZONE:
        _add_plate(zone.center() + Vector3.UP * 0.03, size, _flat(CONCRETE))


func _add_plate(at: Vector3, size: Vector2, material: Material) -> void:
    var plane := PlaneMesh.new()
    plane.size = size
    plane.material = material
    var instance := MeshInstance3D.new()
    instance.mesh = plane
    instance.position = at
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(instance)


func _flat(color: Color) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 1.0
    return material


## 바둑판 도로와 중앙선. 장면에 있는 첫 도로들과 같은 색으로 이어진다.
func _add_roads() -> void:
    var city := Scenario.city_area()
    var width := Scenario.BLOCK_STEP - Scenario.ZONE_SIZE
    var asphalt := _flat(ROAD)
    var dashes: Array[Transform3D] = []
    var turned := Basis(Vector3.UP, PI * 0.5)
    for i in Scenario.ROWS + 1:
        var start := Scenario.crossing(0, i)
        _add_plate(
                Vector3(city.get_center().x, ROAD_HEIGHT, start.y),
                Vector2(city.size.x + width, width), asphalt)
        var x := start.x
        if start.y == 0.0:
            x = -45.0  # 기지 안에서 시작하는 큰길
        while x < city.end.x:
            if _off_crossing(x - start.x):
                dashes.append(Transform3D(
                        Basis(), Vector3(x, 0.05, start.y)))
            x += DASH_STEP
    for i in Scenario.COLUMNS + 1:
        var start := Scenario.crossing(i, 0)
        _add_plate(Vector3(start.x, ROAD_HEIGHT, 0.0),
                Vector2(width, city.size.y), asphalt)
        var z := start.y
        while z < city.end.y:
            if _off_crossing(z - start.y):
                dashes.append(Transform3D(
                        turned, Vector3(start.x, 0.05, z)))
            z += DASH_STEP
    var plane := PlaneMesh.new()
    plane.size = Vector2(3.0, 0.3)
    plane.material = _flat(DASH_COLOR)
    _add_multimesh(plane, dashes)


func _off_crossing(along: float) -> bool:
    var step := Scenario.BLOCK_STEP
    return absf(along - roundf(along / step) * step) > 7.0


## 구역이 아닌 블록의 바닥판
func _add_block_grounds() -> void:
    var spots: Dictionary = {LAWN: [], CONCRETE: []}
    for row in Scenario.ROWS:
        for column in Scenario.COLUMNS:
            var center := Scenario.city_rect(column, row).get_center()
            spots[_ground_color(Scenario.block(column, row))].append(
                    Transform3D(Basis(), Vector3(center.x, 0.025, center.y)))
    for color: Color in spots:
        var plane := PlaneMesh.new()
        plane.size = Vector2.ONE * Scenario.ZONE_SIZE
        plane.material = _flat(color)
        _add_multimesh(plane, spots[color])


func _ground_color(kind: String) -> Color:
    if kind in LAWN_BLOCKS:
        return LAWN
    return CONCRETE


## 반복문이나 규칙으로 놓을 것은 여기에 적는다. 에디터 배치에 더해진다.
## 예: for i in 5:
##         place("props/sandbags", Vector3(70, 0, i * 3.0), 90.0)
func _place_from_code(zones: Array[Zone]) -> void:
    if zones.is_empty():
        return
    for at in Scenario.HOWITZERS:
        place("vehicles/howitzer", at, 90.0)
    # 기지와 도시 사이 길가
    place("buildings/gas_station", Vector3(112, 0, -20), 0.0)
    place("buildings/motel", Vector3(110, 0, 24), 180.0)
    # 북부 주택가, 상업지구, 병원지구
    place("props/water_tower", Vector3(214, 0, -100), 0.0)
    place("buildings/tower", Vector3(300, 0, -55), 0.0)
    place("buildings/tower", Vector3(342, 0, -58), 90.0)
    place("buildings/apartment", Vector3(259, 0, -55), 90.0)
    place("buildings/apartment", Vector3(300, 0, -82), 0.0)
    place("buildings/apartment", Vector3(300, 0, -28), 0.0)
    place("buildings/motel", Vector3(410, 0, -54), 0.0)
    place("buildings/apartment", Vector3(368, 0, -60), 90.0)
    place("buildings/apartment", Vector3(440, 0, -28), 0.0)
    place("buildings/tower", Vector3(450, 0, -78), 0.0)
    # 발전소, 정수장
    place("buildings/apartment", Vector3(260, 0, 85), 90.0)
    place("buildings/apartment", Vector3(260, 0, 60), 90.0)
    place("buildings/motel", Vector3(340, 0, 36), -90.0)
    place("props/water_tower", Vector3(340, 0, 85), 0.0)
    place("props/water_tower", Vector3(448, 0, 85), 0.0)
    place("buildings/apartment", Vector3(370, 0, 82), 90.0)
    place("buildings/motel", Vector3(372, 0, 32), 90.0)


## 남은 빈 곳을 도시로 채운다. 위에서 놓은 것과 장면의 것은 그대로 둔다.
func _fill_city(zones: Array[Zone], library: AssetLibrary) -> void:
    var plan := CityPlan.new(library, place)
    for model: String in _placements:
        for placement: Transform3D in _placements[model]:
            plan.occupy(model, placement)
    plan.build(zones)


## 맵 장면의 glb 노드를 배치 목록으로 옮기고 지운다. 같은 모델은 MultiMesh로
## 한 번에 그린다. glb가 아닌 노드(지면, 도로 등)는 장면에 그대로 남는다.
## 폴더에 단 그룹은 그 안의 모든 노드에 적용된다.
func _collect_from_scene(
        parent: Node, passable: bool, no_cover: bool
) -> void:
    for child in parent.get_children():
        var is_passable := passable or child.is_in_group(PASSABLE_GROUP)
        var is_no_cover := no_cover or child.is_in_group(NO_COVER_GROUP)
        var model := AssetLibrary.model_name(child.scene_file_path)
        if model.is_empty():
            _collect_from_scene(child, is_passable, is_no_cover)
            continue
        var node := child as Node3D
        if node.is_visible_in_tree():
            _add_placement(model, node.global_transform,
                    is_passable, is_no_cover)
        node.free()


func _add_placement(
        model: String,
        placement: Transform3D,
        passable: bool,
        no_cover: bool,
) -> void:
    _append(_placements, model, placement)
    if passable or model in PASSABLE:
        return
    if no_cover or model in NO_COVER:
        _append(_barriers, model, placement)
    else:
        _append(_covers, model, placement)


func _append(
        lists: Dictionary, model: String, placement: Transform3D
) -> void:
    if not lists.has(model):
        lists[model] = []
    lists[model].append(placement)


func _add_models(
        library: AssetLibrary, model: String, transforms: Array
) -> void:
    _add_multimesh(library.model_mesh(model), transforms)


func _add_multimesh(mesh: Mesh, transforms: Array) -> void:
    var chunks: Dictionary = {}
    for placement: Transform3D in transforms:
        var chunk := Vector2i((Vector2(placement.origin.x, placement.origin.z)
                / CHUNK).floor())
        if not chunks.has(chunk):
            chunks[chunk] = []
        chunks[chunk].append(placement)
    for chunk: Vector2i in chunks:
        _add_chunk(mesh, chunks[chunk])


func _add_chunk(mesh: Mesh, transforms: Array) -> void:
    var multimesh := MultiMesh.new()
    multimesh.transform_format = MultiMesh.TRANSFORM_3D
    multimesh.mesh = mesh
    multimesh.instance_count = transforms.size()
    for i in transforms.size():
        multimesh.set_instance_transform(i, transforms[i])
    var instance := MultiMeshInstance3D.new()
    instance.multimesh = multimesh
    if mesh.get_aabb().size.length() < SMALL_SIZE:
        instance.visibility_range_end = SMALL_RANGE
    add_child(instance)
