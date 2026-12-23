class_name CityPlan
extends RefCounted
## 도시 배치: Scenario.BLOCKS를 읽어 블록마다 건물을 채우고 길가 소품을 놓는다.
## 이미 놓인 것과 겹치지 않게 빈 곳만 채우며, 같은 지도면 결과가 늘 같다.

# 건물 사이 간격. 병사가 지나가려면 5.7m가 필요하다. 전차는 9m는 되어야 해서
# 도로로 다니고, 구역 안에는 남북으로 뚫린 전차 길을 하나 비워 둔다.
const ALLEY: float = 5.8
const TANK_LANE := Rect2(11.3, -50.0, 9.4, 100.0)  # 구역 중심에서 잰 자리
const SIDEWALK: float = 3.0
const SCAN_STEP: float = 3.0
const ZONE_SCAN_STEP: float = 1.5  # 장면에 놓인 건물 사이에 끼워 넣는다
const BUCKET: float = 55.0
const PICKUP_ROOM: float = 28.0  # 구조 헬기가 내릴 빈터의 한 변
const TREE_GAP: float = 1.2
const CAR_GAP: float = 2.5
const LANE: float = 3.0
const LAMP_SIDE: float = 6.3

# 구획 글자 -> 건물 후보. 여러 번 적으면 그만큼 자주 나온다.
const BUILDINGS: Dictionary = {
    "R": [
        "house_a", "house_b", "house_a", "house_b", "house_a", "rowhouse",
    ],
    "W": [
        "rowhouse", "apartment", "rowhouse_b", "apartment_b", "rowhouse",
        "shop",
    ],
    "C": [
        "shop", "supermarket", "rowhouse_b", "motel", "office",
        "gas_station", "shop",
    ],
    "D": [
        "tower", "office", "apartment", "tower", "apartment_b", "office",
        "rowhouse_b",
    ],
    "I": [
        "warehouse", "warehouse_b", "warehouse", "supply_depot",
        "warehouse_b",
    ],
    "S": ["rowhouse", "house_a", "house_b", "rowhouse_b"],
    "P": ["house_a"],
    "F": ["house_a", "warehouse", "house_a"],
}
# 빈자리에 건물을 세울 확률
const CHANCES: Dictionary = {
    "R": 0.9, "W": 0.85, "C": 0.8, "D": 0.85, "I": 0.85, "S": 0.7,
    "P": 0.01, "F": 0.02,
}
# 블록마다 심는 나무 수와 놓아 보는 소품 수
const TREES: Dictionary = {
    "R": 14, "W": 6, "C": 4, "D": 3, "I": 3, "S": 10, "P": 34, "F": 16,
}
const LITTER_TRIES: int = 24
const LITTER: Array[String] = [
    "props/wrecked_car", "props/debris_pile", "props/crate_stack",
    "props/barrel_cluster", "props/wrecked_car", "props/debris_pile",
]
const TRAFFIC: Array[String] = [
    "props/wrecked_car", "props/wrecked_car", "props/debris_pile",
    "vehicles/wrecked_police_car", "props/wrecked_car",
    "vehicles/wrecked_bus", "vehicles/military_truck",
]
# 블록 한가운데에 먼저 세우는 건물. 긴 쪽이 전차 길을 막지 않게 90도 돌린다.
const LANDMARKS: Dictionary = {
    Vector2i(2, 0): "buildings/church",
    Vector2i(6, 2): "buildings/school",
    Vector2i(8, 5): "buildings/supermarket",
    Vector2i(11, 3): "buildings/tower",
    Vector2i(14, 5): "buildings/supply_depot",
    Vector2i(9, 1): "buildings/church",
    Vector2i(12, 6): "buildings/water_plant",
    Vector2i(13, 2): "buildings/school",
    Vector2i(3, 7): "buildings/church",
}

var _library: AssetLibrary
var _place: Callable  # WorldView.place(모델, 자리, 각도)
var _taken: Dictionary = {}  # 칸 -> 그 칸에 걸친 자리들
var _rng := RandomNumberGenerator.new()


