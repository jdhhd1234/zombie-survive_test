extends SceneTree
## 게임 규칙 테스트. 실행:
## godot --headless --path . --script res://tests/test_rules.gd

const MAIN := preload("res://scripts/main.gd")
const DUEL := preload("res://tests/network_duel.gd")

var _failures: int = 0


func _initialize() -> void:
    _test_spawn()
    _test_zone_recapture()
    _test_network()
    _test_radio_pickup()
    _test_command()
    _test_blind_command()
    _test_repair_needs_control()
    _test_daily_food()
    _test_outcomes()
    if _failures > 0:
        print("FAILED: %d" % _failures)
        quit(1)
    else:
        print("ALL PASSED")
        quit(0)


func _check(condition: bool, text: String) -> void:
    if not condition:
        _failures += 1
        print("FAIL: " + text)


func _world() -> Dictionary:
    var zones := Scenario.create_zones()
    var squads := Scenario.create_squads()
    var crowd := CrowdSystem.new()
    MAIN.spawn_units(crowd, zones, squads)
    return {
        "state": GameState.new(1), "zones": zones, "squads": squads,
        "crowd": crowd,
    }


func _run(world: Dictionary, seconds: float) -> void:
    var battle := BattleRules.new()
    var daily := DailyRules.new()
    var state: GameState = world.state
    var time := 0.0
    while time < seconds and state.outcome.is_empty():
        world.crowd.update(Balance.SIM_STEP)
        battle.step(state, world.zones, world.squads, world.crowd,
                Balance.SIM_STEP)
        state.day_time += Balance.SIM_STEP
        if state.day_time >= Balance.DAY_LENGTH:
            state.day_time -= Balance.DAY_LENGTH
            daily.end_day(state, world.zones, world.squads, world.crowd)
        time += Balance.SIM_STEP


func _test_spawn() -> void:
    var world := _world()
    var zombies := 0
    var civilians := 0
    for zone in world.zones:
        zombies += zone.zombies
        civilians += zone.civilians
    _check(world.crowd.get_unit_count() == 400 + zombies + civilians,
            "every soldier, zombie and civilian is a crowd unit")
    _check(world.crowd.get_group_size(0) == Scenario.SQUAD_SIZE,
            "squad 0 has its soldiers")


func _test_zone_recapture() -> void:
    var world := _world()
    var zone: Zone = world.zones[1]
    for squad_id in [0, 1, 2]:
        world.crowd.set_group_target(squad_id,
                zone.center() + Vector3(0.0, 0.0, (squad_id - 1) * 14.0))
    _run(world, 200.0)

    var state: GameState = world.state
    _check(zone.controlled, "three squads retake the north residential zone")
    _check(world.crowd.get_group_size(Balance.ZOMBIE_GROUP_BASE + 1) == 0,
            "killed zombies are removed from the crowd")
    _check(state.civilians > 0, "survivors are rescued")
    _check(state.ammo < Balance.START_AMMO, "fighting uses ammo")

    # 혼자 큰 무리에 뛰어든 분대는 피해를 입는다.
    world = _world()
    world.crowd.set_group_target(0, world.zones[1].center())
    _run(world, 120.0)
    _check(world.squads[0].soldiers < Scenario.SQUAD_SIZE,
            "a lone squad charging a big horde takes losses")
    _check(world.crowd.get_group_size(0) == world.squads[0].soldiers,
            "squad size matches the crowd after combat deaths")


func _test_network() -> void:
    # 같은 밀도, 같은 병력이라도 서로 말이 통해야 더 강하다.
    var off_alive := 0
    var off_kills := 0
    var on_alive := 0
    var on_kills := 0
    for seed_value in range(1, 5):
        var off := DUEL.run(16, 2, Balance.SQUAD_SPACING, false, seed_value)
        var on := DUEL.run(16, 2, Balance.SQUAD_SPACING, true, seed_value)
        off_alive += off.survivors
        off_kills += off.kills
        on_alive += on.survivors
        on_kills += on.kills
    _check(on_alive > off_alive + 8,
            "a talking squad loses fewer soldiers (%d vs %d alive)"
            % [on_alive, off_alive])
    _check(on_kills > off_kills,
            "a talking squad kills more zombies (%d vs %d)"
            % [on_kills, off_kills])


