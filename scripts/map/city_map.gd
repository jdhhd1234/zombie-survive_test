class_name CityMap
extends RefCounted
## 도시와 자연을 만드는 순서와 규칙. 길 나누기, 겹침 검사, 땅 칠하기, 건물
## 채우기, 식생 뿌리기 같은 무거운 연산은 C++ MapGenerator(core)가 한다.
## 같은 씨앗이면 늘 같은 맵이다. survey가 있으면 길과 건물 자리는 실측 지도를
## 따르고, 씨앗은 길가를 채우는 건물, 나무, 버려진 차에만 쓴다.

const CREEK_CLEAR: float = 95.0  # 개울과 구역 중심의 최소 거리
const CREEK_FROM_DOWNTOWN: float = 260.0
const CREEK_TRIES: int = 200
const STRIP_CHANCE: float = 0.7  # 큰길가 주택 블록에 상가가 서는 비율
const LANDMARK_STEPS: int = 24  # 대표 건물을 옮겨 보는 거리(m)
const DRIVEWAY_WIDTH: float = 4.0
# 실측 지도에서 길가 건물 뒤에 세우는 뒷줄의 거리와 빽빽한 정도
const BACK_DEPTH: float = 26.0
const BACK_ROW: float = 0.7

var core := MapGenerator.new()
var map_seed: int
var region := Region.new()
var survey: Survey = null
var zone_plans: Array[ZonePlan] = []  # ZonePlanner가 정한 구역 자리
var names := TexasRules.model_names()
var marks: Dictionary = {}  # StreetDresser.Mark -> Array[Transform3D]
var strays: PackedVector3Array = []  # 떠돌이 떼의 자리(x, z)와 y에 담은 수

var _rng := RandomNumberGenerator.new()
var _city: Rect2
var _bounds: Array[AABB] = []
var _back_roads: Array[int] = []


func _init(city_seed: int, city: Rect2) -> void:
    map_seed = city_seed
    _rng.seed = map_seed
    _city = city
    core.set_city(city)
    core.set_rules(TexasRules.CITY_RULES)
    for use: int in TexasRules.USES:
        core.set_use_rule(use, TexasRules.use_rule(use))
    for habitat: int in TexasRules.HABITATS:
        var choices: Dictionary = TexasRules.HABITATS[habitat]
        core.set_habitat(habitat, _models(choices), _weights(choices))


## 구역 자리(plans)와 철도(rail의 z)를 피해 도로망을 정한다.
func plan(plans: Array[ZonePlan], rail: float) -> void:
    zone_plans = plans
    var downtown := _city.get_center()
    for zone in zone_plans:
        core.add_site(zone.at, zone.rule("use"))
        if zone.rule("use") == MapGenerator.USE_DOWNTOWN:
            downtown = zone.at
    core.set_downtown(downtown)
    core.set_rail(rail)
    core.set_creek(_pick_creek(downtown))
    core.plan(_rng.seed)


## 실측 지도를 따른다. 구역은 RegionLook에 적힌 실제 장소다.
func follow_survey() -> void:
    survey = Survey.new(region)
    var gate := Vector2(_city.position.x, 0.0)
    var sites: Array = RegionLook.SITES[region.id].duplicate()
    sites.sort_custom(func(a: Array, b: Array) -> bool:
        return (Vector2(a[2], a[3]).distance_to(gate)
                < Vector2(b[2], b[3]).distance_to(gate)))
    for site: Array in sites:
        var plan := ZonePlan.new(Vector2(site[2], site[3]))
        plan.kind = site[1]
        plan.display_name = site[0]
        plan.landmark = site[4]
        zone_plans.append(plan)
        var size := Vector2.ONE * RegionLook.SITE_SIZE
        core.add_site_rect(Rect2(plan.at - size * 0.5, size),
                plan.rule("use"))
    survey.lay_out(core)
    var paving: Dictionary = RegionLook.PAVING[region.id]
    for use: int in paving:
        var rule := TexasRules.use_rule(use)
        rule["concrete"] = paving[use]
        core.set_use_rule(use, rule)
    var plants: Dictionary = RegionLook.HABITATS[region.id]
    for habitat: int in [MapGenerator.HABITAT_WEST,
            MapGenerator.HABITAT_EAST]:
        _grow(habitat, plants["wild"])
    _grow(MapGenerator.HABITAT_TOWN, plants["town"])
    _grow(MapGenerator.HABITAT_BRUSH, plants["brush"])
    core.survey(map_seed)


func _grow(habitat: int, choices: Dictionary) -> void:
    core.set_habitat(habitat, _models(choices), _weights(choices))


## 모델 크기를 알려 준다. 자리를 비우거나 채우기 전에 부른다.
func measure(library: AssetLibrary) -> void:
    _bounds.clear()
    for model in names.size():
        _bounds.append(library.model_mesh(names[model]).get_aabb())
        core.set_model_bounds(model, _bounds[model])


## 건물, 거리, 식생을 채운다.
func build() -> void:
    core.paint_ground()
    if survey == null:
        _place_landmarks()
        for block in core.get_block_count():
            _build_block(block)
    else:
        _build_survey()
    var dresser := StreetDresser.new(self, _rng)
    dresser.dress()
    core.plant()


