extends SceneTree
## 게임 규칙 테스트. 실행:
## godot --headless --path . --script res://tests/test_rules.gd

const MAIN := preload("res://scripts/main.gd")

var _failures: int = 0


func _process(_delta: float) -> bool:
    # 카메라 전역 변환이 필요한 검사가 있어 트리가 돈 뒤에 실행한다.
    _test_spawn()
    _test_zone_recapture()
    _test_soldiers_fire()
    _test_repair_needs_control()
    _test_daily_food()
    _test_outcomes()
    _test_unit_poses()
    _test_obstacle_path()
    if _failures > 0:
        print("FAILED: %d" % _failures)
        quit(1)
    else:
        print("ALL PASSED")
        quit(0)
    return true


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
    _check(world.crowd.get_unit_count() == 20 + zombies + civilians,
            "every soldier, zombie and civilian is a crowd unit")
    _check(world.crowd.get_group_size(0) == Scenario.SQUAD_SIZE,
            "squad 0 has its soldiers")


func _test_zone_recapture() -> void:
    var world := _world()
    var zone: Zone = world.zones[1]
    for squad_id in 6:
        world.crowd.set_group_target(squad_id,
                zone.center() + Vector3(0.0, 0.0, (squad_id - 2.5) * 3.0))
    _run(world, 200.0)

    var state: GameState = world.state
    _check(zone.controlled, "six soldiers retake the north residential zone")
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


func _duel_crowd(zombies: int, distance: float) -> CrowdSystem:
    var crowd := CrowdSystem.new()
    crowd.set_formation(0, Balance.SOLDIER_SPEED, Balance.SQUAD_SPACING, false)
    crowd.add_units(Balance.KIND_INFANTRY, 0, Vector3.ZERO, 16)
    crowd.set_formation(100, 0.0, Balance.CROWD_SPACING, true)
    crowd.add_units(Balance.KIND_ZOMBIE, 100, Vector3(distance, 0, 0), zombies)
    return crowd


func _step(crowd: CrowdSystem) -> void:
    crowd.update(Balance.SIM_STEP)
    crowd.update_combat(Balance.SIM_STEP, true)


func _test_soldiers_fire() -> void:
    # 사거리 안 좀비를 보면 멈춰서 쏜다.
    var crowd := _duel_crowd(1, 10.0)
    var shots := 0
    for step in 10:
        _step(crowd)
        shots += crowd.get_combat_shots(0)
    _check(shots > 0, "soldiers fire at a zombie in range")


func _test_repair_needs_control() -> void:
    var world := _world()
    var plant: Zone = world.zones[5]
    world.crowd.set_group_target(Scenario.INFANTRY_COUNT, plant.center())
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
    world.crowd.set_group_target(Scenario.INFANTRY_COUNT + 1,
            plant.center())
    _run(world, 60.0)
    _check(plant.repair > 0.0, "engineers repair a cleared zone")


func _test_daily_food() -> void:
    var world := _world()
    var state: GameState = world.state
    var food := state.food
    DailyRules.new().end_day(state, world.zones, world.squads, world.crowd)
    _check(is_equal_approx(food - state.food, 20.0),
            "20 soldiers eat 20 rations a day")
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


func _test_unit_poses() -> void:
    # 동작 자리마다 프레임 구간을 따로 주고, 버퍼의 프레임이 어느 구간에 있는지 본다.
    var table := PackedFloat32Array()
    table.resize(CrowdSystem.POSE_COUNT * CrowdSystem.CLIP_FIELDS)
    for pose in CrowdSystem.POSE_COUNT:
        table[pose * CrowdSystem.CLIP_FIELDS] = pose * 100
        table[pose * CrowdSystem.CLIP_FIELDS + 1] = 10
        table[pose * CrowdSystem.CLIP_FIELDS + 3] = 1
    table[CrowdSystem.POSE_MOVE * CrowdSystem.CLIP_FIELDS + 2] = 6.0
    table[CrowdSystem.POSE_WORK * CrowdSystem.CLIP_FIELDS + 1] = 0

    var crowd := CrowdSystem.new()
    crowd.configure_lods(
            PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0]),
            PackedInt32Array([100, 0, 0, 0, 0]))
    crowd.set_unit_clips(Balance.KIND_INFANTRY, table)
    crowd.set_formation(0, Balance.SOLDIER_SPEED, Balance.SQUAD_SPACING,
            false)
    crowd.add_units(Balance.KIND_INFANTRY, 0, Vector3(0, 0, -30), 4)
    var camera := Camera3D.new()
    root.add_child(camera)

    _check(_pose_of(crowd, camera) == CrowdSystem.POSE_IDLE,
            "standing soldiers play idle")
    crowd.set_group_target(0, Vector3(20, 0, -30))
    crowd.update(Balance.SIM_STEP)
    _check(_pose_of(crowd, camera) == CrowdSystem.POSE_MOVE,
            "marching soldiers play move")
    camera.free()


func _pose_of(crowd: CrowdSystem, camera: Camera3D) -> int:
    crowd.update_render(camera, 720.0, 0.1)
    var buffer := crowd.get_buffer(Balance.KIND_INFANTRY, 0)
    if crowd.get_visible_count(Balance.KIND_INFANTRY, 0) == 0:
        return -1
    # 인스턴스 하나는 float 16개이고 12번째가 프레임 A다.
    return int(buffer[12]) / 100


func _test_obstacle_path() -> void:
    # 앞을 가로막는 벽이 있으면 돌아서 가고, 아무도 벽을 뚫지 않는다.
    var crowd := CrowdSystem.new()
    crowd.add_obstacle(Vector3(12, 0, 0), Vector2(1, 30), 0.0, true)
    _check(crowd.is_nav_blocked(Vector3(12, 0, 0)), "wall blocks the grid")
    _check(crowd.get_cover_count() > 0, "wall offers cover points")
    crowd.set_formation(0, Balance.SOLDIER_SPEED, Balance.SQUAD_SPACING,
            false)
    crowd.add_units(Balance.KIND_INFANTRY, 0, Vector3.ZERO, 8)
    crowd.set_group_target(0, Vector3(24, 0, 0))
    for i in 400:
        crowd.update(Balance.SIM_STEP)
    var center := crowd.get_group_center(0)
    _check(center.x > 20.0, "squad walks around the wall (x=%.1f)"
            % center.x)
