class_name HordeForce
extends RefCounted
## 떠돌이 좀비: 통제 구역을 노리는 습격, 구역 함락, 되살아난 전사자.

const FIRST_RAID: float = 100.0
const RAID_INTERVAL: float = 85.0
const WARNING_TIME: float = 20.0
const RAID_START_SIZE: int = 40
const RAID_GROWTH: int = 8
const RAID_MAX_SIZE: int = 160
const RAID_SPEED: float = 3.0
# 습격은 목표에서 남쪽이나 북쪽으로 이만큼 떨어진 곳에 모여 온다
const RAID_DISTANCE: float = 170.0
const EDGE_Z: float = 430.0
const MUTANT_WAVE: int = 2  # 이 습격부터 특수 좀비가 섞인다
const RAID_MUTANTS: float = 2.0  # 습격 무리에 특수 좀비가 섞이는 배율

const THREAT_MIN: int = 3  # 이보다 적으면 구역이 위험하지 않다
const FALL_TIME: float = 40.0  # 지키는 병력이 없을 때 빼앗기기까지
const RISE_TIME: float = 8.0  # 전사자가 좀비로 일어나기까지
const DECAY_TIME: float = 40.0  # 좀비 구역의 생존자가 한 명 줄어드는 간격

var raids: Array[Raid] = []
var warning: Raid = null  # 예고한 다음 습격
var timer: float = FIRST_RAID

var _wave: int = 0
var _next_group: int = Balance.LOOSE_GROUP_BASE
var _loose: Array[int] = []
var _fallen: PackedVector3Array = []
var _rise_times: PackedFloat32Array = []
var _decay: float = 0.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
    _rng.seed = 20261223


func step(
        state: GameState,
        zones: Array[Zone],
        squads: Array[Squad],
        tanks: Array[Tank],
        crowd: CrowdSystem,
        delta: float,
) -> void:
    _count_kills(state, crowd)
    _schedule(state, zones, crowd, delta)
    _raise_fallen(state, crowd, delta)
    for zone in zones:
        if zone.controlled:
            _press(state, zone, squads, tanks, crowd, delta)
    _decay += delta
    if _decay >= DECAY_TIME:
        _decay -= DECAY_TIME
        for zone in zones:
            if not zone.controlled and zone.survivors > 0:
                zone.survivors -= 1
                state.survivors_lost += 1


## 거리 곳곳에 떠돌이 좀비를 풀어 둔다. 구역 좀비와 달리 승리 조건이 아니다.
func scatter(strays: PackedVector3Array, crowd: CrowdSystem) -> void:
    # 자리는 x, z이고 y에 마릿수가 담겨 있다.
    for stray in strays:
        infect(crowd, Vector3(stray.x, 0.0, stray.z), int(stray.y))


## 습격을 예고한다. 예고 시간이 지나면 launch가 불린다.
func announce(state: GameState, zones: Array[Zone]) -> void:
    var held: Array[Zone] = []
    for zone in zones:
        if zone.controlled:
            held.append(zone)
    if held.is_empty():
        return
    var target := held[_rng.randi_range(0, held.size() - 1)]
    var side := 1.0
    if target.center().z < -1.0:
        side = -1.0
    elif target.center().z < 1.0 and _rng.randf() < 0.5:
        side = -1.0
    var size := mini(RAID_MAX_SIZE, RAID_START_SIZE + RAID_GROWTH * _wave)
    var origin := Vector3(
            target.center().x + _rng.randf_range(-40.0, 40.0), 0.0,
            target.center().z + RAID_DISTANCE * side)
    if absf(origin.z) > EDGE_Z:
        origin.z = target.center().z - RAID_DISTANCE * side
    warning = Raid.new(_new_group(), target.id, origin, size)
    _wave += 1
    state.alert("무리 이동 감지. %s 쪽으로 온다. 도착 전에 막아라."
            % target.display_name)


func launch(zones: Array[Zone], crowd: CrowdSystem) -> void:
    var raid := warning
    warning = null
    crowd.set_formation(raid.group, RAID_SPEED, Balance.CROWD_SPACING, true)
    crowd.add_units(Balance.KIND_ZOMBIE, raid.group, raid.origin, raid.size)
    if _wave > MUTANT_WAVE:
        mutate(crowd, raid.group, raid.size, RAID_MUTANTS)
    crowd.set_group_target(raid.group, zones[raid.zone_id].center())
    raids.append(raid)


## 무리 일부를 특수 좀비로 바꾼다. 무리의 수는 그대로다.
static func mutate(
        crowd: CrowdSystem, group: int, size: int, scale: float = 1.0
) -> void:
    for kind: int in Balance.MUTANT_SHARES:
        crowd.mutate_units(group, kind,
                roundi(size * scale / Balance.MUTANT_SHARES[kind]))


