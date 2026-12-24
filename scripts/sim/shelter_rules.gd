class_name ShelterRules
extends RefCounted
## 구조를 기다리는 생존자가 가까운 대피소로 걸어가 들어간다.
## 정원이 차면 남은 사람은 버림받고, 문 앞에 남아 좀비에게 노출된다.

const RANGE: float = 160.0  # 이보다 먼 생존자는 구조 헬기를 기다린다
const DOOR_RANGE: float = 13.0
const ENTER_INTERVAL: float = 0.2

var _wait: float = 0.0


func step(
        state: GameState, zones: Array[Zone], sites: Construction,
        crowd: CrowdSystem, delta: float
) -> void:
    _wait -= delta
    var may_enter := _wait <= 0.0
    if may_enter:
        _wait = ENTER_INTERVAL
    for zone in zones:
        if not zone.controlled or zone.survivors <= 0:
            zone.refuge = null
            continue
        if zone.refuge == null:
            _send(state, zone, sites, crowd)
        elif may_enter:
            _admit(state, zone, crowd)


func _send(
        state: GameState, zone: Zone, sites: Construction,
        crowd: CrowdSystem
) -> void:
    var group := Balance.SURVIVOR_GROUP_BASE + zone.id
    var best := RANGE
    for shelter in sites.done_of(Structure.Kind.SHELTER):
        var gap := zone.pickup().distance_to(shelter.position)
        if shelter.occupants < Structure.SHELTER_CAPACITY and gap < best:
            best = gap
            zone.refuge = shelter
    if zone.refuge == null:
        return
    crowd.set_group_target(group, zone.refuge.gate())
    state.notify("%s 생존자 %d명이 대피소로 걸어간다. 호위하라." % [
        zone.display_name, zone.survivors])


func _admit(state: GameState, zone: Zone, crowd: CrowdSystem) -> void:
    var group := Balance.SURVIVOR_GROUP_BASE + zone.id
    var gate := zone.refuge.gate()
    if crowd.get_group_center(group).distance_to(gate) > DOOR_RANGE:
        return
    if zone.refuge.occupants < Structure.SHELTER_CAPACITY:
        if crowd.remove_units(group, 1) > 0:
            zone.refuge.occupants += 1
            zone.survivors -= 1
            state.survivors_saved += 1
        return
    # 더 받을 수 없다. 남은 사람은 구조 대상에서 빠져 문 앞에 흩어진다.
    var left := zone.survivors
    var outside := Balance.ABANDONED_GROUP_BASE + zone.id
    crowd.remove_units(group, left)
    crowd.set_formation(outside, Balance.SURVIVOR_SPEED,
            Balance.CROWD_SPACING, true)
    crowd.add_units(Balance.KIND_CIVILIAN, outside, gate, left)
    crowd.set_group_target(outside, gate)
    zone.survivors = 0
    state.survivors_abandoned += left
    state.alert("대피소 정원 초과. 생존자 %d명이 버림받았다." % left)
