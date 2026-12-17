class_name DailyRules
extends RefCounted
## 하루가 끝날 때 실행되는 규칙: 소비, 감염, 사기, 치안, 승패.


func end_day(
        state: GameState,
        zones: Array[Zone],
        squads: Array[Squad],
        crowd: CrowdSystem,
) -> void:
    var power := _restored(zones, "power")
    var water := _restored(zones, "water")

    _consume(state, squads, zones, power)
    _treat_infection(state, zones, squads, crowd, water)
    _update_morale(state, squads, crowd)
    _update_security(state, zones, squads, crowd, power, water)
    _check_outcome(state, zones, squads, power, water)

    state.losses_today = 0
    state.day += 1


func soldier_count(squads: Array[Squad]) -> int:
    var total := 0
    for squad in squads:
        total += squad.soldiers
    return total


func _restored(zones: Array[Zone], facility: String) -> bool:
    for zone in zones:
        if zone.facility == facility:
            return zone.restored
    return false


func _consume(
        state: GameState, squads: Array[Squad], zones: Array[Zone],
        power: bool,
) -> void:
    var infected := state.infected_civilians
    for squad in squads:
        infected += squad.infected
    var people := soldier_count(squads) + state.civilians + infected
    var need := people * Balance.FOOD_PER_PERSON
    state.food_short = state.food < need
    state.food = maxf(0.0, state.food - need)
    if state.food_short:
        state.notify("식량이 바닥났다. 배급을 받지 못한 사람이 있다.")

    state.power_out = false
    if not power:
        if state.fuel >= Balance.GENERATOR_FUEL:
            state.fuel -= Balance.GENERATOR_FUEL
        else:
            state.fuel = 0.0
            state.power_out = true
            state.notify("발전기 연료가 떨어져 기지 전력이 끊겼다.")

    if _restored(zones, "hospital"):
        state.meds += Balance.HOSPITAL_MEDS


func _treat_infection(
        state: GameState,
        zones: Array[Zone],
        squads: Array[Squad],
        crowd: CrowdSystem,
        water: bool,
) -> void:
    var turn_chance := Balance.TURN_CHANCE
    if water:
        turn_chance *= Balance.WATER_TURN_FACTOR
    var turned := 0

    for squad in squads:
        if squad.infected == 0:
            continue
        var treated := mini(squad.infected, int(state.meds))
        state.meds -= treated
        var recovered := state.roll(treated, Balance.RECOVER_CHANCE)
        var lost := state.roll(squad.infected - treated, turn_chance)
        squad.infected -= recovered + lost
        squad.soldiers += recovered
        turned += lost
        if recovered > 0:
            crowd.add_units(squad.kind, squad.id,
                    crowd.get_group_center(squad.id), recovered)

    if state.infected_civilians > 0:
        var treated := mini(state.infected_civilians, int(state.meds))
        state.meds -= treated
        var recovered := state.roll(treated, Balance.RECOVER_CHANCE)
        var lost := state.roll(
                state.infected_civilians - treated, turn_chance)
        state.infected_civilians -= recovered + lost
        state.civilians += recovered
        turned += lost
        crowd.add_units(Balance.KIND_CIVILIAN, Balance.BASE_CIVILIAN_GROUP,
                Scenario.civilian_camp(6), recovered)

    if turned > 0:
        var base := zones[Scenario.BASE_ZONE]
        base.zombies += turned
        base.controlled = false
        crowd.add_units(Balance.KIND_ZOMBIE,
                Balance.ZOMBIE_GROUP_BASE + base.id,
                Scenario.civilian_camp(4), turned)
        state.notify("치료받지 못한 감염자 %d명이 기지 안에서 변이했다."
                % turned)


func _update_morale(
        state: GameState, squads: Array[Squad], crowd: CrowdSystem
) -> void:
    var change := Balance.MORALE_RECOVERY
    change -= state.losses_today * Balance.MORALE_PER_LOSS
    if state.food_short:
        change -= 12.0
    if state.power_out:
        change -= 5.0
    state.morale = clampf(state.morale + change, 0.0, 100.0)

    if state.morale >= Balance.DESERTION_MORALE:
        return
    var deserters := int(soldier_count(squads) * Balance.DESERTION_RATIO)
    for i in deserters:
        var largest: Squad = null
        for squad in squads:
            if largest == null or squad.soldiers > largest.soldiers:
                largest = squad
        largest.soldiers -= 1
        crowd.remove_units(largest.id, 1)
    if deserters > 0:
        state.notify("사기가 무너져 병사 %d명이 탈영했다." % deserters)


func _update_security(
        state: GameState,
        zones: Array[Zone],
        squads: Array[Squad],
        crowd: CrowdSystem,
        power: bool,
        water: bool,
) -> void:
    if state.civilians == 0:
        return

    var garrison := 0
    for squad in squads:
        if squad.zone_id == Scenario.BASE_ZONE \
                and squad.kind == Balance.KIND_INFANTRY:
            garrison += 1
    var target := 50.0 + mini(garrison * 5, 20)
    if power and not state.power_out:
        target += 15.0
    if water:
        target += 10.0
    if state.food_short:
        target -= 35.0
    if not zones[Scenario.BASE_ZONE].controlled:
        target -= 20.0
    state.security = clampf(
            state.security + (target - state.security)
            * Balance.SECURITY_FOLLOW, 0.0, 100.0)

    if state.security >= Balance.RIOT_SECURITY:
        return
    var lost_food := state.food * Balance.RIOT_FOOD_LOSS
    var fled := int(state.civilians * Balance.RIOT_FLEE_RATIO)
    state.food -= lost_food
    state.civilians -= fled
    _remove_civilians(crowd, fled)
    state.notify("폭동 발생. 식량 %d 약탈, 민간인 %d명 이탈." % [
        int(lost_food), fled])


func _remove_civilians(crowd: CrowdSystem, count: int) -> void:
    var left := count
    var groups: Array[int] = [Balance.BASE_CIVILIAN_GROUP]
    for zone_id in range(1, 7):
        groups.append(Balance.CIVILIAN_GROUP_BASE + zone_id)
    for group in groups:
        if left == 0:
            return
        left -= crowd.remove_units(group, left)


func _check_outcome(
        state: GameState,
        zones: Array[Zone],
        squads: Array[Squad],
        power: bool,
        water: bool,
) -> void:
    var infected := 0
    for squad in squads:
        infected += squad.infected
    if soldier_count(squads) + infected == 0:
        state.outcome = "lose"
        state.notify("병력이 전멸했다.")
        return
    if state.morale <= 0.0:
        state.outcome = "lose"
        state.notify("사기가 완전히 무너져 지휘 체계가 붕괴했다.")
        return
    if state.civilians > 0 and state.security <= 0.0:
        state.outcome = "lose"
        state.notify("치안이 무너져 군정이 통제력을 잃었다.")
        return

    for zone in zones:
        if not zone.controlled:
            return
    if power and water:
        state.outcome = "win"
        state.notify("도시 전역을 탈환하고 전력과 수도를 복구했다.")
