class_name WorldView
extends Node3D
## 건물과 소품을 세우고 구역 상태를 테두리 색으로 보여준다.
##
## 손으로 하는 배치는 두 곳에서 할 수 있고 결과는 같다.
## - Godot 에디터: scenes/main.tscn의 World/Map에 assets/models의 glb를 끌어다 놓는다.
##   노드나 폴더에 그룹 "passable"(통과), "no_cover"(엄폐 불가)를 달 수 있다.
## - 코드: 아래 _place_from_code()에서 place()를 부른다.
## 기지 밖의 도시와 자연은 CityMap이 정한 자리에 세운다.

const INFESTED := Color(0.75, 0.16, 0.1)
const CONTROLLED := Color(0.25, 0.65, 0.4)
const CRISIS := Color(1.0, 0.65, 0.15)
const BORDER_WIDTH: float = 0.7
const BASE_NODE: NodePath = ^"Map/포트 브래넌 기지"
const CONCRETE := Color(0.37, 0.38, 0.38)

# 같은 모델이라도 이만한 칸마다 나눠 그려 화면 밖의 도시는 건너뛴다.
const CHUNK: float = 220.0
const FAR_CHUNK: float = 900.0
const REACH: float = 60.0  # 작전 지역 밖으로 이만큼까지는 부서지고 길을 막는다
# 이보다 작은 소품은 멀리서 보이지 않으므로 그리지 않는다.
const SMALL_SIZE: float = 9.0
const SMALL_RANGE: float = 650.0
# 풀은 아주 많으므로 잘게 나눠 가까이에서만 그리고, 장애물로 세지 않는다.
const GRASS: String = "nature/grass_tuft"
const GRASS_CHUNK: float = 55.0
const GRASS_RANGE: float = 210.0

const PASSABLE_GROUP: StringName = &"passable"
const NO_COVER_GROUP: StringName = &"no_cover"

# 그룹을 달지 않아도 지나갈 수 있는 모델(문은 통로, 가로등·신호등·나무는 기둥이 가늘다).
const PASSABLE: Array[String] = [
    "props/base_gate", "props/street_lamp", "props/traffic_light",
    "props/tree_dead", "nature/live_oak", "nature/juniper",
    "nature/cedar_elm", "nature/mesquite", "nature/shrub",
    "nature/prickly_pear",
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
    "nature/live_oak": [Rect2(-0.6, -0.6, 1.2, 1.2)],
    "nature/juniper": [Rect2(-0.5, -0.5, 1.0, 1.0)],
    "nature/cedar_elm": [Rect2(-0.45, -0.45, 0.9, 0.9)],
    "nature/mesquite": [Rect2(-0.4, -0.4, 0.8, 0.8)],
}
# 그룹을 달지 않아도 몸을 숨길 수 없는 모델(철망, 천막).
const NO_COVER: Array[String] = [
    "props/chainlink_fence", "props/military_tent",
]

var breakables: Array[PropSite] = []  # 부술 수 있는 건물과 차. Ruins에 넘긴다

var _by_place: Dictionary = {}  # [모델, 자리] -> PropSite
var _overlays: Array[StandardMaterial3D] = []
var _placements: Dictionary = {}  # 모델 -> 그릴 자리들
var _covers: Dictionary = {}  # 모델 -> 막고 엄폐도 되는 자리들
var _barriers: Dictionary = {}  # 모델 -> 막기만 하는 자리들
var _water: PackedFloat32Array = []  # 유닛이 못 지나가는 물(x, z, 폭, 깊이)
var _plants: Array[MultiMesh] = []  # 시설을 지을 때 베어 내는 식물


func build(
        zones: Array[Zone], library: AssetLibrary, map: CityMap = null
) -> void:
    var is_home := map == null or map.region.is_home
    if not is_home and has_node(BASE_NODE):
        get_node(BASE_NODE).free()
    for zone in zones:
        _add_zone_ground(zone, is_home)
    _collect_from_scene($Map, false, false)
    if map != null:
        _place_from_code(is_home)
        _add_terrain(map)
        _place_generated(map, library)
        _water = map.core.get_water_boxes()
    for model in _placements:
        _add_models(library, model, _placements[model])


