class_name ZonePlanner
extends RefCounted
## 작전 구역을 씨앗 번호로 생성한다: 철도와 구역 자리, 종류, 이름, 좀비와
## 생존자 수, 보급. 규칙과 종류표는 ZoneRules에 있다.
##
## 순서: 철도 자리 -> 구역 자리 -> 도심 -> 나머지 종류 -> 이름. 길 생성기가
## 모든 구역에 제 블록을 떼어 주지 못하면 다음 배치를 시도한다.

const MAX_TRIES: int = 80
const TRY_STEP: int = 7919  # 배치를 다시 뽑을 때 씨앗에 더하는 수
const PLACE_TRIES: int = 400
const MIN_SIDE: float = 92.0  # 쓸 만한 구역의 최소 폭
const ROUNDING: int = 10

var _rng := RandomNumberGenerator.new()
var _city: Rect2
var _gate: Vector2
var _rail: float = 0.0
var _plans: Array[ZonePlan] = []


## 구역과 도로망이 정해진 도시. 건물은 아직 없다.
static func plan_city(
        map_seed: int, city: Rect2, count: int = ZoneRules.COUNT
) -> CityMap:
    var map: CityMap = null
    for i in MAX_TRIES:
        var planner := ZonePlanner.new(map_seed + i * TRY_STEP, city)
        if not planner._place_sites(count):
            continue
        planner._choose_kinds()
        planner._sort_by_distance()
        planner._name_all()
        map = CityMap.new(map_seed, city)
        map.plan(planner._plans, planner._rail)
        if is_sound(map):
            return map
    push_error("no sound zone layout for seed %d" % map_seed)
    return map


## 모든 구역이 서로 겹치지 않는 넉넉한 블록을 받았는지 본다.
static func is_sound(map: CityMap) -> bool:
    var rects := map.core.get_site_rects()
    for i in rects.size():
        if minf(rects[i].size.x, rects[i].size.y) < MIN_SIDE:
            return false
        for j in i:
            if rects[i].intersects(rects[j]):
                return false
    return true


## 생성한 자리에 좀비, 생존자, 보급을 나눠 담는다. id는 1부터다.
static func create_zones(
        map: CityMap, zombie_total: int = ZoneRules.TOTAL_ZOMBIES,
        survivor_total: int = ZoneRules.TOTAL_SURVIVORS
) -> Array[Zone]:
    var rng := RandomNumberGenerator.new()
    rng.seed = map.map_seed
    var rects := map.core.get_site_rects()
    var zombies: PackedFloat32Array = []
    var survivors: PackedFloat32Array = []
    for i in map.zone_plans.size():
        var plan := map.zone_plans[i]
        var area := rects[i].get_area()
        # 구역은 기지에서 가까운 순서로 놓여 있다.
        var depth := float(i) / maxi(1, map.zone_plans.size() - 1)
        zombies.append(area * plan.rule("zombies") * lerpf(
                ZoneRules.NEAR_DENSITY, ZoneRules.FAR_DENSITY, depth))
        survivors.append(area * plan.rule("survivors"))
    var hordes := _share(zombie_total, zombies)
    var waiting := _share(survivor_total, survivors)
    var zones: Array[Zone] = []
    for i in map.zone_plans.size():
        var plan := map.zone_plans[i]
        var income: Vector3i = plan.rule("income")
        var luck := 1.0 + rng.randf_range(
                -ZoneRules.INCOME_SPREAD, ZoneRules.INCOME_SPREAD)
        income.x = roundi(income.x * luck / ROUNDING) * ROUNDING
        zones.append(Zone.new(i + 1, plan.display_name, rects[i],
                hordes[i], waiting[i], income))
    return zones


func _init(layout_seed: int, city: Rect2) -> void:
    _rng.seed = layout_seed
    _city = city
    _gate = Vector2(city.position.x, 0.0)


## total을 비중대로 ROUNDING 단위로 나눈다. 합은 늘 total이다.
static func _share(total: int, weights: PackedFloat32Array) -> Array[int]:
    var sum := 0.0
    var largest := 0
    for i in weights.size():
        sum += weights[i]
        if weights[i] > weights[largest]:
            largest = i
    var parts: Array[int] = []
    var left := total
    for weight in weights:
        var part := maxi(ROUNDING,
                roundi(total * weight / sum / ROUNDING) * ROUNDING)
        parts.append(part)
        left -= part
    parts[largest] += left
    return parts


## 철도를 놓고 첫 구역을 도시 입구에, 나머지를 도시에 고르게 퍼뜨린다.
func _place_sites(count: int) -> bool:
    _rail = _rng.randf_range(ZoneRules.RAIL_RANGE.x, ZoneRules.RAIL_RANGE.y)
    if _rng.randf() < 0.5:
        _rail = -_rail
    var room := _city.grow(-ZoneRules.EDGE_ROOM)
    var entrance := Rect2(room.position.x, -ZoneRules.MAIN_ROAD_ROOM * 1.6,
            ZoneRules.GATE_REACH, ZoneRules.MAIN_ROAD_ROOM * 3.2)
    for i in count:
        var area := room
        var wanted := ZoneRules.CANDIDATES
        if i == 0:
            area = entrance
            wanted = 1
        if not _add_site(area, wanted):
            return false
    return true


