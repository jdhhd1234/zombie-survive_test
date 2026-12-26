class_name Construction
extends RefCounted
## 시설 건설: 자리 검사, 자재 지불, 공병과 포크레인의 작업, FOB의 휴식 효과.

signal started(structure: Structure)
signal finished(structure: Structure)

const ENGINEER_RATE: float = 0.6  # 한 명이 초당 하는 일
const EXCAVATOR_RATE: float = 6.0
const REACH: float = 9.0  # 부지 가장자리에서 이만큼 안이면 일한다
const ENGINEER_LEARNING: float = 0.08  # 일하는 공병의 초당 경험
const ZOMBIE_CLEARANCE: float = 25.0
const GAP: float = 3.0  # 시설 사이 간격
const PICKUP_ROOM: float = 14.0  # 구조 헬기가 내릴 자리의 한 변
const PROBE_STEP: float = 1.5
const DEPOT_REACH: float = 14.0  # FOB 둘레에서 탄약을 채우는 거리
const FOB_REST_RANGE: float = 40.0

var structures: Array[Structure] = []


func has_done(kind: Structure.Kind) -> bool:
    return not done_of(kind).is_empty()


func done_of(kind: Structure.Kind) -> Array[Structure]:
    var found: Array[Structure] = []
    for structure in structures:
        if structure.kind == kind and structure.is_done():
            found.append(structure)
    return found


## 지을 수 없으면 이유를, 지을 수 있으면 빈 문자열을 돌려준다.
func site_problem(
        kind: Structure.Kind, at: Vector3, zones: Array[Zone],
        crowd: CrowdSystem
) -> String:
    var plot := Structure.footprint_at(kind, at)
    if not Scenario.AREA.encloses(plot.grow(GAP)):
        return "작전 지역 밖이다"
    for zone in zones:
        if not zone.controlled and zone.rect.intersects(plot):
            return "통제하지 못한 구역이다"
        if zone.id == Scenario.BASE_ZONE:
            continue
        var room := Vector2.ONE * PICKUP_ROOM
        var pickup := Vector2(zone.pickup().x, zone.pickup().z)
        if plot.intersects(Rect2(pickup - room * 0.5, room)):
            return "구조 헬기가 내리는 자리다"
    for pad: Vector3 in [Scenario.GUNSHIP_PAD, Scenario.TRANSPORT_PAD]:
        if plot.grow(9.5).has_point(Vector2(pad.x, pad.z)):
            return "헬기장과 겹친다"
    for other in structures:
        if other.footprint().grow(GAP).intersects(plot):
            return "다른 시설과 겹친다"
    if _is_blocked(plot, crowd):
        return "건물이나 잔해가 있다"
    if not crowd.get_zombies_near(at, ZOMBIE_CLEARANCE).is_empty():
        return "좀비가 가까이 있다"
    return ""


## 부지를 잡고 자재를 낸다. 거절되면 이유를 돌려준다.
func begin(
        kind: Structure.Kind, at: Vector3, supply: Supply,
        zones: Array[Zone], crowd: CrowdSystem
) -> String:
    if supply.materials < Structure.COSTS[kind]:
        return "자재 부족"
    var problem := site_problem(kind, at, zones, crowd)
    if not problem.is_empty():
        return problem
    supply.materials -= Structure.COSTS[kind]
    var structure := Structure.new(kind, Vector3(at.x, 0.0, at.z))
    structures.append(structure)
    started.emit(structure)
    return ""


func step(
        state: GameState, squads: Array[Squad], tanks: Array[Tank],
        delta: float
) -> void:
    for tank in tanks:
        tank.working = false
    for structure in structures:
        if structure.is_done():
            if structure.kind == Structure.Kind.FOB:
                _rest(structure, squads, delta)
            continue
        var done := _labour(structure, squads, tanks, delta)
        structure.progress += done / Structure.WORK[structure.kind]
        if structure.is_done():
            state.notify("%s 완공." % Structure.NAMES[structure.kind])
            finished.emit(structure)


## 탄약을 채울 수 있는 곳인지: 주 기지와 완공한 FOB
func is_depot(at: Vector3) -> bool:
    if Scenario.BASE_RECT.has_point(_flat(at)):
        return true
    for fob in done_of(Structure.Kind.FOB):
        if fob.footprint().grow(DEPOT_REACH).has_point(_flat(at)):
            return true
    return false


## 착공할 때 부지 안의 차량을 문 앞으로 뺀다. FOB 지휘소 뒤에서는 스스로 못 나온다.
func clear_vehicles(structure: Structure, tanks: Array[Tank]) -> void:
    for tank in tanks:
        if structure.footprint().has_point(_flat(tank.position)):
            tank.position = structure.gate()
            tank.path.clear()


func _labour(
        structure: Structure, squads: Array[Squad], tanks: Array[Tank],
        delta: float
) -> float:
    var done := 0.0
    var reach := structure.footprint().grow(REACH)
    for squad in squads:
        if squad.kind != Balance.KIND_ENGINEER or squad.soldiers == 0:
            continue
        if squad.carrier != null:
            continue
        if squad.moving or not reach.has_point(_flat(squad.position)):
            continue
        done += ENGINEER_RATE * delta
        squad.experience += ENGINEER_LEARNING * delta
    for tank in tanks:
        if not tank.spec.builder or tank.is_moving():
            continue
        if reach.has_point(_flat(tank.position)):
            tank.working = true
            tank.work_point = structure.position
            done += EXCAVATOR_RATE * delta
    return done


func _rest(
        structure: Structure, squads: Array[Squad], delta: float
) -> void:
    for squad in squads:
        var gap := squad.position.distance_to(structure.position)
        if gap < FOB_REST_RANGE:
            squad.fatigue = maxf(
                    0.0, squad.fatigue - Balance.FATIGUE_RECOVERY * delta)


func _is_blocked(plot: Rect2, crowd: CrowdSystem) -> bool:
    var columns := ceili(plot.size.x / PROBE_STEP)
    var rows := ceili(plot.size.y / PROBE_STEP)
    for row in rows + 1:
        for column in columns + 1:
            var x := plot.position.x + plot.size.x * column / columns
            var z := plot.position.y + plot.size.y * row / rows
            if crowd.is_nav_blocked(Vector3(x, 0.0, z)):
                return true
    return false


func _flat(point: Vector3) -> Vector2:
    return Vector2(point.x, point.z)
