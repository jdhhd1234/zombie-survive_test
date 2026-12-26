class_name StreetDresser
extends RefCounted
## 길에 차선, 침목, 가로등, 신호등, 버려진 차를 놓고 떠돌이 좀비의 자리를
## 고른다. 겹치는지는 C++ MapGenerator가 검사한다.

enum Mark { YELLOW, WHITE, TIE }

const MARK_HEIGHTS: Array[float] = [0.045, 0.045, 0.026]
const MARK_STEP: float = 8.0
const TIE_STEP: float = 1.3
const LANE: float = 4.0
const JUNCTION_ROOM: float = 11.0
const LAMP_STEP: float = 36.0
const LIGHT_CHANCE: float = 0.3
const WRECK_STEP: float = 26.0
const WRECK_CHANCE: float = 0.62
const CAR_GAP: float = 2.6
const LITTER_TRIES: int = 9
const OPEN_LITTER: int = 420
const STRAY_GROUPS: int = 62
const STRAY_MIN: int = 4
const STRAY_MAX: int = 9
const STRAY_FROM_BASE: float = 230.0  # 기지에서 이만큼은 비워 둔다
const STRAY_FROM_SITE: float = 14.0
const STRAY_INSIDE: float = 20.0  # 작전 지역의 끝에서 떨어뜨리는 거리
const OFF_ROAD: int = (MapGenerator.TAKEN_SOLID | MapGenerator.TAKEN_RESERVED
        | MapGenerator.TAKEN_CLOSED)

var _map: CityMap
var _core: MapGenerator
var _rng: RandomNumberGenerator
var _junctions: PackedVector2Array = []


func _init(map: CityMap, rng: RandomNumberGenerator) -> void:
    _map = map
    _core = map.core
    _rng = rng
    _junctions = _core.get_junctions()


func dress() -> void:
    for kind: int in Mark.values():
        if not _map.marks.has(kind):
            _map.marks[kind] = [] as Array[Transform3D]
    _add_traffic_lights()
    for road in _core.get_road_count():
        if _map.survey != null and _map.survey.plain_roads.has(road):
            continue
        var points := _core.get_road_points(road)
        if _core.get_road_rank(road) == MapGenerator.ROAD_RAIL:
            _mark_road(points, TIE_STEP, MapGenerator.ROAD_RAIL)
            continue
        var width := _core.get_road_width(road)
        _mark_road(points, MARK_STEP, _core.get_road_rank(road))
        _add_lamps(points, width)
        _drop_wrecks(points, width)
    if _map.survey == null:
        _litter_blocks()
    else:
        _litter_open_ground()
    _pick_strays()


## 꺾은선을 따라 step마다 놓인 자리 (x, z, yaw)
static func walk(
        points: PackedVector2Array, start: float, step: float
) -> PackedVector3Array:
    var spots: PackedVector3Array = []
    var left := start
    for i in points.size() - 1:
        var ahead := points[i + 1] - points[i]
        var length := ahead.length()
        var yaw := atan2(ahead.x, ahead.y)
        while left < length:
            var at := points[i] + ahead * (left / length)
            spots.append(Vector3(at.x, at.y, yaw))
            left += step
        left -= length
    return spots


func _mark_road(points: PackedVector2Array, step: float, rank: int) -> void:
    if rank == MapGenerator.ROAD_LOCAL:
        return
    for spot in walk(points, step * 0.5, step):
        var at := Vector2(spot.x, spot.y)
        if rank == MapGenerator.ROAD_RAIL:
            _add_mark(Mark.TIE, at, spot.z)
            continue
        if _is_near_junction(at):
            continue
        _add_mark(Mark.YELLOW, at, spot.z)
        if rank == MapGenerator.ROAD_ARTERIAL:
            var side := _side(spot.z) * LANE
            _add_mark(Mark.WHITE, at + side, spot.z)
            _add_mark(Mark.WHITE, at - side, spot.z)


func _add_mark(kind: Mark, at: Vector2, yaw: float) -> void:
    _map.marks[kind].append(Transform3D(Basis(Vector3.UP, yaw),
            Vector3(at.x, MARK_HEIGHTS[kind], at.y)))


func _add_lamps(points: PackedVector2Array, width: float) -> void:
    var lamp := _map.names.find(TexasRules.STREET_LAMP)
    var reach := width * 0.5 + TexasRules.SIDEWALK_WIDTH * 0.6
    for spot in walk(points, LAMP_STEP * 0.5, LAMP_STEP):
        if not _is_dressed(Vector2(spot.x, spot.y)):
            continue
        _core.try_place(lamp, Vector2(spot.x, spot.y) + _side(spot.z) * reach,
                spot.z, 0.6, MapGenerator.TAKEN_ANY)
        reach = -reach