func _init(library: AssetLibrary, place: Callable) -> void:
    _library = library
    _place = place


## 이미 놓인 것의 자리를 비워 두게 한다.
func occupy(model: String, placement: Transform3D) -> void:
    var bounds := _library.model_mesh(model).get_aabb()
    var world := placement * bounds
    _take(Rect2(world.position.x, world.position.z,
            world.size.x, world.size.z))


func build(zones: Array[Zone]) -> void:
    _take(zones[Scenario.BASE_ZONE].rect.grow(12.0))
    var zone_rects: Dictionary = {}
    for zone in zones:
        zone_rects[zone.rect.position] = true
        var center := zone.rect.get_center()
        var room := Vector2.ONE * PICKUP_ROOM
        var pickup := Vector2(zone.pickup().x, zone.pickup().z)
        if zone.id != Scenario.BASE_ZONE:
            _take(Rect2(pickup - room * 0.5, room))
            _take(Rect2(center + TANK_LANE.position, TANK_LANE.size))
    for row in Scenario.ROWS:
        for column in Scenario.COLUMNS:
            var rect := Scenario.city_rect(column, row)
            _rng.seed = row * 100 + column
            var at := Vector2i(column, row)
            if LANDMARKS.has(at):
                _try_at(LANDMARKS[at], rect.get_center(), 90.0,
                        0.0)
            var step := SCAN_STEP
            if zone_rects.has(rect.position):
                step = ZONE_SCAN_STEP
            _fill_block(rect.grow(-SIDEWALK), Scenario.block(column, row),
                    ALLEY, step)
    _build_streets()
    _build_outskirts()


func _fill_block(
        rect: Rect2, kind: String, alley: float, step: float = SCAN_STEP
) -> void:
    var z := rect.position.y
    while z < rect.end.y:
        var x := rect.position.x
        while x < rect.end.x:
            var width := 0.0
            if _rng.randf() < CHANCES[kind]:
                width = _try_building(rect, Vector2(x, z), kind, alley)
            if width > 0.0:
                x += width + alley
            else:
                x += step
        z += step
    _litter(rect, alley)
    for i: int in TREES[kind]:
        _try_at("props/tree_dead", _spot_in(rect.grow(-2.0)),
                _rng.randf_range(0.0, 360.0), TREE_GAP)


## 왼쪽 위 모서리를 corner에 맞춰 세운다. 세웠으면 x 방향 폭을 돌려준다.
func _try_building(
        rect: Rect2, corner: Vector2, kind: String, alley: float
) -> float:
    var choices: Array = BUILDINGS[kind]
    var model: String = "buildings/" + choices[
            _rng.randi_range(0, choices.size() - 1)]
    var yaw := _facing(corner - rect.get_center())
    var size := _footprint(model, yaw)
    var plot := Rect2(corner, size)
    if not rect.encloses(plot) or not _is_free(plot.grow(alley)):
        return 0.0
    _put(model, plot, yaw)
    return size.x


## 가까운 길 쪽을 바라보는 각도
func _facing(offset: Vector2) -> float:
    if absf(offset.x) > absf(offset.y):
        return 90.0 * signf(offset.x)
    if offset.y > 0.0:
        return 0.0
    return 180.0


func _litter(rect: Rect2, alley: float) -> void:
    for i in LITTER_TRIES:
        var model := LITTER[_rng.randi_range(0, LITTER.size() - 1)]
        _try_at(model, _spot_in(rect), 90.0 * _rng.randi_range(0, 3), alley)


## 모든 길에 가로등, 교차로 신호등, 버려진 차를 놓는다.
func _build_streets() -> void:
    _rng.seed = 7
    var step := Scenario.BLOCK_STEP
    for road in Scenario.COLUMNS + 1:
        for row in Scenario.ROWS:
            _dress_street(Scenario.crossing(road, row), Vector2(0.0, step))
    for road in Scenario.ROWS + 1:
        for column in Scenario.COLUMNS:
            _dress_street(Scenario.crossing(column, road),
                    Vector2(step, 0.0))