func _test_radio_pickup() -> void:
    # 무전병이 쓰러지면 잠시 무전이 끊겼다가 다른 병사가 무전기를 줍는다.
    var crowd := CrowdSystem.new()
    crowd.set_formation(0, 0.0, Balance.SQUAD_SPACING, false)
    crowd.add_units(Balance.KIND_INFANTRY, 0, Vector3.ZERO, 8)
    crowd.update_combat(Balance.SIM_STEP, true)
    _check(crowd.get_group_has_radio(0), "a new squad gets a radio")
    var removed := 0
    while crowd.get_group_has_radio(0) and removed < 7:
        crowd.remove_units(0, 1)
        removed += 1
        crowd.update_combat(Balance.SIM_STEP, true)
    _check(not crowd.get_group_has_radio(0),
            "the radio goes silent when its carrier is gone")
    var silent := 0.0
    while not crowd.get_group_has_radio(0) and silent < 10.0:
        crowd.update_combat(Balance.SIM_STEP, true)
        silent += Balance.SIM_STEP
    _check(silent > 3.5 and silent < 4.5,
            "another soldier picks the radio up after ~4 s (%.1f s)"
            % silent)


func _test_command() -> void:
    # 빽빽한 분대는 지휘 AI가 멈춰 횡대로 벌려 세우면 덜 잃는다.
    var off_alive := 0
    var on_alive := 0
    for seed_value in range(1, 9):
        off_alive += DUEL.run(16, 2, Balance.SQUAD_SPACING, true,
                seed_value, false, false).survivors
        on_alive += DUEL.run(16, 2, Balance.SQUAD_SPACING, true,
                seed_value, false, true).survivors
    _check(on_alive > off_alive,
            "a commanded squad loses fewer soldiers (%d vs %d alive)"
            % [on_alive, off_alive])


func _test_blind_command() -> void:
    # 지휘 AI는 무전망으로 올라온 보고만 본다. 통신이 끊기면 임무를 바꾸지 못한다.
    for network in [true, false]:
        var crowd := CrowdSystem.new()
        crowd.set_network_enabled(network)
        crowd.set_formation(0, Balance.SOLDIER_SPEED,
                Balance.SQUAD_SPACING, false)
        crowd.add_units(Balance.KIND_INFANTRY, 0, Vector3.ZERO, 16)
        crowd.set_formation(100, 0.0, Balance.CROWD_SPACING, true)
        crowd.add_units(Balance.KIND_ZOMBIE, 100, Vector3(30, 0, 0), 32)
        crowd.set_group_target(0, Vector3(30, 0, 0))
        var changed := false
        for step in 100:
            crowd.update(Balance.SIM_STEP)
            crowd.update_combat(Balance.SIM_STEP, true)
            if step == 0:
                _check(crowd.get_group_order_reach(0) == 1.0,
                        "a briefing reaches the whole squad at once")
            if crowd.get_group_mission(0) != CrowdSystem.MISSION_ADVANCE:
                changed = true
        if network:
            _check(changed, "the commander halts a squad facing a horde")
        else:
            _check(not changed, "a commander without reports cannot act")


func _test_repair_needs_control() -> void:
    var world := _world()
    var plant: Zone = world.zones[5]
    world.crowd.set_group_target(8, plant.center())
    var repaired_while_infested := false
    for i in 400:
        _run(world, Balance.SIM_STEP)
        if plant.zombies > 0 and plant.repair > 0.0:
            repaired_while_infested = true
    _check(not repaired_while_infested,
            "engineers cannot repair an infested zone")

    # 기지에서 발전소로 가는 직선 경로가 남부 주택가를 지나므로 함께 비운다.
    for zone_id in [4, 5]:
        world.zones[zone_id].zombies = 0
        world.crowd.remove_units(Balance.ZOMBIE_GROUP_BASE + zone_id, 9999)
    world.crowd.set_group_target(9, plant.center())
    _run(world, 60.0)
    _check(plant.repair > 0.0, "engineers repair a cleared zone")


func _test_daily_food() -> void:
    var world := _world()
    var state: GameState = world.state
    var food := state.food
    DailyRules.new().end_day(state, world.zones, world.squads, world.crowd)
    _check(is_equal_approx(food - state.food, 400.0),
            "400 soldiers eat 400 rations a day")
    _check(state.day == 2, "day advances")


func _test_outcomes() -> void:
    var world := _world()
    for zone in world.zones:
        zone.controlled = true
        zone.restored = not zone.facility.is_empty()
    DailyRules.new().end_day(world.state, world.zones, world.squads,
            world.crowd)
    _check(world.state.outcome == "win", "all zones and utilities win")

    world = _world()
    for squad in world.squads:
        squad.soldiers = 0
    DailyRules.new().end_day(world.state, world.zones, world.squads,
            world.crowd)
    _check(world.state.outcome == "lose", "losing every soldier loses")