func _schedule(
        state: GameState, zones: Array[Zone], crowd: CrowdSystem,
        delta: float
) -> void:
    timer -= delta
    if warning == null and timer <= WARNING_TIME:
        announce(state, zones)
    if timer <= 0.0:
        timer += RAID_INTERVAL
        if warning != null:
            launch(zones, crowd)


func _count_kills(state: GameState, crowd: CrowdSystem) -> void:
    for i in range(raids.size() - 1, -1, -1):
        var raid := raids[i]
        state.zombies_killed += crowd.get_combat_deaths(raid.group)
        if crowd.get_group_size(raid.group) == 0:
            raids.remove_at(i)
            state.notify("습격 무리를 전멸시켰다.")
    for i in range(_loose.size() - 1, -1, -1):
        var deaths := crowd.get_combat_deaths(_loose[i])
        state.zombies_killed += deaths
        # 무리 크기를 세는 일은 전체 유닛을 훑으므로 죽은 좀비가 있을 때만 한다.
        if deaths > 0 and crowd.get_group_size(_loose[i]) == 0:
            _loose.remove_at(i)


## 물려 죽은 병사와 생존자는 잠시 뒤 그 자리에서 좀비로 일어난다.
func _raise_fallen(
        state: GameState, crowd: CrowdSystem, delta: float
) -> void:
    for point in state.fallen:
        _fallen.append(point)
        _rise_times.append(RISE_TIME)
    state.fallen.clear()
    for i in range(_rise_times.size() - 1, -1, -1):
        _rise_times[i] -= delta
        if _rise_times[i] > 0.0:
            continue
        infect(crowd, _fallen[i], 1)
        _rise_times.remove_at(i)
        _fallen.remove_at(i)


func infect(crowd: CrowdSystem, point: Vector3, count: int) -> void:
    var group := _new_group()
    crowd.set_formation(group, 0.0, Balance.CROWD_SPACING, true)
    crowd.add_units(Balance.KIND_ZOMBIE, group, point, count)
    _loose.append(group)


func _press(
        state: GameState,
        zone: Zone,
        squads: Array[Squad],
        tanks: Array[Tank],
        crowd: CrowdSystem,
        delta: float,
) -> void:
    var was_safe := zone.threat < THREAT_MIN
    zone.threat = 0
    var reach := zone.rect.size.x * 0.75
    for zombie in crowd.get_zombies_near(zone.center(), reach):
        if zone.rect.has_point(zombie):
            zone.threat += 1
    if zone.threat < THREAT_MIN or _is_defended(zone, squads, tanks):
        zone.fall = maxf(0.0, zone.fall - delta / FALL_TIME)
        return
    if was_safe:
        state.alert("%s에 지키는 병력이 없다." % zone.display_name)
    zone.fall += delta / FALL_TIME
    if zone.fall >= 1.0:
        _lose_zone(state, zone, crowd)


func _is_defended(
        zone: Zone, squads: Array[Squad], tanks: Array[Tank]
) -> bool:
    for squad in squads:
        if squad.soldiers > 0 and zone.contains(squad.position):
            return true
    for tank in tanks:
        if tank.spec.armed and zone.contains(tank.position):
            return true
    return false


func _lose_zone(state: GameState, zone: Zone, crowd: CrowdSystem) -> void:
    zone.controlled = false
    zone.fall = 0.0
    zone.threat = 0
    zone.zombies = 0
    zone.groups.clear()
    for i in range(raids.size() - 1, -1, -1):
        var raid := raids[i]
        if raid.zone_id != zone.id:
            continue
        raids.remove_at(i)
        # 속도를 그대로 두어 아직 오는 중인 좀비도 구역까지 걸어온다.
        zone.groups.append(raid.group)
        zone.zombies += crowd.get_group_size(raid.group)
    # 이 구역에 습격 무리가 없으면 흩어진 좀비가 차지한 것이다.
    if zone.zombies == 0:
        var group := _new_group()
        crowd.set_formation(group, 0.0, Balance.CROWD_SPACING, true)
        crowd.add_units(Balance.KIND_ZOMBIE, group, zone.center(), THREAT_MIN)
        zone.groups.append(group)
        zone.zombies = THREAT_MIN
    # 피하지 못한 생존자는 감염된다.
    var waiting := crowd.get_group_size(Balance.SURVIVOR_GROUP_BASE + zone.id)
    if waiting > 0:
        var at := crowd.get_group_center(
                Balance.SURVIVOR_GROUP_BASE + zone.id)
        crowd.remove_units(Balance.SURVIVOR_GROUP_BASE + zone.id, waiting)
        infect(crowd, at, waiting)
        state.survivors_lost += waiting
        zone.survivors = 0
    state.alert("%s 함락." % zone.display_name)
    if zone.id == Scenario.BASE_ZONE:
        state.outcome = "lose"
        state.loss_reason = "%s가 무너졌다." % zone.display_name


func _new_group() -> int:
    _next_group += 1
    return _next_group