## 대표 건물, 군사 구역, 실제 건물 자리, 남은 길가의 순서로 채운다.
func _build_survey() -> void:
    for kind: int in StreetDresser.Mark.values():
        marks[kind] = [] as Array[Transform3D]
    _place_landmarks()
    if not region.outpost.is_empty():
        Outpost.build(self, region.outpost)
    survey.build_lots(self, _rng)
    var local: Dictionary = RegionLook.FRONTAGE[region.id]
    for use: int in TexasRules.BUILDINGS:
        if use == MapGenerator.USE_NONE:
            continue
        var choices: Dictionary = local.get(use, TexasRules.BUILDINGS[use])
        core.set_buildings(use, _models(choices), _weights(choices))
    var fill: float = RegionLook.FILL[region.id]
    for road in core.get_road_count():
        if (survey.plain_roads.has(road)
                or core.get_road_rank(road) == MapGenerator.ROAD_RAIL):
            continue
        for lot in core.line_road(road, fill, 0.0):
            _pave_driveway(lot, TexasRules.use_rule(
                    MapGenerator.USE_HOUSES)["setback"])
        _back_roads.append(road)
    # 길가를 다 채운 뒤에 블록 안쪽의 뒷줄을 세운다.
    for road in _back_roads:
        core.line_road(road, fill * BACK_ROW, BACK_DEPTH)
    if not region.outpost.is_empty():
        Outpost.keep_clear(self, region.outpost)


func placements(model: String) -> PackedFloat32Array:
    return core.get_placements(names.find(model))


func model_size(model: String) -> Vector3:
    return _bounds[names.find(model)].size


func _pick_creek(downtown: Vector2) -> PackedVector2Array:
    for i in CREEK_TRIES:
        var base := _rng.randf_range(
                _city.position.x + 250.0, _city.end.x - 200.0)
        var swing := _rng.randf_range(20.0, 60.0)
        var phase := _rng.randf_range(0.0, TAU)
        var lean := _rng.randf_range(-0.25, 0.25)
        if absf(base - downtown.x) < CREEK_FROM_DOWNTOWN:
            continue
        var path: PackedVector2Array = []
        var z := _city.position.y - 100.0
        while z <= _city.end.y + 100.0:
            path.append(Vector2(base + z * lean
                    + sin(z / 95.0 + phase) * swing
                    + sin(z / 31.0) * 7.0, z))
            z += 6.0
        if _is_clear_of_sites(path):
            return path
    return PackedVector2Array()


func _is_clear_of_sites(path: PackedVector2Array) -> bool:
    for zone in zone_plans:
        for point in path:
            if point.distance_to(zone.at) < CREEK_CLEAR:
                return false
    return true


func _place_landmarks() -> void:
    var rects := core.get_site_rects()
    for i in zone_plans.size():
        var landmark := zone_plans[i].landmark
        if landmark.is_empty():
            continue
        var center: Vector2 = rects[i].get_center()
        if not _place_landmark(names.find(landmark), center):
            push_warning("%s does not fit its site" % landmark)


## 전차 길 서쪽에 붙여 세운다. 들어가지 않으면 돌리거나 조금씩 옮겨 본다.
func _place_landmark(model: int, center: Vector2) -> bool:
    var size := _bounds[model].size
    for step in LANDMARK_STEPS:
        for yaw: float in [PI * 0.5, 0.0]:
            var half := size.x * 0.5
            if yaw != 0.0:
                half = size.z * 0.5
            var x := minf(0.0, Scenario.TANK_LANE - 0.9 - half)
            for shift: Vector2 in [Vector2(0.0, step), Vector2(0.0, -step),
                    Vector2(-step, 0.0), Vector2(-step, step),
                    Vector2(-step, -step)]:
                if core.try_place(model, center + Vector2(x, 0.0) + shift,
                        yaw, TexasRules.ALLEY, MapGenerator.TAKEN_ANY):
                    return true
    return false


func _build_block(block: int) -> void:
    var use := core.get_block_use(block)
    for edge in 4:
        var rank := core.get_block_edge(block, edge)
        if rank == MapGenerator.ROAD_RAIL:
            continue
        var lot_use := use
        if (use == MapGenerator.USE_HOUSES and core.get_block_site(block) < 0
                and rank == MapGenerator.ROAD_ARTERIAL
                and _rng.randf() < STRIP_CHANCE):
            lot_use = MapGenerator.USE_COMMERCIAL
        var choices: Dictionary = TexasRules.BUILDINGS[lot_use]
        var setback: float = TexasRules.use_rule(lot_use)["setback"]
        for lot in core.line_edge(block, edge, lot_use,
                _models(choices), _weights(choices)):
            _pave_driveway(lot, setback)
    var inside: Dictionary = TexasRules.BUILDINGS[use]
    core.fill_block(block, _models(inside), _weights(inside))


## 집 앞에서 길까지 이어지는 진입로. lot은 (x, z, yaw, 모델 번호)
func _pave_driveway(lot: Vector4, setback: float) -> void:
    var model := int(lot.w)
    if names[model] not in TexasRules.HOUSES:
        return
    var length := setback + 2.0
    var reach := (_bounds[model].size.z + length) * 0.5
    core.paint_concrete(
            Vector2(lot.x + sin(lot.z) * reach, lot.y + cos(lot.z) * reach),
            Vector2(DRIVEWAY_WIDTH, length), lot.z)


func _models(choices: Dictionary) -> PackedInt32Array:
    var models: PackedInt32Array = []
    for model: String in choices:
        models.append(names.find(model))
    return models


func _weights(choices: Dictionary) -> PackedFloat32Array:
    return PackedFloat32Array(choices.values())
