class_name Survey
extends RefCounted
## 실측 지도(assets/maps, © OpenStreetMap contributors, ODbL)를 읽어 맵 생성기에
## 넘긴다: 실제 도로, 철도, 강, 토지 이용, 건물 자리. 건물 자리에는 크기와
## 용도가 가장 비슷한 모델을 세운다.

const ROOT: String = "res://assets/maps/"
const RUNWAY_WIDTH: float = 30.0  # 이만한 길은 활주로다
const FENDER_STEP: float = 4.0  # 다리 난간 한 칸
const TOO_BIG: float = 1.45  # 모델이 터보다 이만큼 크면 쓰지 않는다
const BLEND: float = 16.0  # 크기가 이만큼(m) 다른 모델도 섞어 쓴다
const LOT_GAP: float = 1.6  # 붙어 있는 실제 건물은 골목 없이 붙여 세운다
const PASSAGE: float = 5.8  # 나머지 건물 사이는 병사가 지나다닌다

# 터의 종류마다 세울 모델. 빈 이름은 땅의 용도에 따른다
const SPECIAL: Dictionary = {
    "church": ["buildings/church"],
    "school": ["buildings/school", "buildings/rowhouse",
            "buildings/brick_block"],
    "barracks": ["buildings/barracks"],
    "hangar": ["buildings/hangar", "buildings/warehouse",
            "buildings/supply_depot"],
    "hospital": ["buildings/field_hospital"],
    "warehouse": ["buildings/warehouse", "buildings/warehouse_b"],
}
const BY_USE: Dictionary = {
    MapGenerator.USE_DOWNTOWN: ["buildings/brick_block", "buildings/office",
            "buildings/shop", "buildings/tower", "buildings/apartment",
            "buildings/rowhouse"],
    MapGenerator.USE_COMMERCIAL: ["buildings/shop", "buildings/supermarket",
            "buildings/brick_block", "buildings/office", "buildings/motel",
            "buildings/warehouse_b"],
    MapGenerator.USE_APARTMENTS: ["buildings/rowhouse",
            "buildings/rowhouse_b", "buildings/apartment_b",
            "buildings/house_b", "buildings/shop"],
    MapGenerator.USE_INDUSTRY: ["buildings/warehouse",
            "buildings/warehouse_b", "buildings/supply_depot"],
    MapGenerator.USE_SCHOOL: ["buildings/school", "buildings/rowhouse",
            "buildings/office", "buildings/brick_block"],
}
const HOMES: Array[String] = [
    "buildings/ranch_house", "buildings/house_a", "buildings/house_b",
]

var plain_roads: Dictionary = {}  # 가로등과 버려진 차를 두지 않는 길 번호
var runways: Array[PackedVector2Array] = []
var shores: Array[PackedVector2Array] = []
var fenders: Array[Transform3D] = []  # 다리 난간
var suspension: PackedVector2Array = []  # 현수교의 양 끝. 없으면 비어 있다

var _data: Dictionary


static func models() -> Array[String]:
    var names: Array[String] = HOMES.duplicate()
    for table: Dictionary in [SPECIAL, BY_USE]:
        for list: Array in table.values():
            names.append_array(list)
    return names


static func path_of(region: Region) -> String:
    return ROOT + region.id + ".json"


func _init(region: Region) -> void:
    var text := FileAccess.get_file_as_string(path_of(region))
    var parsed: Variant = JSON.parse_string(text)
    if parsed is Dictionary:
        _data = parsed
    else:
        push_error("cannot read the survey of %s" % region.id)


func is_empty() -> bool:
    return _data.is_empty()


