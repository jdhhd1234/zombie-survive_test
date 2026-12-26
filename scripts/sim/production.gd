class_name Production
extends RefCounted
## 전차공장과 병력훈련소의 생산, 그리고 훈련소에서 쉬는 병사의 훈련.

signal vehicle_built(vehicle: Tank)

enum Kind {
    TANK, EXCAVATOR, RECRUITS, STRYKER, BRADLEY, ENGINEER_VEHICLE,
}

const NAMES: Array[String] = [
    "전차 생산", "포크레인 생산", "병력 훈련", "스트라이커 생산",
    "브래들리 생산", "공병차량 생산",
]
const MATERIAL_COSTS: Array[int] = [120, 60, 40, 70, 95, 90]
const FUEL_COSTS: Array[int] = [30, 10, 0, 15, 25, 20]
const TIMES: Array[float] = [45.0, 25.0, 20.0, 28.0, 36.0, 34.0]
const SOURCES: Array[Structure.Kind] = [
    Structure.Kind.TANK_FACTORY, Structure.Kind.TANK_FACTORY,
    Structure.Kind.TRAINING_CAMP, Structure.Kind.TANK_FACTORY,
    Structure.Kind.TANK_FACTORY, Structure.Kind.TANK_FACTORY,
]
const MAX_VEHICLES: int = 9
const RECRUIT_COUNT: int = 5
const TRAINING_RANGE: float = 32.0
const TRAINING_RATE: float = 0.1  # 훈련소 둘레에서 쉬는 병사의 초당 경험

var timers: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]  # 0보다 크면 만드는 중


## 시킬 수 없으면 이유를, 시킬 수 있으면 빈 문자열을 돌려준다.
func blocker(
        kind: Kind, supply: Supply, sites: Construction,
        squads: Array[Squad], vehicles: int
) -> String:
    if timers[kind] > 0.0:
        return "%d초 남음" % ceili(timers[kind])
    if not sites.has_done(SOURCES[kind]):
        return "%s 필요" % Structure.NAMES[SOURCES[kind]]
    if kind == Kind.RECRUITS:
        if _vacancies(squads).is_empty():
            return "빈자리 없음"
    elif vehicles + _vehicles_under_way() >= MAX_VEHICLES:
        return "차량 정원 %d대" % MAX_VEHICLES
    if supply.materials < MATERIAL_COSTS[kind]:
        return "자재 부족"
    if not supply.can_pay(0, FUEL_COSTS[kind]):
        return "연료 부족"
    return ""


## blocker가 비어 있을 때만 부른다.
func order(kind: Kind, supply: Supply) -> void:
    supply.materials -= MATERIAL_COSTS[kind]
    supply.pay(0, FUEL_COSTS[kind])
    timers[kind] = TIMES[kind]


func step(
        state: GameState, sites: Construction, squads: Array[Squad],
        crowd: CrowdSystem, delta: float
) -> void:
    for camp in sites.done_of(Structure.Kind.TRAINING_CAMP):
        _train(camp, squads, delta)
    for kind in timers.size():
        if timers[kind] <= 0.0:
            continue
        timers[kind] -= delta
        if timers[kind] > 0.0:
            continue
        timers[kind] = 0.0
        var source: Structure = sites.done_of(SOURCES[kind])[-1]
        if kind == Kind.RECRUITS:
            _graduate(state, source, squads, crowd)
        else:
            _roll_out(state, kind, source)


func _vehicles_under_way() -> int:
    var count := 0
    for kind in timers.size():
        if kind != Kind.RECRUITS and timers[kind] > 0.0:
            count += 1
    return count


## 전사해서 비어 있는 자리. 예비대로 대기 중인 자리는 빼고 센다.
func _vacancies(squads: Array[Squad]) -> Array[Squad]:
    var empty: Array[Squad] = []
    for squad in squads:
        if squad.deployed and squad.soldiers == 0:
            empty.append(squad)
    return empty


func _graduate(
        state: GameState, camp: Structure, squads: Array[Squad],
        crowd: CrowdSystem
) -> void:
    var empty := _vacancies(squads)
    var count := mini(RECRUIT_COUNT, empty.size())
    for i in count:
        var spot := camp.gate() + Vector3((i - 2) * 2.5, 0.0, 0.0)
        empty[i].fatigue = 0.0
        empty[i].experience = Veterancy.EXPERIENCE[Veterancy.REGULAR]
        empty[i].deploy(crowd, spot, spot)
    state.notify("훈련병 %d명 배치. %s으로 시작한다." % [
        count, Veterancy.NAMES[Veterancy.REGULAR]])


func _roll_out(state: GameState, kind: Kind, factory: Structure) -> void:
    var spec := TankSpec.excavator()
    if kind == Kind.TANK:
        spec = TankSpec.m1a2()
    elif kind == Kind.STRYKER:
        spec = TankSpec.stryker()
    elif kind == Kind.BRADLEY:
        spec = TankSpec.bradley()
    elif kind == Kind.ENGINEER_VEHICLE:
        spec = TankSpec.engineer_vehicle()
    vehicle_built.emit(Tank.new(spec, factory.gate(), 0.0))
    state.notify("%s 출고." % spec.display_name)


func _train(
        camp: Structure, squads: Array[Squad], delta: float
) -> void:
    var limit := Veterancy.EXPERIENCE[Veterancy.VETERAN]
    for squad in squads:
        if squad.soldiers == 0 or squad.moving or squad.experience >= limit:
            continue
        if squad.position.distance_to(camp.position) < TRAINING_RANGE:
            squad.experience = minf(
                    limit, squad.experience + TRAINING_RATE * delta)
