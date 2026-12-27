class_name BattleRules
extends RefCounted
## 일정 간격으로 실행되는 규칙: 병사 위치 판정, 전투 결과 반영, 구역 탈환, 승패.
## 병사와 좀비 개개의 판단과 좀비 군집 신호는 C++ 전투(CrowdSystem)에서 계산한다.

const CRY_INTERVAL: float = 20.0  # 같은 구역의 생존자 피습 경보 간격
# 생존자 구조로 이기려면 잃은 사람보다 구한 사람이 많아야 한다
const RESCUE_SHARE: float = 0.5


func step(
        state: GameState,
        zones: Array[Zone],
        squads: Array[Squad],
        crowd: CrowdSystem,
        delta: float,
) -> void:
    _locate_squads(zones, squads, crowd)
    _set_skills(squads, crowd)
    crowd.update_combat(delta, state.supply.ammo > 0)
    state.supply.step(zones, delta)
    _apply_combat(state, zones, squads, crowd, delta)
    _count_bitten(state, zones, crowd, delta)

    for zone in zones:
        if zone.zombies == 0 and not zone.controlled:
            zone.controlled = true
            state.notify("%s 탈환." % zone.display_name)
            _gather_survivors(state, zone, crowd)
        if crowd.is_seen(zone.center()):
            zone.known_zombies = zone.zombies
    for squad in squads:
        if squad.zone_id == Scenario.BASE_ZONE:
            squad.fatigue = maxf(
                    0.0, squad.fatigue - Balance.FATIGUE_RECOVERY * delta)
    check_outcome(state, zones, squads)


## 모든 구역의 좀비를 잡거나, 살아 있는 생존자를 다 구하면 승리.
## 병사를 모두 잃으면 패배.
func check_outcome(
        state: GameState, zones: Array[Zone], squads: Array[Squad]
) -> void:
    if not state.outcome.is_empty():
        return
    var soldiers := 0
    for squad in squads:
        soldiers += squad.soldiers
    if soldiers == 0:
        state.outcome = "lose"
        state.loss_reason = "병력이 전멸했다."
        state.notify(state.loss_reason)
        return
    var zombies := 0
    var survivors := 0
    for zone in zones:
        zombies += zone.zombies
        survivors += zone.survivors
    var saved := state.survivors_saved
    var known := saved + state.survivors_lost + state.survivors_abandoned
    if zombies == 0:
        state.win_reason = "구역의 좀비를 모두 소탕했다."
    elif survivors == 0 and saved > known * RESCUE_SHARE:
        state.win_reason = "살아 있는 생존자를 모두 구했다."
    else:
        return
    state.outcome = "win"
    state.notify(state.win_reason)


## 숨어 있던 생존자가 구역의 빈터로 나와 구조 헬기를 기다린다.
func _gather_survivors(
        state: GameState, zone: Zone, crowd: CrowdSystem
) -> void:
    if zone.survivors == 0:
        return
    var group := Balance.SURVIVOR_GROUP_BASE + zone.id
    crowd.set_formation(group, Balance.SURVIVOR_SPEED,
            Balance.SQUAD_SPACING, true)
    crowd.add_units(
            Balance.KIND_CIVILIAN, group, zone.pickup(), zone.survivors)
    state.notify("생존자 %d명이 %s에서 구조를 기다린다. 수송 헬기를 보내라." % [
        zone.survivors, zone.display_name])


func _locate_squads(
        zones: Array[Zone], squads: Array[Squad], crowd: CrowdSystem
) -> void:
    for squad in squads:
        squad.moving = crowd.is_group_moving(squad.id)
        squad.zone_id = -1
        if squad.soldiers == 0:
            continue
        if squad.carrier != null:
            squad.position = squad.carrier.position
            squad.moving = squad.carrier.is_moving()
            continue
        var center := crowd.get_group_center(squad.id)
        squad.position = center
        if squad.moving:
            continue
        for zone in zones:
            if zone.contains(center):
                squad.zone_id = zone.id
                break


## 병과, 피로, 숙련도를 사격 실력으로 넘긴다.
func _set_skills(squads: Array[Squad], crowd: CrowdSystem) -> void:
    for squad in squads:
        var skill := 1.0 - 0.5 * squad.fatigue
        skill *= Veterancy.AIM[squad.rank()]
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
    for squad in squads:
        var shots := crowd.get_combat_shots(squad.id)
        state.supply.use_ammo(shots)
        if shots > 0:
            var gain := Balance.FATIGUE_GAIN * Veterancy.FATIGUE[squad.rank()]
            squad.fatigue = minf(1.0, squad.fatigue + gain * delta)
            _learn(state, squad, crowd.get_combat_kills(squad.id))
        var fallen := crowd.get_combat_deaths(squad.id)
        if fallen == 0:
            continue
        squad.soldiers = maxi(0, squad.soldiers - fallen)
        state.soldiers_lost += fallen
        state.fallen.append(squad.position)
        state.notify("%s 전사." % squad.display_name)

    for zone in zones:
        var killed := 0
        for group in zone.groups:
            killed += crowd.get_combat_deaths(group)
        zone.zombies = maxi(0, zone.zombies - killed)
        state.zombies_killed += killed


## 사살한 만큼 경험이 쌓인다. 진급은 드문 특수병부터 알린다.
func _learn(state: GameState, squad: Squad, kills: int) -> void:
    if kills == 0:
        return
    var before := squad.rank()
    squad.experience += kills
    var rank := squad.rank()
    if rank > before and rank >= Veterancy.SPECIAL:
        state.notify("%s 진급: %s." % [
            squad.display_name, Veterancy.NAMES[rank]])


## 좀비에게 물려 죽은 생존자를 센다. 이들도 곧 좀비로 일어난다.
func _count_bitten(
        state: GameState, zones: Array[Zone], crowd: CrowdSystem,
        delta: float
) -> void:
    for zone in zones:
        zone.cry_wait = maxf(0.0, zone.cry_wait - delta)
        var dead := crowd.get_combat_deaths(
                Balance.SURVIVOR_GROUP_BASE + zone.id)
        if dead == 0:
            continue
        zone.survivors = maxi(0, zone.survivors - dead)
        state.survivors_lost += dead
        if zone.cry_wait <= 0.0:
            zone.cry_wait = CRY_INTERVAL
            state.alert("%s 생존자가 공격받는다." % zone.display_name)
    var deaths := crowd.get_death_events()
    var fields := CrowdSystem.DEATH_EVENT_FIELDS
    for i in range(0, deaths.size() - fields + 1, fields):
        if int(deaths[i + 3]) == Balance.KIND_CIVILIAN:
            state.fallen.append(Vector3(deaths[i], 0.0, deaths[i + 1]))
