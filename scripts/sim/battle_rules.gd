class_name BattleRules
extends RefCounted
## 일정 간격으로 실행되는 규칙: 병사 위치 판정, 전투 결과 반영, 구역 탈환, 승패.
## 병사와 좀비 개개의 판단과 좀비 군집 신호는 C++ 전투(CrowdSystem)에서 계산한다.


func step(
        state: GameState,
        zones: Array[Zone],
        squads: Array[Squad],
        crowd: CrowdSystem,
        delta: float,
) -> void:
    _locate_squads(zones, squads, crowd)
    _set_skills(squads, crowd)
    crowd.update_combat(delta, true)
    _apply_combat(state, zones, squads, crowd, delta)

    for zone in zones:
        if zone.zombies == 0 and not zone.controlled:
            zone.controlled = true
            state.notify("%s 탈환." % zone.display_name)
    for squad in squads:
        if squad.zone_id == Scenario.BASE_ZONE:
            squad.fatigue = maxf(
                    0.0, squad.fatigue - Balance.FATIGUE_RECOVERY * delta)
    check_outcome(state, zones, squads)


## 좀비를 모두 잡으면 승리, 병사를 모두 잃으면 패배.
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
        state.notify("병력이 전멸했다.")
        return
    for zone in zones:
        if zone.zombies > 0:
            return
    state.outcome = "win"
    state.notify("도시의 좀비를 모두 소탕했다.")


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


## 병과와 피로를 사격 실력으로 넘긴다.
func _set_skills(squads: Array[Squad], crowd: CrowdSystem) -> void:
    for squad in squads:
        var skill := 1.0 - 0.5 * squad.fatigue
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
        if crowd.get_combat_shots(squad.id) > 0:
            squad.fatigue = minf(
                    1.0, squad.fatigue + Balance.FATIGUE_GAIN * delta)
        var fallen := crowd.get_combat_deaths(squad.id)
        if fallen == 0:
            continue
        squad.soldiers = maxi(0, squad.soldiers - fallen)
        state.soldiers_lost += fallen
        state.notify("%s 전사." % squad.display_name)

    for zone in zones:
        var killed := crowd.get_combat_deaths(
                Balance.ZOMBIE_GROUP_BASE + zone.id)
        zone.zombies = maxi(0, zone.zombies - killed)
        state.zombies_killed += killed