## 생성한 땅과 길을 그린다.
func _add_terrain(map: CityMap) -> void:
    var terrain := TerrainView.new()
    add_child(terrain)
    terrain.build(map)
    for kind: int in map.marks:
        _add_multimesh(terrain.mark_mesh(kind), map.marks[kind],
                CHUNK, SMALL_RANGE)


func _place_generated(map: CityMap, library: AssetLibrary) -> void:
    for model in map.names:
        var spots := map.placements(model)
        var placed: Array[Transform3D] = []
        for i in range(0, spots.size(), 4):
            var basis := Basis(Vector3.UP, spots[i + 2]).scaled(
                    Vector3.ONE * spots[i + 3])
            placed.append(Transform3D(
                    basis, Vector3(spots[i], 0.0, spots[i + 1])))
        if model == GRASS:
            _plants.append_array(_add_multimesh(library.model_mesh(GRASS),
                    placed, GRASS_CHUNK, GRASS_RANGE))
            continue
        for placement in placed:
            _add_placement(model, placement, false, false)


## 배치한 건물과 소품을 유닛의 충돌, 길찾기, 엄폐물로 등록한다.
## margin(m)만큼 사방으로 부풀린다. 전차처럼 폭이 넓은 것의 길찾기에 쓴다.
func register_obstacles(
        crowd: CrowdSystem, library: AssetLibrary, margin: float = 0.0
) -> void:
    crowd.clear_obstacles()
    _register(crowd, library, _covers, true, margin)
    _register(crowd, library, _barriers, false, margin)
    # 높이가 0이라 나는 좀비는 물을 건넌다.
    for i in range(0, _water.size(), 4):
        crowd.add_obstacle(Vector3(_water[i], 0.0, _water[i + 1]),
                Vector2(_water[i + 2], _water[i + 3])
                + Vector2.ONE * margin * 2.0, 0.0, false, 0.0)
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
            var obstacle := _add_box(crowd, bounds, placement, cover, margin)
            var site: PropSite = _by_place.get([model, placement.origin])
            if site != null:
                site.obstacles.append([crowd, obstacle, margin])


func _add_box(
        crowd: CrowdSystem,
        bounds: AABB,
        placement: Transform3D,
        cover: bool,
        margin: float,
) -> int:
    var size := bounds.size * placement.basis.get_scale()
    return crowd.add_obstacle(placement * bounds.get_center(),
            Vector2(size.x, size.z) + Vector2.ONE * margin * 2.0,
            placement.basis.get_euler().y, cover, size.y)


## 새로 짓는 시설을 장애물로 등록한다. margin은 register_obstacles와 같다.
func register_structure(
        structure: Structure,
        crowd: CrowdSystem,
        library: AssetLibrary,
        margin: float = 0.0,
) -> void:
    for part: Array in Structure.parts_of(structure.kind):
        var placement: Transform3D = part[1]
        placement.origin += structure.position
        _add_box(crowd, library.model_mesh(part[0]).get_aabb(), placement,
                not part[0] in NO_COVER, margin)


## plot(x, z) 안의 나무와 풀을 화면에서 지운다.
func clear_plants(plot: Rect2) -> void:
    var gone := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
    for plants in _plants:
        var bounds := plants.get_aabb()
        var area := Rect2(bounds.position.x, bounds.position.z,
                bounds.size.x, bounds.size.z)
        if not area.intersects(plot):
            continue
        for i in plants.instance_count:
            var at := plants.get_instance_transform(i).origin
            if plot.has_point(Vector2(at.x, at.z)):
                plants.set_instance_transform(i, gone)


## 항공 폭탄이 휩쓴 자리의 나무와 풀을 지운다.
func flatten_plants(at: Vector3, reach: float) -> void:
    # 둥근 자리를 가로로 긴 상자 셋으로 어림한다.
    var middle := Vector2(at.x, at.z)
    for half: Vector2 in [Vector2(0.95, 0.4), Vector2(0.7, 0.7),
            Vector2(0.4, 0.95)]:
        clear_plants(Rect2(middle - half * reach, half * reach * 2.0))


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
func _add_zone_ground(zone: Zone, is_home: bool) -> void:
    var border := _flat(INFESTED)
    border.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    _overlays.append(border)
    var size := zone.rect.size
    for side: float in [-0.5, 0.5]:
        _add_plate(zone.center() + Vector3(0.0, 0.06, size.y * side),
                Vector2(size.x, BORDER_WIDTH), border)
        _add_plate(zone.center() + Vector3(size.x * side, 0.06, 0.0),
                Vector2(BORDER_WIDTH, size.y), border)
    if zone.id == Scenario.BASE_ZONE and is_home:
        # 땅보다 높고 TerrainView의 길보다 낮아야 겹쳐 깨지지 않는다.
        _add_plate(zone.center() + Vector3.UP * 0.01, size, _flat(CONCRETE))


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