func _drop_wrecks(points: PackedVector2Array, width: float) -> void:
    var start := _rng.randf_range(6.0, WRECK_STEP)
    for spot in walk(points, start, WRECK_STEP):
        if (_rng.randf() > WRECK_CHANCE
                or not _is_dressed(Vector2(spot.x, spot.y))):
            continue
        var model := _pick(TexasRules.WRECKS)
        var size := _map.model_size(model)
        var lane := width * 0.29
        if _rng.randf() < 0.5:
            lane = -lane
        var yaw := spot.z + _rng.randf_range(-0.16, 0.16)
        if size.x > size.z:
            yaw += PI * 0.5  # 긴 쪽을 길 방향에 맞춘다
        var at := Vector2(spot.x, spot.y) + _side(spot.z) * lane
        # 길 방향으로 흩어 놓아 간격이 고르지 않게 한다.
        at += Vector2(sin(spot.z), cos(spot.z)) * _rng.randf_range(-8.0, 8.0)
        _core.try_place(_map.names.find(model), at, yaw, CAR_GAP, OFF_ROAD)


func _litter_blocks() -> void:
    for block in _core.get_block_count():
        var use := _core.get_block_use(block)
        if use == MapGenerator.USE_PARK or use == MapGenerator.USE_RURAL:
            continue
        var rect := _core.get_block_rect(block)
        for i in LITTER_TRIES:
            var at := rect.position + rect.size * Vector2(
                    _rng.randf(), _rng.randf())
            var yaw := (PI * 0.5 * _rng.randi_range(0, 3)
                    + _rng.randf_range(-0.2, 0.2))
            _core.try_place(_map.names.find(_pick(TexasRules.LITTER)), at,
                    yaw, TexasRules.ALLEY, MapGenerator.TAKEN_ANY)


## 실측 지도에는 블록이 없으므로 도시 전체에 고르게 뿌린다.
func _litter_open_ground() -> void:
    var city := _map.region.city()
    for i in OPEN_LITTER:
        var at := city.position + city.size * Vector2(
                _rng.randf(), _rng.randf())
        _core.try_place(_map.names.find(_pick(TexasRules.LITTER)), at,
                _rng.randf_range(0.0, TAU), TexasRules.ALLEY,
                MapGenerator.TAKEN_ANY)


func _add_traffic_lights() -> void:
    var light := _map.names.find(TexasRules.TRAFFIC_LIGHT)
    for junction in _junctions:
        if _rng.randf() > LIGHT_CHANCE or not _is_dressed(junction):
            continue
        # 모퉁이 쪽으로 나가며 길 밖의 첫 자리를 찾는다.
        var yaw := PI * 0.5 * _rng.randi_range(0, 3) + PI * 0.25
        var reach := 7.0
        while reach < 16.0:
            var at := junction + Vector2(sin(yaw), cos(yaw)) * reach
            if _core.flags_at(at) == 0:
                _core.add_model(light, at, yaw + PI * 0.25)
                break
            reach += 0.7


func _pick_strays() -> void:
    var sites := _core.get_site_rects()
    var spots: PackedVector2Array = []
    for road in _core.get_road_count():
        if _core.get_road_rank(road) == MapGenerator.ROAD_RAIL:
            continue
        for spot in walk(_core.get_road_points(road), 48.0, 104.0):
            var at := Vector2(spot.x, spot.y)
            var open := (at.x > STRAY_FROM_BASE
                    and Scenario.AREA.grow(-STRAY_INSIDE).has_point(at))
            for site: Rect2 in sites:
                open = open and not site.grow(STRAY_FROM_SITE).has_point(at)
            if open:
                spots.append(at)
    for i in mini(STRAY_GROUPS, spots.size()):
        var pick := _rng.randi_range(0, spots.size() - 1)
        _map.strays.append(Vector3(spots[pick].x,
                _rng.randi_range(STRAY_MIN, STRAY_MAX), spots[pick].y))
        spots.remove_at(pick)


## 작전 지역에서 멀어 소품이 보이지 않을 곳은 비워 둔다.
func _is_dressed(at: Vector2) -> bool:
    return Scenario.AREA.grow(Scenario.BACKDROP_NEAR).has_point(at)


func _is_near_junction(at: Vector2) -> bool:
    for junction in _junctions:
        if (absf(junction.x - at.x) < JUNCTION_ROOM
                and absf(junction.y - at.y) < JUNCTION_ROOM):
            return true
    return false


func _pick(models: Array[String]) -> String:
    return models[_rng.randi_range(0, models.size() - 1)]


## yaw 방향으로 갈 때의 옆쪽
func _side(yaw: float) -> Vector2:
    return Vector2(-cos(yaw), sin(yaw))