## 길, 물, 땅의 용도를 생성기에 넣는다.
func lay_out(core: MapGenerator) -> void:
    for road: Array in _data["roads"]:
        var points := _points(road[3])
        var width: float = road[1]
        if width >= RUNWAY_WIDTH:
            runways.append(points)
        # 비행장의 활주로와 유도로에는 소품을 두지 않는다.
        if width >= RUNWAY_WIDTH or (width == 14.0 and road[0] == 0.0):
            plain_roads[core.get_road_count()] = true
        core.add_road(points, int(road[0]), width)
        if road[2] > 0.0:
            _add_fenders(points, width)
    core.set_junctions(_points(_data["junctions"]))
    var creek: PackedVector2Array = []
    for line: Array in _data["creeks"]:
        creek.append_array(_points(line))
    core.set_creek(creek)
    for shore: Array in _data["water"]:
        shores.append(_points(shore))
        core.add_water(shores[-1])
    suspension = _points(_data["suspension"])
    var uses: Dictionary = _data["uses"]
    var cells: PackedByteArray = []
    for digit: String in uses["data"]:
        cells.append(int(digit))
    core.set_use_grid(Vector2(uses["x"], uses["z"]), uses["cell"],
            int(uses["columns"]), cells)


## 실제 건물의 자리마다 가장 비슷한 모델을 세운다. 세운 수를 돌려준다.
func build_lots(map: CityMap, rng: RandomNumberGenerator) -> int:
    var built := 0
    var uses: Dictionary = _data["uses"]
    for lot: Array in _data["lots"]:
        var at := Vector2(lot[0], lot[1])
        var column := int((at.x - uses["x"]) / uses["cell"])
        var row := int((at.y - uses["z"]) / uses["cell"])
        var cell := row * int(uses["columns"]) + column
        var use := MapGenerator.USE_HOUSES
        if cell >= 0 and cell < uses["data"].length():
            use = int(uses["data"][cell])
        built += int(_fit(map, at, lot[2], Vector2(lot[3], lot[4]),
                _candidates(lot[5], use), rng))
    return built


func _candidates(kind: String, use: int) -> Array:
    if SPECIAL.has(kind):
        return SPECIAL[kind]
    return BY_USE.get(use, HOMES)


## 터에 맞는 모델을 크기가 비슷한 순서로(조금 섞어서) 시도한다. 정면은 가까운 길을 본다.
func _fit(
        map: CityMap, at: Vector2, yaw: float, size: Vector2,
        choices: Array, rng: RandomNumberGenerator
) -> bool:
    var tallest: float = RegionLook.TALLEST.get(map.region.id, INF)
    var fits: Array = []  # [어긋난 정도, 모델, 90도 돌리는지]
    for model: String in choices:
        var foot := map.model_size(model)
        if foot.y > tallest:
            continue
        for turned: bool in [false, true]:
            var wide := foot.x
            var deep := foot.z
            if turned:
                wide = foot.z
                deep = foot.x
            if wide > size.x * TOO_BIG or deep > size.y * TOO_BIG:
                continue
            # 비슷하게 맞는 모델끼리는 섞여야 한 모델만 늘어서지 않는다.
            fits.append([absf(wide - size.x) + absf(deep - size.y)
                    + rng.randf() * BLEND,
                    model, turned])
    fits.sort_custom(func(a: Array, b: Array) -> bool:
        return a[0] < b[0])
    var street := map.core.nearest_road(at) - at
    for gap: float in [PASSAGE, LOT_GAP]:
        for fit: Array in fits.slice(0, 3):
            var facing := yaw
            if fit[2]:
                facing += PI * 0.5
            if Vector2(sin(facing), cos(facing)).dot(street) < 0.0:
                facing += PI
            if map.core.try_place(map.names.find(fit[1]), at, facing, gap,
                    MapGenerator.TAKEN_ANY):
                return true
    return false


func _add_fenders(points: PackedVector2Array, width: float) -> void:
    for spot in StreetDresser.walk(points, FENDER_STEP * 0.5, FENDER_STEP):
        for side: float in [-1.0, 1.0]:
            var reach := (width * 0.5 + TexasRules.SIDEWALK_WIDTH) * side
            fenders.append(Transform3D(Basis(Vector3.UP, spot.z), Vector3(
                    spot.x - cos(spot.z) * reach, 0.0,
                    spot.y + sin(spot.z) * reach)))


func _points(values: Array) -> PackedVector2Array:
    var points: PackedVector2Array = []
    for i in range(0, values.size() - 1, 2):
        points.append(Vector2(values[i], values[i + 1]))
    return points