func _dress_street(from: Vector2, along: Vector2) -> void:
    var side := along.normalized().orthogonal()
    var yaw := rad_to_deg(atan2(along.x, along.y))
    for i in 3:
        var lamp := from + along * (0.2 + 0.3 * i)
        lamp += side * LAMP_SIDE * (1.0 - 2.0 * (i % 2))
        _try_at("props/street_lamp", lamp, yaw, 0.3)
    _try_at("props/traffic_light", from + Vector2(-7.0, 7.0), yaw, 0.3)
    for part: float in [0.25, 0.5, 0.75]:
        var model := TRAFFIC[_rng.randi_range(0, TRAFFIC.size() - 1)]
        var lane := LANE * (1.0 - 2.0 * _rng.randi_range(0, 1))
        var at := from + along * (part + _rng.randf_range(-0.06, 0.06))
        if _rng.randf() < 0.75:
            _try_at(model, at + side * lane,
                    yaw + _rng.randf_range(-9.0, 9.0), CAR_GAP)


## 도시 밖: 기지 남북의 들판과 시가지 가장자리 너머의 건물
func _build_outskirts() -> void:
    var city := Scenario.city_area()
    _rng.seed = 8
    var west := Rect2(Scenario.AREA.position.x, 0.0, 190.0, 0.0)
    for z: float in [city.position.y, 80.0]:
        var field := Rect2(west.position.x, z, west.size.x,
                city.end.y - 80.0)
        _fill_block(field, "F", ALLEY)
        for i in 60:
            _try_at("props/tree_dead", _spot_in(field),
                    _rng.randf_range(0.0, 360.0), TREE_GAP)
    for edge: Rect2 in [
        Rect2(city.position.x, city.position.y - 52.0, city.size.x, 40.0),
        Rect2(city.position.x, city.end.y + 12.0, city.size.x, 40.0),
        Rect2(city.end.x + 12.0, city.position.y, 60.0, city.size.y),
    ]:
        _fill_block(edge, "W", ALLEY * 1.5)


## 중심을 at에 맞춰 놓는다. 자리가 없으면 놓지 않는다.
func _try_at(
        model: String, at: Vector2, yaw: float, gap: float
) -> void:
    var size := _footprint(model, yaw)
    var plot := Rect2(at - size * 0.5, size)
    if _is_free(plot.grow(gap)):
        _put(model, plot, yaw)


func _put(model: String, plot: Rect2, yaw: float) -> void:
    _take(plot)
    # 모델 원점이 바닥 중심이 아닐 수 있어 자리 가운데에 상자를 맞춘다.
    var bounds := _library.model_mesh(model).get_aabb()
    var turn := Basis(Vector3.UP, deg_to_rad(yaw))
    var middle := turn * bounds.get_center()
    var center := plot.get_center()
    _place.call(model,
            Vector3(center.x - middle.x, 0.0, center.y - middle.z), yaw)


## yaw로 돌린 모델이 차지하는 가로(x), 세로(z)
func _footprint(model: String, yaw: float) -> Vector2:
    var bounds := _library.model_mesh(model).get_aabb()
    var turned := Transform3D(
            Basis(Vector3.UP, deg_to_rad(yaw)), Vector3.ZERO) * bounds
    return Vector2(turned.size.x, turned.size.z)


func _spot_in(rect: Rect2) -> Vector2:
    return rect.position + rect.size * Vector2(_rng.randf(), _rng.randf())


func _take(plot: Rect2) -> void:
    for bucket in _buckets(plot):
        if not _taken.has(bucket):
            _taken[bucket] = []
        _taken[bucket].append(plot)


func _is_free(plot: Rect2) -> bool:
    for bucket in _buckets(plot):
        for other: Rect2 in _taken.get(bucket, []):
            if other.intersects(plot):
                return false
    return true


func _buckets(plot: Rect2) -> Array[Vector2i]:
    var found: Array[Vector2i] = []
    var first := Vector2i((plot.position / BUCKET).floor())
    var last := Vector2i((plot.end / BUCKET).floor())
    for x in range(first.x, last.x + 1):
        for z in range(first.y, last.y + 1):
            found.append(Vector2i(x, z))
    return found