## 반복문이나 규칙으로 놓을 것은 여기에 적는다. 에디터 배치에 더해진다.
## 예: for i in 5:
##         place("props/sandbags", Vector3(70, 0, i * 3.0), 90.0)
func _place_from_code(is_home: bool) -> void:
    for at in Scenario.HOWITZERS:
        place("vehicles/howitzer", at, 90.0)
    if is_home:
        return
    for part: Array in Scenario.CAMP:
        place(part[0], Vector3(part[1], 0.0, part[2]), part[3])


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
    var at := Vector2(placement.origin.x, placement.origin.z)
    if not Scenario.AREA.grow(REACH).has_point(at):
        return  # 유닛도 포탄도 닿지 않는 배경이다
    if Ruins.is_breakable(model):
        var site := PropSite.new()
        site.model = model
        site.placement = placement
        breakables.append(site)
        _by_place[[model, placement.origin]] = site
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
    if model.begins_with("buildings/"):
        transforms = _split_far(library, model, transforms)
        if transforms.is_empty():
            return
    var mesh := library.model_mesh(model)
    var sites: Dictionary = {}
    for placement: Transform3D in transforms:
        var site: PropSite = _by_place.get([model, placement.origin])
        if site != null:
            sites[placement.origin] = site
    var sight := 0.0
    if mesh.get_aabb().size.length() < SMALL_SIZE:
        sight = SMALL_RANGE
    var added := _add_multimesh(mesh, transforms, CHUNK, sight, sites)
    if model.begins_with("nature/") or model == "props/tree_dead":
        _plants.append_array(added)


## 먼 배경의 건물은 상자로 그리고, 가까운 것만 돌려준다.
func _split_far(
        library: AssetLibrary, model: String, transforms: Array
) -> Array:
    var near: Array = []
    var far: Array = []
    var detailed := Scenario.AREA.grow(Scenario.BACKDROP_NEAR)
    for placement: Transform3D in transforms:
        if detailed.has_point(
                Vector2(placement.origin.x, placement.origin.z)):
            near.append(placement)
        else:
            far.append(placement)
    if not far.is_empty():
        _add_multimesh(library.block_mesh(model), far, FAR_CHUNK, 0.0)
    return near


## chunk(m)마다 나눠 그린다. sight(m)보다 멀면 그리지 않고, 0이면 늘 그린다.
## sites(자리 -> PropSite)에 있는 물체에는 자기를 그리는 MultiMesh를 알려 준다.
func _add_multimesh(
        mesh: Mesh, transforms: Array, chunk_size: float, sight: float,
        sites: Dictionary = {}
) -> Array[MultiMesh]:
    var chunks: Dictionary = {}
    for placement: Transform3D in transforms:
        var chunk := Vector2i((Vector2(placement.origin.x, placement.origin.z)
                / chunk_size).floor())
        if not chunks.has(chunk):
            chunks[chunk] = []
        chunks[chunk].append(placement)
    var added: Array[MultiMesh] = []
    for chunk: Vector2i in chunks:
        var multimesh := _add_chunk(mesh, chunks[chunk], sight)
        added.append(multimesh)
        for i: int in chunks[chunk].size():
            var site: PropSite = sites.get(chunks[chunk][i].origin)
            if site != null:
                site.multimesh = multimesh
                site.index = i
    return added


func _add_chunk(
        mesh: Mesh, transforms: Array, sight: float
) -> MultiMesh:
    var multimesh := MultiMesh.new()
    multimesh.transform_format = MultiMesh.TRANSFORM_3D
    multimesh.mesh = mesh
    multimesh.instance_count = transforms.size()
    for i in transforms.size():
        multimesh.set_instance_transform(i, transforms[i])
    var instance := MultiMeshInstance3D.new()
    instance.multimesh = multimesh
    instance.visibility_range_end = sight
    if sight == GRASS_RANGE or mesh is PlaneMesh:
        instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(instance)
    return multimesh
