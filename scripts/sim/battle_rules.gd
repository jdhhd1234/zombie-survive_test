class_name BattleRules
extends RefCounted
## 일정 간격으로 실행되는 규칙: 분대 위치 판정, 전투 결과 반영, 구조, 시설 복구.


func step(
        state: GameState,
        zones: Array[Zone],
        squads: Array[Squad],
        crowd: CrowdSystem,
        delta: float,
) -> void:
    _locate_squads(zones, squads, crowd)
    _set_skills(state, squads, crowd)
    crowd.update_combat(delta, state.ammo > 0.0)
    _apply_combat(state, zones, squads, crowd, delta)

    for zone in zones:
        if zone.zombies == 0 and not zone.controlled:
            _secure(state, zone, crowd)
        var present := _squads_in(zone, squads)
        if present.is_empty():
            continue
        if zone.zombies > 0:
            # 구역에 들어와 자리 잡은 분대는 숨을 수 없다. 남은 좀비가 모두 몰려온다.
            crowd.alert_group(Balance.ZOMBIE_GROUP_BASE + zone.id)
        else:
            _repair(state, zone, present, delta)
            _scavenge(state, zone, present, delta)
        if zone.id == Scenario.BASE_ZONE:
            for squad in present:
                squad.fatigue = maxf(
                        0.0, squad.fatigue - Balance.FATIGUE_RECOVERY * delta)


func _locate_squads(
        zones: Array[Zone], squads: Array[Squad], crowd: CrowdSystem
) -> void:
    for squad in squads:
        squad.moving = crowd.is_group_moving(squad.id)
        squad.zone_id = -1
        if squad.moving or squad.soldiers == 0:
            continue
        var center := crowd.get_group_center(squad.id)
        for zone in zones:
            if zone.contains(center):
                squad.zone_id = zone.id
                break


func _squads_in(zone: Zone, squads: Array[Squad]) -> Array[Squad]:
    var present: Array[Squad] = []
    for squad in squads:
        if squad.zone_id == zone.id and squad.soldiers > 0:
            present.append(squad)
    return present


## 분대 전체에 걸리는 조건(병과, 피로, 사기)을 사격 실력으로 넘긴다.
## 병사 개인의 판단과 연결망을 통한 협조는 C++ 전투에서 계산한다.
func _set_skills(
        state: GameState, squads: Array[Squad], crowd: CrowdSystem
) -> void:
    var morale := 0.5 + state.morale / 200.0
    for squad in squads:
        var skill := (1.0 - 0.5 * squad.fatigue) * morale
        if squad.kind == Balance.KIND_ENGINEER:
            skill *= Balance.ENGINEER_SKILL
        crowd.set_group_skill(squad.id, skill)


func _apply_combat(
        state: GameState,
        zones: Array[Zone],
        squads: Array[Squad],
        crowd: CrowdSystem,
        delta: float,
) -> void:
    var shots := 0
    for squad in squads:
        var fired := crowd.get_combat_shots(squad.id)
        shots += fired
        if fired > 0:
            squad.fatigue = minf(
                    1.0, squad.fatigue + Balance.FATIGUE_GAIN * delta)
        squad.links = crowd.get_group_links(squad.id)
        squad.networks = crowd.get_group_networks(squad.id)
        squad.has_radio = crowd.get_group_has_radio(squad.id)
        squad.mission = crowd.get_group_mission(squad.id)
        squad.order_reach = crowd.get_group_order_reach(squad.id)
        squad.panicking = crowd.get_group_panic(squad.id)
        var fallen := crowd.get_combat_deaths(squad.id)
        if fallen > 0:
            _take_losses(state, squad, fallen)
    state.ammo = maxf(0.0, state.ammo - shots * Balance.AMMO_PER_SHOT)

    for zone in zones:
        var killed := crowd.get_combat_deaths(
                Balance.ZOMBIE_GROUP_BASE + zone.id)
        zone.zombies = maxi(0, zone.zombies - killed)


func _take_losses(state: GameState, squad: Squad, count: int) -> void:
    squad.soldiers = maxi(0, squad.soldiers - count)
    var bitten := state.roll(count, Balance.BITE_CHANCE)
    squad.infected += bitten
    state.losses_today += count - bitten


func _secure(state: GameState, zone: Zone, crowd: CrowdSystem) -> void:
    zone.controlled = true
    if zone.id == Scenario.BASE_ZONE:
        state.notify("기지 안의 감염자를 모두 제압했다.")
        return

    var found: PackedStringArray = []
    for key in zone.loot:
        var amount: float = zone.loot[key]
        state.set(key, state.get(key) + amount)
        found.append("%s %d" % [_resource_name(key), int(amount)])
    zone.loot = {}

    var rescued := zone.civilians
    var infected := int(rescued * Balance.RESCUE_INFECTED_RATIO)
    var group := Balance.CIVILIAN_GROUP_BASE + zone.id
    crowd.remove_units(group, infected)
    crowd.set_group_target(group, Scenario.civilian_camp(zone.id))
    state.civilians += rescued - infected
    state.infected_civilians += infected
    zone.civilians = 0

    var text := "%s 탈환. 민간인 %d명 구조(감염 의심 %d명)." % [
        zone.display_name, rescued, infected]
    if not found.is_empty():
        text += " 확보: " + ", ".join(found)
    state.notify(text)


func _repair(
        state: GameState, zone: Zone, present: Array[Squad], delta: float
) -> void:
    if zone.facility.is_empty() or zone.restored:
        return
    var engineers := 0
    for squad in present:
        if squad.kind == Balance.KIND_ENGINEER:
            engineers += squad.soldiers
    if engineers == 0 or state.fuel <= 0.0:
        return

    state.fuel = maxf(0.0, state.fuel - Balance.REPAIR_FUEL * delta)
    zone.repair = minf(
            1.0, zone.repair + engineers * Balance.REPAIR_RATE * delta)
    if zone.repair >= 1.0:
        zone.restored = true
        state.notify("%s 복구 완료." % zone.facility_name())


func _scavenge(
        state: GameState, zone: Zone, present: Array[Squad], delta: float
) -> void:
    if zone.supplies.is_empty():
        return
    var searchers := 0
    for squad in present:
        if squad.kind == Balance.KIND_INFANTRY:
            searchers += squad.soldiers
    if searchers == 0:
        return

    var amount := searchers * Balance.SCAVENGE_RATE * delta
    for key in zone.supplies.keys():
        var found := minf(amount, zone.supplies[key])
        zone.supplies[key] -= found
        state.set(key, state.get(key) + found)
        if zone.supplies[key] <= 0.0:
            zone.supplies.erase(key)
    if zone.supplies.is_empty():
        state.notify("%s 수색 완료. 남은 물자가 없다." % zone.display_name)


func _resource_name(key: String) -> String:
    match key:
        "ammo":
            return "탄약"
        "fuel":
            return "연료"
        "food":
            return "식량"
        "meds":
            return "의약품"
    return key
