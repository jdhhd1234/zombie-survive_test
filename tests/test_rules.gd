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
    _test_horde_hears_and_relays()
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
        "state": GameState.new(), "zones": zones, "squads": squads,
        "crowd": crowd,
    }


func _run(world: Dictionary, seconds: float) -> void:
    var battle := BattleRules.new()
    var state: GameState = world.state
    var time := 0.0
    while time < seconds and state.outcome.is_empty():
        world.crowd.update(Balance.SIM_STEP)
        battle.step(state, world.zones, world.squads, world.crowd,
                Balance.SIM_STEP)
        time += Balance.SIM_STEP


func _test_spawn() -> void:
    var world := _world()
    var zombies := 0
    for zone in world.zones:
        zombies += zone.zombies
    _check(zombies >= 100, "the city holds at least 100 zombies")
    _check(world.crowd.get_unit_count() == 20 + zombies,
            "every soldier and zombie is a crowd unit")
    _check(world.crowd.get_group_size(0) == Scenario.SQUAD_SIZE,
            "squad 0 has its soldiers")


func _test_zone_recapture() -> void:
    var world := _world()
    var zone: Zone = world.zones[1]
    for squad_id in 16:
        world.crowd.set_group_target(squad_id,
                zone.center() + Vector3(-30.0, 0.0, (squad_id - 7.5) * 2.5))
    _run(world, 240.0)

    var state: GameState = world.state
    _check(zone.controlled, "the infantry retakes the north residential zone")
    _check(world.crowd.get_group_size(Balance.ZOMBIE_GROUP_BASE + 1) == 0,
            "killed zombies are removed from the crowd")
    _check(state.zombies_killed > 0, "kills are counted")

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


func _test_horde_hears_and_relays() -> void:
    # 병사 넷이 미끼 좀비를 쏜다. 70m 밖 좀비는 총소리를 듣고, 98m 밖 좀비는
    # 들을 수 없지만 들은 좀비의 울부짖음을 전해 듣고 다가와야 한다.
    var crowd := CrowdSystem.new()
    crowd.set_formation(0, Balance.SOLDIER_SPEED, Balance.SQUAD_SPACING, false)
    crowd.add_units(Balance.KIND_INFANTRY, 0, Vector3.ZERO, 4)
    var starts: Array[float] = [12.0, 70.0, 98.0]
    for i in starts.size():
        crowd.set_formation(100 + i, 0.0, Balance.CROWD_SPACING, true)
        crowd.add_units(Balance.KIND_ZOMBIE, 100 + i,
                Vector3(starts[i], 0, 0), 1)
    var alerted := 0
    for step in 60:
        _step(crowd)
        alerted = maxi(alerted, crowd.get_alerted_zombie_count())
    _check(crowd.get_group_center(101).x < 65.0,
            "a zombie that hears gunfire closes in (x=%.1f)"
            % crowd.get_group_center(101).x)
    _check(crowd.get_group_center(102).x < 93.0,
            "a zombie out of earshot follows the relayed shout (x=%.1f)"
            % crowd.get_group_center(102).x)
    _check(alerted >= 2, "the alarm spreads through the horde")


func _test_outcomes() -> void:
    var battle := BattleRules.new()
    var world := _world()
    for zone in world.zones:
        zone.zombies = 0
    battle.check_outcome(world.state, world.zones, world.squads)
    _check(world.state.outcome == "win", "killing every zombie wins")

    world = _world()
    for squad in world.squads:
        squad.soldiers = 0
    battle.check_outcome(world.state, world.zones, world.squads)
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
