class_name BattleRules
extends RefCounted
## 일정 간격으로 실행되는 규칙: 분대 위치 판정, 전투, 구조, 시설 복구.


func step(
        state: GameState,
        zones: Array[Zone],
        squads: Array[Squad],
        crowd: CrowdSystem,
        delta: float,
) -> void:
    _locate_squads(zones, squads, crowd)
    for zone in zones:
        var present := _squads_in(zone, squads)
        if present.is_empty():
            continue
        if zone.zombies > 0:
            _fight(state, zone, present, crowd, delta)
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


func _fight(
        state: GameState,
        zone: Zone,
        present: Array[Squad],
        crowd: CrowdSystem,
        delta: float,
) -> void:
    var fire := 0.0
    for squad in present:
        var weight := 1.0
        if squad.kind == Balance.KIND_ENGINEER:
            weight = Balance.ENGINEER_FIRE
        fire += squad.soldiers * weight * (1.0 - 0.5 * squad.fatigue)
        squad.fatigue = minf(1.0, squad.fatigue + Balance.FATIGUE_GAIN * delta)
    fire *= 0.5 + state.morale / 200.0

    var kills := fire * Balance.KILL_RATE * delta
    if state.ammo <= 0.0:
        kills *= Balance.MELEE_FACTOR
    else:
        state.ammo = maxf(0.0, state.ammo - kills * Balance.AMMO_PER_KILL)

    # 좀비가 많을수록, 화력이 약할수록 피해가 커진다.
    var pressure := zone.zombies / (zone.zombies + fire * 2.0)
    zone.loss_progress += zone.zombies * Balance.LOSS_RATE * pressure * delta
    zone.kill_progress += kills

    var killed := mini(int(zone.kill_progress), zone.zombies)
    zone.kill_progress -= killed
    zone.zombies -= killed
    crowd.remove_units(Balance.ZOMBIE_GROUP_BASE + zone.id, killed)

    var losses := int(zone.loss_progress)
    zone.loss_progress -= losses
    for i in losses:
        _take_loss(state, present, crowd)

    if zone.zombies == 0:
        _secure(state, zone, crowd)


func _take_loss(
        state: GameState, present: Array[Squad], crowd: CrowdSystem
) -> void:
    var target: Squad = null
    for squad in present:
        if target == null or squad.soldiers > target.soldiers:
            target = squad
    if target == null or target.soldiers == 0:
        return
    target.soldiers -= 1
    crowd.remove_units(target.id, 1)
    if state.rng.randf() < Balance.BITE_CHANCE:
        target.infected += 1
    else:
        state.losses_today += 1


func _secure(state: GameState, zone: Zone, crowd: CrowdSystem) -> void:
    zone.controlled = true
    zone.kill_progress = 0.0
    zone.loss_progress = 0.0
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