## 후보 가운데 이미 정한 구역들에서 가장 먼 곳을 고른다.
func _add_site(area: Rect2, wanted: int) -> bool:
    var best := Vector2.ZERO
    var best_gap := -1.0
    var found := 0
    for i in PLACE_TRIES:
        var at := Vector2(
                _rng.randf_range(area.position.x, area.end.x),
                _rng.randf_range(area.position.y, area.end.y))
        if not _is_open(at):
            continue
        var gap := INF
        for plan in _plans:
            gap = minf(gap, plan.at.distance_to(at))
        if gap > best_gap:
            best_gap = gap
            best = at
        found += 1
        if found >= wanted:
            break
    if found == 0:
        return false
    _plans.append(ZonePlan.new(best))
    return true


func _is_open(at: Vector2) -> bool:
    if (absf(at.y) < ZoneRules.MAIN_ROAD_ROOM
            or absf(at.y - _rail) < ZoneRules.RAIL_ROOM):
        return false
    for plan in _plans:
        var gap := (plan.at - at).abs()
        if maxf(gap.x, gap.y) < ZoneRules.APART:
            return false
    return true


func _choose_kinds() -> void:
    var open: Array[ZonePlan] = _plans.duplicate()
    var first: ZonePlan = open.pop_front()
    first.kind = ZoneRules.GATE_KIND
    var downtown := _pick_downtown(open)
    downtown.kind = &"downtown"
    open.erase(downtown)
    var kinds := ZoneRules.ESSENTIAL.duplicate()
    while kinds.size() < open.size():
        kinds.append(_pick_filler())
    for kind in kinds:
        if open.is_empty():
            break
        var best := open[0]
        var best_score := INF
        for plan in open:
            var score := _mismatch(plan.at, kind, downtown.at)
            if score < best_score:
                best_score = score
                best = plan
        best.kind = kind
        open.erase(best)


## 도심은 도시 안쪽에 있고 철도에서 조금 떨어져 있다.
func _pick_downtown(open: Array[ZonePlan]) -> ZonePlan:
    var best := open[0]
    var best_score := INF
    var span := ZoneRules.DOWNTOWN_SPAN
    for plan in open:
        var across := (plan.at.x - _city.position.x) / _city.size.x
        var outside := maxf(0.0, maxf(span.x - across, across - span.y))
        var score := outside * 6.0 + _rng.randf() * ZoneRules.WHIM
        score += absf(plan.at.y) / _city.size.y
        score += absf(absf(plan.at.y - _rail)
                - ZoneRules.DOWNTOWN_FROM_RAIL) / _city.size.y
        if score < best_score:
            best_score = score
            best = plan
    return best


func _pick_filler() -> StringName:
    var total := 0.0
    for weight: float in ZoneRules.FILLERS.values():
        total += weight
    var pick := _rng.randf() * total
    for kind: StringName in ZoneRules.FILLERS:
        pick -= ZoneRules.FILLERS[kind]
        if pick <= 0.0:
            return kind
    return ZoneRules.FILLERS.keys()[0]


## 자리가 종류와 어울리지 않는 정도. 작을수록 잘 맞는다.
func _mismatch(at: Vector2, kind: StringName, downtown: Vector2) -> float:
    var rule: Dictionary = ZoneRules.KINDS[kind]
    var far := at.distance_to(downtown) / (_city.size.x * 0.6)
    var near: float = rule["near"]
    var score := absf(minf(far, 1.0) - near)
    var rail: float = rule["rail"]
    score += rail * absf(at.y - _rail) / _city.size.y
    return score + _rng.randf() * ZoneRules.WHIM


func _sort_by_distance() -> void:
    _plans.sort_custom(func(a: ZonePlan, b: ZonePlan) -> bool:
        return (a.at.distance_squared_to(_gate)
                < b.at.distance_squared_to(_gate)))


func _name_all() -> void:
    var used: Dictionary = {}
    for plan in _plans:
        var title: String = plan.rule("name")
        if ZoneRules.FILLERS.has(plan.kind):
            title = "%s %s" % [_direction(plan.at), title]
        used[title] = used.get(title, 0) + 1
        plan.display_name = title
        plan.landmark = plan.rule("landmark")
        if used[title] > 1:
            plan.display_name = "%s %d" % [title, used[title]]


func _direction(at: Vector2) -> String:
    var count := ZoneRules.DIRECTIONS.size()
    # 도시가 가로로 길어서 비율로 재야 북부와 남부가 골고루 나온다.
    var offset := (at - _city.get_center()) / _city.size
    return ZoneRules.DIRECTIONS[
            posmod(roundi(offset.angle() / TAU * count), count)]
