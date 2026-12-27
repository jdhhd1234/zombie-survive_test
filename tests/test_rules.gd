extends SceneTree
## 게임 규칙 테스트. 실행:
## godot --headless --path . --script res://tests/test_rules.gd
## 뒤에 "-- 0 4"처럼 붙이면 넷으로 나눈 것 가운데 첫 조각만 돌린다.

const MAIN := preload("res://scripts/main.gd")

var _failures: int = 0


func _process(_delta: float) -> bool:
    # 카메라 전역 변환이 필요한 검사가 있어 트리가 돈 뒤에 실행한다.
    var tests: Array[Callable] = [
        _test_spawn,
        _test_zone_recapture,
        _test_soldiers_fire,
        _test_horde_hears_and_relays,
        _test_outcomes,
        _test_unit_poses,
        _test_obstacle_path,
        _test_horde_shares_path,
        _test_team_keeps_apart,
        _test_map_placement,
        _test_tank_guns,
        _test_tank_drives,
        _test_move_order_first,
        _test_bodies_do_not_overlap,
        _test_pushed_sleepers_settle,
        _test_sleepers_yield_to_bodies,
        _test_profiler,
        _test_detour_around_tank,
        _test_tank_hull_stays_out,
        _test_vision,
        _test_raid_takes_empty_zone,
        _test_fallen_rise,
        _test_supply,
        _test_fire_support,
        _test_evacuation,
        _test_direct_control,
        _test_walks_past_post,
        _test_recruits,
        _test_map_generator,
        _test_zone_planner,
        _test_survivors_bitten,
        _test_death_events,
        _test_construction,
        _test_production,
        _test_shelter_capacity,
        _test_forward_helipad,
        _test_veterancy,
        _test_pilot_gunship,
        _test_gunship_patrol,
        _test_more_helicopters,
        _test_expedition_camp,
        _test_mutants,
        _test_boomer,
        _test_fester_and_flybat,
        _test_vehicle_loss,
        _test_transport,
        _test_building_collapse,
        _test_car_chain,
        _test_corpse_drag,
        _test_corpse_ragdoll,
        _test_ammunition,
        _test_bradley_burst,
        _test_repair_vehicle,
        _test_campaign,
        _test_surveyed_regions,
        _test_air_strike,
        _test_bombs_hurt_friends,
        _test_air_to_air,
    ]
    var part := 0
    var parts := 1
    var args := OS.get_cmdline_user_args()
    if args.size() == 2:
        part = int(args[0])
        parts = int(args[1])
    for i in tests.size():
        if i % parts == part:
            tests[i].call()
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
    var zones := Scenario.create_zones(
            Scenario.plan_map(Scenario.DEFAULT_SEED))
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
    var deployed := 0
    for squad in world.squads:
        deployed += squad.soldiers
    _check(world.crowd.get_unit_count() == deployed + zombies,
            "every deployed soldier and zombie is a crowd unit")
    _check(world.squads.size() < Balance.ZOMBIE_GROUP_BASE,
            "soldier groups do not run into zombie groups")
    _check(world.crowd.get_group_size(0) == Scenario.SQUAD_SIZE,
            "squad 0 has its soldiers")


func _test_zone_recapture() -> void:
    # 시작 좀비 수(Scenario)를 바꿔도 규칙 검사는 같은 규모로 한다.
    var world := _world()
    world.crowd.remove_units(Balance.ZOMBIE_GROUP_BASE + 1,
            world.zones[1].zombies - 18)
    world.zones[1].zombies = 18
    for zone_id in range(2, world.zones.size()):
        world.crowd.remove_units(Balance.ZOMBIE_GROUP_BASE + zone_id,
                world.zones[zone_id].zombies)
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
    battle.check_outcome(world.state, world.zones, world.squads)
    _check(world.state.outcome == "", "the battle starts undecided")
    for zone in world.zones:
        zone.zombies = 0
    battle.check_outcome(world.state, world.zones, world.squads)
    _check(world.state.outcome == "win", "killing every zombie wins")

    world = _world()
    for zone in world.zones:
        zone.survivors = 0
    world.state.survivors_lost = 400
    world.state.survivors_saved = 200
    battle.check_outcome(world.state, world.zones, world.squads)
    _check(world.state.outcome == "", "letting most of them die does not win")
    world.state.survivors_lost = 100
    battle.check_outcome(world.state, world.zones, world.squads)
    _check(world.state.outcome == "win", "rescuing the survivors wins")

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


func _test_horde_shares_path() -> void:
    # 큰 무리가 ㄷ자 벽 안에서 나와 목적지로 간다. 곧장 걸으면 벽에 갇힌다.
    var crowd := CrowdSystem.new()
    crowd.add_obstacle(Vector3(40, 0, 0), Vector2(2, 120), 0.0, false)
    crowd.add_obstacle(Vector3(10, 0, -60), Vector2(62, 2), 0.0, false)
    crowd.add_obstacle(Vector3(10, 0, 60), Vector2(62, 2), 0.0, false)
    crowd.set_formation(100, 6.0, 1.5, true)
    crowd.add_units(Balance.KIND_ZOMBIE, 100, Vector3(10, 0, 0), 900)
    crowd.set_group_target(100, Vector3(120, 0, 0))
    for i in roundi(4.0 / Balance.SIM_STEP):
        crowd.update(Balance.SIM_STEP)
    # 가던 중에 북쪽 길이 막혀도 새 길을 찾아야 한다.
    crowd.add_obstacle(Vector3(0, 0, -90), Vector2(2, 60), 0.0, false)
    crowd.add_obstacle(Vector3(60, 0, -90), Vector2(2, 60), 0.0, false)
    for i in roundi(56.0 / Balance.SIM_STEP):
        crowd.update(Balance.SIM_STEP)
    var arrived := crowd.get_zombies_near(Vector3(120, 0, 0), 45.0).size()
    _check(arrived >= 880, "a big horde walks around the walls (%d of 900)"
            % arrived)


func _test_team_keeps_apart() -> void:
    # 한 명씩 따로인 병사 16명이 벽을 돌아 함께 갈 때 한 줄로 겹치지 않는다.
    var crowd := CrowdSystem.new()
    crowd.add_obstacle(Vector3(20, 0, 0), Vector2(1, 40), 0.0, true)
    for i in 16:
        crowd.set_formation(i, Balance.SOLDIER_SPEED, Balance.SQUAD_SPACING,
                false)
        crowd.add_units(Balance.KIND_INFANTRY, i, _team_slot(0.0, i), 1)
        crowd.set_group_target(i, _team_slot(50.0, i))
    var crowded := 0
    for step in 300:
        crowd.update(Balance.SIM_STEP)
        crowded += _count_overlaps(crowd, 16)
    print("overlaps on the way: %d" % crowded)
    _check(crowded < 100, "a team does not bunch up (%d overlaps)" % crowded)
    for i in 16:
        _check(not crowd.is_group_moving(i),
                "soldier %d reaches the formation slot" % i)

    # 건물 안을 찍어도 저마다 다른 빈자리를 받는다.
    var selection := UnitSelection.new()
    for i in 16:
        selection.ids.append(i)
    crowd.add_obstacle(Vector3(100, 0, 0), Vector2(30, 24), 0.0, true)
    var targets := selection.formation_targets(Vector3(100, 0, 0), crowd)
    _check(targets.size() == 16, "every soldier gets a slot")
    for i in targets:
        _check(not crowd.is_nav_blocked(targets[i]),
                "slot %d is outside the building" % i)

    # 같은 자리에 완전히 겹친 병사도 흩어져 멈춘다.
    crowd = CrowdSystem.new()
    for i in 6:
        crowd.set_formation(i, Balance.SOLDIER_SPEED, Balance.SQUAD_SPACING,
                false)
        crowd.add_units(Balance.KIND_INFANTRY, i, Vector3.ZERO, 1)
    for step in 100:
        crowd.update(Balance.SIM_STEP)
    _check(_count_overlaps(crowd, 6) == 0, "stacked soldiers spread out")


func _team_slot(x: float, index: int) -> Vector3:
    return Vector3(x + (index / 4) * 2.5, 0.0, (index % 4 - 1.5) * 2.5)


func _count_overlaps(crowd: CrowdSystem, count: int) -> int:
    var overlaps := 0
    for a in count:
        for b in a:
            var gap := crowd.get_group_center(a).distance_to(
                    crowd.get_group_center(b))
            if gap < 0.7:
                overlaps += 1
    return overlaps


func _test_map_placement() -> void:
    # 에디터에서 놓은 노드와 코드로 놓은 것이 모두 같은 장애물이 된다.
    var library := AssetLibrary.new()
    var world := WorldView.new()
    var map := Node3D.new()
    map.name = "Map"
    world.add_child(map)
    var folder := Node3D.new()
    folder.position = Vector3(30, 0, 0)
    map.add_child(folder)
    var truck: Node3D = load(
            "res://assets/models/v2/vehicles/military_truck.glb").instantiate()
    truck.position = Vector3(10, 0, 0)
    folder.add_child(truck)
    # 여섯 칸 철망의 가운데 두 칸을 비우고, 통과 그룹을 단 폴더에 모래주머니를 둔다.
    var row := PropRow.new()
    row.model = load("res://assets/models/v2/props/chainlink_fence.glb")
    row.count = 6
    row.gaps = [2, 3] as Array[int]
    row.position = Vector3(-60, 0, 0)
    map.add_child(row)
    var ghosts := Node3D.new()
    ghosts.add_to_group(WorldView.PASSABLE_GROUP)
    map.add_child(ghosts)
    var bags: Node3D = load(
            "res://assets/models/v2/props/sandbags.glb").instantiate()
    bags.position = Vector3(0, 0, -50)
    ghosts.add_child(bags)
    root.add_child(world)
    world.build([] as Array[Zone], library)
    world.place("props/wall_segment", Vector3(0, 0, 50), 0.0)
    var crowd := CrowdSystem.new()
    world.register_obstacles(crowd, library)
    _check(crowd.get_obstacle_count() == 6, "scene and code both place")
    _check(crowd.is_nav_blocked(Vector3(-60, 0, 0)), "the fence row blocks")
    _check(not crowd.is_nav_blocked(Vector3(-50, 0, 0)),
            "a gap in the fence row is open")
    _check(not crowd.is_nav_blocked(Vector3(0, 0, -50)),
            "a prop in a passable folder does not block")
    _check(crowd.is_nav_blocked(Vector3(40, 0, 3)),
            "the truck blocks along its real length")
    _check(not crowd.is_nav_blocked(Vector3(44, 0, 0)),
            "the truck does not block beside it")
    _check(crowd.is_nav_blocked(Vector3(0, 0, 50)), "the coded wall blocks")
    world.free()


func _test_tank_guns() -> void:
    var crowd := CrowdSystem.new()
    crowd.set_formation(100, 0.0, Balance.CROWD_SPACING, true)
    crowd.add_units(Balance.KIND_ZOMBIE, 100, Vector3(50, 0, 0), 30)
    crowd.set_formation(101, 0.0, Balance.CROWD_SPACING, true)
    crowd.add_units(Balance.KIND_ZOMBIE, 101, Vector3(0, 0, -150), 10)
    var tank := Tank.new(TankSpec.m1a2(), Vector3.ZERO, 0.0)
    var kinds: Dictionary = {}
    var killed := 0
    for step in 80:
        tank.move(Balance.SIM_STEP)
        tank.fight(crowd, Balance.SIM_STEP)
        _step(crowd)
        killed += crowd.get_combat_deaths(100)
        for shot in tank.shots:
            kinds[shot.kind] = true
        tank.shots.clear()
    _check(kinds.size() == 4,
            "cannon, coax, roof gun and blast all happen (%s)" % kinds)
    _check(killed == 30 - crowd.get_group_size(100) and killed > 10,
            "tank kills are counted (%d)" % killed)
    _check(absf(angle_difference(tank.turret_yaw, PI * 0.5)) < 0.7,
            "the turret turns to the zombies while the hull stays")
    _check(tank.heading == 0.0, "aiming does not turn the hull")

    _check(not tank.order_fire(Vector3(0, 0, -900)), "too far to fire")
    _check(tank.order_fire(Vector3(0, 0, -150)), "in range of the cannon")
    for step in 200:
        tank.move(Balance.SIM_STEP)
        tank.fight(crowd, Balance.SIM_STEP)
        _step(crowd)
    _check(crowd.get_group_size(101) < 10, "a fire order hits the far group")


func _test_tank_drives() -> void:
    var force := TankForce.new()
    force.setup([
        Tank.new(TankSpec.m1a2(), Vector3(0, 0, -6), 0.0),
        Tank.new(TankSpec.bradley(), Vector3(0, 0, 6), 0.0),
    ])
    force.nav.add_obstacle(Vector3(30, 0, 0), Vector2(4, 30), 0.0, false)
    force.order_move([0, 1], Vector3(60, 0, 0))
    for step in 1200:
        force.move(1.0 / 60.0)
    for tank in force.tanks:
        _check(not tank.is_moving() and tank.position.x > 58.0,
                "%s drives around the wall (%s)"
                % [tank.spec.display_name, tank.position])
    _check(force.tanks[0].position.distance_to(force.tanks[1].position) > 6.0,
            "tanks keep apart")
    # 사방이 막힌 곳으로는 벽 앞까지만 간다.
    for side: float in [-20.0, 20.0]:
        force.nav.add_obstacle(
                Vector3(120 + side, 0, 0), Vector2(4, 44), 0.0, false)
        force.nav.add_obstacle(
                Vector3(120, 0, side), Vector2(44, 4), 0.0, false)
    force.order_move([0], Vector3(120, 0, 0))
    for step in 1200:
        force.move(1.0 / 60.0)
    _check(force.tanks[0].position.x < 100.0,
            "a tank does not drive through a closed fence (%s)"
            % force.tanks[0].position)
    # 달리는 전차는 좀비를 깔아뭉갠다.
    var crowd := CrowdSystem.new()
    crowd.set_formation(100, 0.0, Balance.CROWD_SPACING, true)
    crowd.add_units(Balance.KIND_ZOMBIE, 100, Vector3.ZERO, 1)
    var tank := Tank.new(TankSpec.bradley(), Vector3.ZERO, 0.0)
    tank.speed = 8.0
    tank._crush(crowd)
    _step(crowd)
    _check(crowd.get_group_size(100) == 0, "a moving tank crushes zombies")


func _test_move_order_first() -> void:
    # 쏘던 중에도 이동 명령을 받으면 바로 물러난다.
    var crowd := _duel_crowd(40, 45.0)
    for step in 10:
        _step(crowd)
    var before := crowd.get_group_center(0)
    _check(crowd.get_group_state_count(0, CrowdSystem.SOLDIER_FIRE) > 0,
            "soldiers are in a firefight")
    crowd.set_group_target(0, Vector3(-30, 0, 0))
    for step in 20:
        _step(crowd)
    var moved := before.x - crowd.get_group_center(0).x
    _check(moved > Balance.SOLDIER_SPEED * 1.5,
            "a move order breaks off the firefight (%.1fm)" % moved)
    var shots := 0
    for step in 150:
        _step(crowd)
        shots += crowd.get_combat_shots(0)
    _check(shots > 0, "soldiers fight again after arriving")

    # 좀비 쪽으로 가라고 하면 쏘면서 계속 걷는다.
    crowd = _duel_crowd(5, 60.0)
    crowd.set_group_target(0, Vector3(20, 0, 0))
    shots = 0
    for step in 20:
        _step(crowd)
        shots += crowd.get_combat_shots(0)
    _check(shots > 0 and crowd.get_group_center(0).x
            > Balance.SOLDIER_SPEED * 1.5, "soldiers fire on the move")

    # 갈 수 없는 자리를 찍어도 막힌 뒤에는 싸운다.
    crowd = _duel_crowd(5, 40.0)
    crowd.add_obstacle(Vector3(-20, 0, 0), Vector2(12, 12), 0.0, true)
    crowd.set_group_target(0, Vector3(-20, 0, 0))
    for step in 150:
        _step(crowd)
    _check(crowd.get_group_size(100) == 0,
            "a blocked order does not disarm soldiers")


## 유닛들의 위치. 화면에 보이는 좀비만 셀 수 있어 좀비 조회로 읽는다.
func _worst_overlap(points: PackedVector2Array) -> float:
    var worst := 0.0
    for i in points.size():
        for j in range(i + 1, points.size()):
            worst = maxf(worst, 0.8 - points[i].distance_to(points[j]))
    return worst


func _test_bodies_do_not_overlap() -> void:
    # 병사에게 몰려든 좀비가 서로도, 병사와도, 건물과도 겹치지 않는다.
    var crowd := _duel_crowd(60, 18.0)
    crowd.add_obstacle(Vector3(10, 0, 0), Vector2(4, 4), 0.0, true)
    # 건물 안에서 생긴 좀비도 밖으로 나온다.
    crowd.set_formation(101, 0.0, Balance.CROWD_SPACING, true)
    crowd.add_units(Balance.KIND_ZOMBIE, 101, Vector3(10, 0, 0), 4)
    var worst := 0.0
    var inside := 0
    for step in 80:
        _step(crowd)
        if step < 10:
            continue
        var zombies := crowd.get_zombies_near(Vector3.ZERO, 60.0)
        worst = maxf(worst, _worst_overlap(zombies))
        for at in zombies:
            if absf(at.x - 10.0) < 2.3 and absf(at.y) < 2.3:
                inside += 1
    _check(worst < 0.15, "zombies do not overlap (%.2fm)" % worst)
    _check(inside == 0, "nobody stands inside a building (%d)" % inside)


func _test_pushed_sleepers_settle() -> void:
    # 자는 무리를 뚫고 지나가면, 줄줄이 밀린 좀비도 겹친 채로 남지 않는다.
    var crowd := CrowdSystem.new()
    crowd.set_formation(100, 0.0, 0.95, false)
    crowd.add_units(Balance.KIND_ZOMBIE, 100, Vector3.ZERO, 256)
    for step in 360:
        crowd.update(1.0 / 60.0)
    crowd.set_formation(101, 3.0, 1.0, false)
    crowd.add_units(Balance.KIND_ZOMBIE, 101, Vector3(-16, 0, 0), 25)
    crowd.set_group_target(101, Vector3(20, 0, 0))
    for step in 1200:
        crowd.update(1.0 / 60.0)
    var worst := _worst_overlap(crowd.get_zombies_near(Vector3.ZERO, 60.0))
    _check(worst < 0.15, "pushed sleepers do not stay overlapped (%.2fm)"
            % worst)


func _test_sleepers_yield_to_bodies() -> void:
    # 자는 좀비도 다가온 전차와 새로 생긴 벽에는 밀려난다.
    var crowd := CrowdSystem.new()
    crowd.set_formation(100, 0.0, 1.2, false)
    crowd.add_units(Balance.KIND_ZOMBIE, 100, Vector3.ZERO, 100)
    for step in 360:
        crowd.update(1.0 / 60.0)
    var inside := 0
    for step in 300:
        var x := -20.0 + step * 0.1
        crowd.set_bodies([x, 0.0, PI * 0.5, 3.8, 7.7])
        crowd.update(1.0 / 60.0)
        for at in crowd.get_zombies_near(Vector3(x, 0, 0), 6.0):
            if absf(at.x - x) < 3.6 and absf(at.y) < 1.6:
                inside += 1
    _check(inside == 0, "a tank pushes sleeping zombies (%d)" % inside)
    crowd.set_bodies([])
    for step in 420:
        crowd.update(1.0 / 60.0)
    crowd.add_obstacle(Vector3(0, 0, 4), Vector2(5, 3), 0.0, false)
    crowd.update(1.0 / 60.0)
    inside = 0
    for at in crowd.get_zombies_near(Vector3(0, 0, 4), 4.0):
        if absf(at.x) < 2.3 and absf(at.y - 4.0) < 1.3:
            inside += 1
    _check(inside == 0, "a new wall pushes sleeping zombies (%d)" % inside)


func _test_profiler() -> void:
    var crowd := CrowdSystem.new()
    crowd.set_formation(100, 3.0, 1.0, true)
    crowd.add_units(Balance.KIND_ZOMBIE, 100, Vector3.ZERO, 200)
    crowd.set_group_target(100, Vector3(30, 0, 0))
    crowd.update(1.0 / 60.0)
    _check(crowd.take_profile()["steps"] == 0,
            "the profiler is off until asked")
    crowd.set_profiling(true)
    for i in 10:
        crowd.update(1.0 / 60.0)
    var profile := crowd.take_profile()
    _check(profile["steps"] == 10 and profile["active"] == 2000,
            "the profiler counts steps and active units")
    _check(profile["move"] > 0.0 and profile["pairs"] > 0.0,
            "the profiler times each part")
    _check(crowd.take_profile()["steps"] == 0,
            "taking a profile starts a new one")


func _test_detour_around_tank() -> void:
    # 전차가 길을 막으면 뚫지 않고 돌아간다.
    var crowd := CrowdSystem.new()
    crowd.set_bodies([10.0, 0.0, 0.0, 3.8, 7.7])
    crowd.add_post(Vector3(20, 0, 0), 0.6)
    crowd.set_formation(0, Balance.SOLDIER_SPEED, Balance.SQUAD_SPACING, false)
    crowd.add_units(Balance.KIND_INFANTRY, 0, Vector3.ZERO, 1)
    crowd.set_group_target(0, Vector3(24, 0, 0))
    var inside := 0
    for step in 300:
        crowd.update(1.0 / 60.0 * 3.0)
        var at := crowd.get_group_center(0)
        var gap := Vector2(maxf(0.0, absf(at.x - 10.0) - 1.9),
                maxf(0.0, absf(at.z) - 3.85))
        if gap.length() < 0.38:
            inside += 1
    _check(inside == 0, "a soldier never enters a tank (%d)" % inside)
    _check(crowd.get_group_center(0).distance_to(Vector3(24, 0, 0)) < 0.5,
            "the soldier walks around the tank (%s)"
            % crowd.get_group_center(0))


func _test_tank_hull_stays_out() -> void:
    var force := TankForce.new()
    force.setup([
        Tank.new(TankSpec.m1a2(), Vector3(0, 0, 0), 0.0),
        Tank.new(TankSpec.bradley(), Vector3(2, 0, 1), 0.0),
    ])
    var wall := Vector2(20, 4) + Vector2.ONE * TankForce.CLEARANCE * 2.0
    force.nav.add_obstacle(Vector3(0, 0, 20), wall, 0.0, false)
    force.tanks[0].manual = true
    force.tanks[0].throttle = 1.0
    for step in 300:
        force.move(1.0 / 60.0)
    var tank := force.tanks[0]
    var nose := (tank.position.z + tank.spec.hull_shift
            + tank.spec.hull_length * 0.5)
    _check(nose < 18.2 and nose > 15.0,
            "the hull stops at the wall face (%.1f)" % nose)
    _check(absf(force.tanks[1].position.x - tank.position.x) > 3.5
            or absf(force.tanks[1].position.z - tank.position.z) > 7.0,
            "two tanks do not share a place")


func _test_vision() -> void:
    var crowd := _duel_crowd(5, 40.0)
    _check(crowd.is_seen(Vector3(300, 0, 0)), "no fog before the first look")
    crowd.update_vision(PackedVector3Array())
    _check(crowd.is_seen(Vector3(40, 0, 0)), "soldiers see nearby ground")
    _check(not crowd.is_seen(Vector3(300, 0, 0)), "far ground is dark")
    var seen := 0
    for cell in crowd.get_zombie_density():
        seen += int(cell.y)
    _check(seen == 5, "seen zombies are on the map (%d)" % seen)
    crowd.update_vision(PackedVector3Array([Vector3(300, 50, 0)]))
    _check(crowd.is_seen(Vector3(300, 0, 0)), "a spotter lights up the map")


func _step_hordes(world: Dictionary, hordes: HordeForce, seconds: float,
        tanks: Array[Tank]) -> void:
    var battle := BattleRules.new()
    for step in int(seconds / Balance.SIM_STEP):
        world.crowd.update(Balance.SIM_STEP)
        battle.step(world.state, world.zones, world.squads, world.crowd,
                Balance.SIM_STEP)
        hordes.step(world.state, world.zones, world.squads, tanks,
                world.crowd, Balance.SIM_STEP)


## 좀비를 모두 지우고 1번 구역만 통제한 도시
func _quiet_city() -> Dictionary:
    var world := _world()
    for zone in world.zones:
        world.crowd.remove_units(
                Balance.ZOMBIE_GROUP_BASE + zone.id, zone.zombies)
    world.zones[1].zombies = 0
    return world


func _test_raid_takes_empty_zone() -> void:
    var world := _quiet_city()
    var zone: Zone = world.zones[1]
    var hordes := HordeForce.new()
    var no_tanks: Array[Tank] = []
    _step_hordes(world, hordes, 1.0, no_tanks)
    _check(zone.controlled, "the emptied zone is held")
    _check(world.crowd.get_group_size(
            Balance.SURVIVOR_GROUP_BASE + 1) == zone.survivors,
            "survivors gather for pickup")
    hordes.warning = Raid.new(290, 1, Vector3(190, 0, -170), 30)
    hordes.launch(world.zones, world.crowd)
    _step_hordes(world, hordes, 75.0, no_tanks)
    _check(not zone.controlled, "a raid retakes an undefended zone")
    _check(zone.zombies >= 30, "the raid becomes the garrison (%d)"
            % zone.zombies)
    _check(zone.survivors == 0 and world.state.survivors_lost >= 40,
            "survivors left behind are lost")


func _test_fallen_rise() -> void:
    var world := _quiet_city()
    var hordes := HordeForce.new()
    var before: int = world.crowd.get_unit_count()
    world.state.fallen.append(Vector3(500, 0, 150))
    hordes._raise_fallen(world.state, world.crowd, 0.1)
    _check(world.crowd.get_unit_count() == before, "the dead rise later")
    hordes._raise_fallen(world.state, world.crowd, HordeForce.RISE_TIME)
    _check(world.crowd.get_unit_count() == before + 1,
            "a fallen soldier rises as a zombie")
    _check(world.crowd.get_zombies_near(Vector3(500, 0, 150), 5.0).size()
            == 1, "it rises where the soldier fell")


func _test_supply() -> void:
    var zones := Scenario.create_zones(
            Scenario.plan_map(Scenario.DEFAULT_SEED))
    var supply := Supply.new()
    var ammo := supply.ammo
    supply.step(zones, Supply.PERIOD)
    _check(supply.ammo == ammo + Supply.BASE_INCOME.x, "the base is supplied")
    zones[2].controlled = true
    _check(supply.income_of(zones) == Supply.BASE_INCOME + zones[2].income,
            "a held zone adds supply")
    supply.use_ammo(999999)
    _check(supply.ammo == 0, "ammunition never goes below zero")
    _check(not supply.can_pay(supply.shells + 1, 0), "shells are finite")


func _run_support(world: Dictionary, support: FireSupport,
        seconds: float) -> void:
    for step in int(seconds / Balance.SIM_STEP):
        world.crowd.update(Balance.SIM_STEP)
        support.move(Balance.SIM_STEP)
        support.step(world.state, world.crowd, Balance.SIM_STEP)
        world.crowd.update_combat(Balance.SIM_STEP, true)


func _test_fire_support() -> void:
    var world := _world()
    var support := FireSupport.new()
    support.setup(world.squads)
    var supply: Supply = world.state.supply
    var shells := supply.shells
    var target: Vector3 = world.zones[1].center()
    var before: int = world.crowd.get_group_size(101)
    _check(support.request(FireSupport.Kind.ARTILLERY, target, supply,
            world.zones, world.crowd).is_empty(), "artillery accepts")
    _check(supply.shells == shells - 6, "artillery costs shells")
    _check(not support.blocker(
            FireSupport.Kind.ARTILLERY, supply).is_empty(),
            "the battery reloads")
    _check(support.request(FireSupport.Kind.GUNSHIP, target, supply,
            world.zones, world.crowd).is_empty(), "the gunship accepts")
    _run_support(world, support, 12.0)
    var shelled: int = before - world.crowd.get_group_size(101)
    _check(shelled > 20, "artillery kills a crowd (%d)" % shelled)
    world.crowd.add_units(Balance.KIND_ZOMBIE, 101, target, 80)
    var gathered: int = world.crowd.get_group_size(101)
    _run_support(world, support, 60.0)
    _check(world.crowd.get_group_size(101) < gathered - 20,
            "the gunship kills too (%d left)"
            % world.crowd.get_group_size(101))
    _check(support.gunships[0].is_ready(), "the gunship returns home")

    var drop := Vector3(100, 0, 60)
    _check(support.request(FireSupport.Kind.AIRLIFT, drop, supply,
            world.zones, world.crowd).is_empty(), "the airlift accepts")
    _run_support(world, support, 60.0)
    var landed := 0
    for squad in world.squads:
        if squad.id >= 80 and squad.soldiers > 0:
            landed += 1
            _check(world.crowd.get_group_center(squad.id).distance_to(drop)
                    < 8.0, "reserve %d lands at the drop point" % squad.id)
    _check(landed == Scenario.RESERVE_TEAM_SIZE, "eight reserves land")
    _check(support.transports[0].is_ready() and support.reserve_count() == 8,
            "one reserve team is left")


func _test_evacuation() -> void:
    var world := _quiet_city()
    var hordes := HordeForce.new()
    var no_tanks: Array[Tank] = []
    _step_hordes(world, hordes, 1.0, no_tanks)
    var support := FireSupport.new()
    support.setup(world.squads)
    var zone: Zone = world.zones[1]
    var supply: Supply = world.state.supply
    var waiting := zone.survivors
    _check(not support.request(FireSupport.Kind.EVAC,
            Vector3(-300, 0, 0), supply, world.zones,
            world.crowd).is_empty(), "no pickup outside the zones")
    _check(support.request(FireSupport.Kind.EVAC, zone.center(), supply,
            world.zones, world.crowd).is_empty(), "the evacuation accepts")
    _run_support(world, support, 60.0)
    _check(world.state.survivors_saved == Helicopter.SEATS,
            "a full load is saved (%d)" % world.state.survivors_saved)
    _check(zone.survivors == waiting - Helicopter.SEATS
            and world.crowd.get_group_size(
                    Balance.SURVIVOR_GROUP_BASE + 1) == zone.survivors,
            "the rest keep waiting")
    # 착륙지에 좀비가 있으면 태우지 못하고 돌아온다.
    supply.fuel = 100
    support.transports[0].rest = 0.0
    world.crowd.set_formation(400, 0.0, Balance.CROWD_SPACING, true)
    world.crowd.add_units(Balance.KIND_ZOMBIE, 400, zone.pickup(), 3)
    support.request(FireSupport.Kind.EVAC, zone.center(), supply,
            world.zones, world.crowd)
    _run_support(world, support, 80.0)
    _check(world.state.survivors_saved == Helicopter.SEATS
            and support.transports[0].is_ready(),
            "a hot landing zone turns the helicopter back")
    # 통제하지 못한 구역도 착륙지만 비어 있으면 숨은 생존자를 태운다.
    var lost: Zone = world.zones[2]
    var hiding := lost.survivors
    support.transports[0].rest = 0.0
    supply.fuel = 100
    _check(not lost.controlled and support.request(FireSupport.Kind.EVAC,
            lost.center(), supply, world.zones, world.crowd).is_empty(),
            "a lost zone can be evacuated")
    _run_support(world, support, 80.0)
    _check(lost.survivors == maxi(0, hiding - Helicopter.SEATS)
            and support.transports[0].is_ready(),
            "hidden survivors board too (%d of %d left)"
            % [lost.survivors, hiding])


func _test_walks_past_post() -> void:
    # 나무 한가운데로 곧장 걸어가도 걸리지 않고 돌아 지나가야 한다.
    var crowd := CrowdSystem.new()
    for i in 5:
        crowd.set_formation(i, 3.0, Balance.CROWD_SPACING, false)
        crowd.add_units(Balance.KIND_ZOMBIE, i, Vector3(0, 0, i * 20.0), 1)
        crowd.add_post(Vector3(8, 0, i * 20.0 + (i - 2) * 0.02), 1.0)
        crowd.set_group_target(i, Vector3(16, 0, i * 20.0))
    for step in 100:
        crowd.update(Balance.SIM_STEP)
    for i in 5:
        _check(crowd.get_group_center(i).x > 15.0,
                "a walker gets past a tree (%.1f)"
                % crowd.get_group_center(i).x)


func _test_recruits() -> void:
    var world := _world()
    var support := FireSupport.new()
    support.setup(world.squads)
    var before := support.reserve_count()
    world.state.survivors_saved = FireSupport.SURVIVORS_PER_RECRUIT * 2
    support.step(world.state, world.crowd, Balance.SIM_STEP)
    _check(support.reserve_count() == before, "nobody joins a full force")
    for squad_id in 3:
        world.squads[squad_id].soldiers = 0
    support.step(world.state, world.crowd, Balance.SIM_STEP)
    support.step(world.state, world.crowd, Balance.SIM_STEP)
    _check(support.reserve_count() == before + 2,
            "survivors replace the fallen once each")


func _test_map_generator() -> void:
    # 어떤 번호로 만들어도 길이 뚫려 있고 구조 지점이 비어 있어야 한다.
    _check(CrowdSystem.MAP_ORIGIN_X < Scenario.AREA.position.x
            and CrowdSystem.MAP_ORIGIN_Z < Scenario.AREA.position.y
            and CrowdSystem.MAP_ORIGIN_X + CrowdSystem.MAP_SIZE_X
                    > Scenario.AREA.end.x
            and CrowdSystem.MAP_ORIGIN_Z + CrowdSystem.MAP_SIZE_Z
                    > Scenario.AREA.end.y,
            "the native grids cover the whole area")
    var library := AssetLibrary.new()
    var first: PackedFloat32Array = []
    var marks: Dictionary = {}
    var strays: PackedVector3Array = []
    for map_seed: int in [Scenario.DEFAULT_SEED, 7, 2026]:
        var map := Scenario.plan_map(map_seed)
        var zones := Scenario.create_zones(map)
        Scenario.fill_map(map, zones, library)
        _check_streets(map)
        for plan in map.zone_plans:
            var landmark: String = plan.rule("landmark")
            _check(landmark.is_empty()
                    or not map.placements(landmark).is_empty(),
                    "seed %d has %s" % [map_seed, landmark])
        _check_zones(map, zones, library)
        var oaks := map.placements("nature/live_oak")
        _check(oaks != first, "another seed makes another map")
        first = oaks
        marks = map.marks
        strays = map.strays
    var again := Scenario.plan_map(2026)
    Scenario.fill_map(again, Scenario.create_zones(again), library)
    _check(first == again.placements("nature/live_oak")
            and marks == again.marks and strays == again.strays,
            "the same seed makes the same map")


func _test_zone_planner() -> void:
    # 씨앗마다 구역의 자리와 구성은 달라도 규칙은 지켜야 한다.
    var layouts: Dictionary = {}
    for map_seed in range(1, 41):
        var map := Scenario.plan_map(map_seed)
        var zones := Scenario.create_zones(map)
        var zombies := 0
        var survivors := 0
        var names: Dictionary = {}
        var kinds: Dictionary = {}
        for zone in zones:
            zombies += zone.zombies
            survivors += zone.survivors
            names[zone.display_name] = true
        for plan in map.zone_plans:
            kinds[plan.kind] = true
        var label := "seed %d" % map_seed
        _check(ZonePlanner.is_sound(map), label + " gives every zone a block")
        _check(zones.size() == ZoneRules.COUNT + 1
                and names.size() == zones.size(),
                label + " names every zone differently")
        _check(zombies == map.region.zombie_count()
                and survivors == ZoneRules.TOTAL_SURVIVORS,
                label + " hands out all zombies and survivors")
        _check(kinds.has(&"downtown") and kinds.has_all(ZoneRules.ESSENTIAL)
                and map.zone_plans[0].kind == ZoneRules.GATE_KIND,
                label + " has the essential zones")
        _check(zones[1].center().distance_to(zones[0].center()) < 300.0,
                label + " starts near the gate")
        layouts[zones[2].center()] = true
    _check(layouts.size() > 35, "seeds make different layouts (%d)"
            % layouts.size())
    var again: Array[Zone] = []
    for i in 2:
        var zones := Scenario.create_zones(Scenario.plan_map(5))
        for j in again.size():
            _check(again[j].rect == zones[j].rect
                    and again[j].zombies == zones[j].zombies
                    and again[j].income == zones[j].income,
                    "the same seed makes the same zones")
        again = zones


func _check_streets(map: CityMap) -> void:
    # Killeen의 실측: 교차로의 74%가 삼거리, 길 끝의 18%가 막다른 길
    var stats := map.core.get_road_stats()
    var three_way := float(stats.y) / (stats.y + stats.z)
    var dead_end := float(stats.x) / (stats.x + stats.y + stats.z)
    _check(three_way > 0.6 and three_way < 0.88 and dead_end > 0.08
            and dead_end < 0.28,
            "the streets look Texan (%.2f three-way, %.2f dead ends)"
            % [three_way, dead_end])


func _check_zones(
        map: CityMap, zones: Array[Zone], library: AssetLibrary
) -> void:
    var world := WorldView.new()
    var scene := Node3D.new()
    scene.name = "Map"
    world.add_child(scene)
    root.add_child(world)
    world.build(zones, library, map)
    var crowd := CrowdSystem.new()
    world.register_obstacles(crowd, library)
    _check(crowd.get_obstacle_count() > 6000, "the map is dense (%d)"
            % crowd.get_obstacle_count())
    for zone in zones:
        if zone.id == Scenario.BASE_ZONE:
            continue
        _check(minf(zone.rect.size.x, zone.rect.size.y) > 90.0,
                "%s is large enough" % zone.display_name)
        var pickup := zone.pickup()
        _check(not crowd.is_nav_blocked(pickup),
                "%s has a landing spot" % zone.display_name)
        var last := Vector3(80, 0, 0)
        var blocked := 0
        var samples := 0
        for point in crowd.find_path(last, pickup):
            samples += 20
            for step in 20:
                if crowd.is_nav_blocked(last.lerp(point, step / 20.0)):
                    blocked += 1
            last = point
        _check(last.distance_to(pickup) < 1.0 and blocked * 20 < samples,
                "%s can be reached on foot (%d of %d)" % [
                    zone.display_name, blocked, samples])
    world.free()


func _test_direct_control() -> void:
    var force := TankForce.new()
    force.setup([Tank.new(TankSpec.m1a2(), Vector3.ZERO, 0.0)])
    force.nav.add_obstacle(Vector3(0, 0, 40), Vector2(60, 4), 0.0, false)
    var tank := force.tanks[0]
    tank.manual = true
    tank.throttle = 1.0
    for step in 600:
        force.move(1.0 / 60.0)
    _check(tank.position.z > 25.0 and tank.position.z < 40.0,
            "a hand-driven tank stops at the wall (%s)" % tank.position)
    var crowd := CrowdSystem.new()
    tank.manual_aim = Vector3(0, 0, -60)
    var fired := false
    for step in 100:
        tank.throttle = 0.0
        force.move(Balance.SIM_STEP)
        force.fight(crowd, Balance.SIM_STEP)
        fired = fired or tank.reload > 0.0
    _check(not fired, "the cannon waits for the trigger")
    tank.trigger = true
    force.fight(crowd, Balance.SIM_STEP)
    _check(tank.reload > 0.0, "the trigger fires the cannon")


func _test_survivors_bitten() -> void:
    var world := _quiet_city()
    var hordes := HordeForce.new()
    var no_tanks: Array[Tank] = []
    _step_hordes(world, hordes, 1.0, no_tanks)
    var zone: Zone = world.zones[1]
    var waiting := zone.survivors
    world.crowd.set_formation(400, 0.0, Balance.CROWD_SPACING, true)
    world.crowd.add_units(Balance.KIND_ZOMBIE, 400,
            zone.pickup() + Vector3(0.0, 0.0, -14.0), 6)
    _step_hordes(world, hordes, 20.0, no_tanks)
    var group := Balance.SURVIVOR_GROUP_BASE + zone.id
    _check(zone.survivors < waiting, "zombies bite waiting survivors")
    _check(world.crowd.get_group_size(group) == zone.survivors,
            "the zone counts the bitten")
    _check(world.state.survivors_lost == waiting - zone.survivors,
            "the bitten are lost (%d)" % world.state.survivors_lost)
    _check(world.crowd.get_zombies_near(zone.pickup(), 60.0).size() > 6,
            "bitten survivors rise as zombies")


func _test_death_events() -> void:
    var crowd := CrowdSystem.new()
    crowd.set_formation(100, 0.0, Balance.CROWD_SPACING, true)
    crowd.add_units(Balance.KIND_ZOMBIE, 100, Vector3(5, 0, 5), 1)
    var at := crowd.get_group_center(100)
    crowd.add_strike(Vector3.ZERO, at, Tank.CRUSH_RADIUS,
            Tank.CRUSH_DAMAGE, false)
    crowd.update_combat(Balance.SIM_STEP, true)
    var events := crowd.get_death_events()
    _check(events.size() == CrowdSystem.DEATH_EVENT_FIELDS,
            "one death, one event")
    _check(Vector3(events[0], 0.0, events[1]).distance_to(at) < 0.1
            and int(events[3]) == Balance.KIND_ZOMBIE,
            "the event says who died and where")
    _check(events[4] > CorpseView.CRUSH_OVERKILL, "a tank crushes")

    var corpses := CorpseView.new()
    root.add_child(corpses)
    corpses.setup(AssetLibrary.new())
    for i in CorpseView.MAX_CORPSES + 3:
        corpses.add_deaths(events)
    _check(corpses.count() == CorpseView.MAX_CORPSES,
            "the oldest corpses make room")
    _check(corpses.height_at(at) == CorpseView.MAX_CORPSES,
            "corpses pile up where zombies die")
    corpses.free()


func _build(world: Dictionary, sites: Construction, structure: Structure,
        tanks: Array[Tank], seconds: float) -> void:
    for step in int(seconds / Balance.SIM_STEP):
        sites.step(world.state, world.squads, tanks, Balance.SIM_STEP)


func _test_construction() -> void:
    var world := _quiet_city()
    var sites := Construction.new()
    var supply: Supply = world.state.supply
    supply.materials = 1000
    var spot := Vector3(95, 0, 0)
    world.crowd.add_obstacle(Vector3(95, 0, 60), Vector2(4, 4), 0.0, true)
    _check(not sites.begin(Structure.Kind.FOB, Vector3(95, 0, 60), supply,
            world.zones, world.crowd).is_empty(), "rubble blocks a site")
    _check(not sites.begin(Structure.Kind.FOB, world.zones[2].center(),
            supply, world.zones, world.crowd).is_empty(),
            "nobody builds in a lost zone")
    _check(supply.materials == 1000, "a refused site costs nothing")
    _check(sites.begin(Structure.Kind.FOB, spot, supply, world.zones,
            world.crowd).is_empty(), "open ground takes a FOB")
    _check(supply.materials == 1000 - Structure.COSTS[Structure.Kind.FOB],
            "the FOB costs materials")
    _check(not sites.begin(Structure.Kind.HELIPAD, spot, supply,
            world.zones, world.crowd).is_empty(), "sites do not overlap")
    var fob := sites.structures[0]
    var excavator := Tank.new(TankSpec.excavator(),
            Vector3(300, 0, 300), 0.0)
    var parked := Tank.new(TankSpec.excavator(),
            spot + Vector3(9, 0, -9), 0.0)
    sites.clear_vehicles(fob, [excavator, parked])
    _check(parked.position == fob.gate()
            and excavator.position.x == 300.0, "no vehicle is walled in")
    _build(world, sites, fob, [excavator], 5.0)
    _check(fob.progress == 0.0, "nothing is built without a crew")
    excavator.position = fob.gate()
    _build(world, sites, fob, [excavator], 10.0)
    var alone := fob.progress
    _check(alone > 0.0 and excavator.working, "the excavator builds")
    for squad in world.squads:
        if squad.kind == Balance.KIND_ENGINEER:
            squad.position = fob.gate()
    _build(world, sites, fob, [excavator], 10.0)
    _check(fob.progress > alone * 2.5, "engineers speed it up")
    _build(world, sites, fob, [excavator], 60.0)
    _check(sites.has_done(Structure.Kind.FOB), "the FOB is finished")


func _finished(kind: Structure.Kind, at: Vector3) -> Structure:
    var structure := Structure.new(kind, at)
    structure.progress = 1.0
    return structure


func _test_production() -> void:
    var world := _quiet_city()
    var sites := Construction.new()
    var production := Production.new()
    var supply: Supply = world.state.supply
    supply.materials = 1000
    _check(not production.blocker(Production.Kind.TANK, supply, sites,
            world.squads, 3).is_empty(), "a tank needs a factory")
    sites.structures.append(_finished(
            Structure.Kind.TANK_FACTORY, Vector3(95, 0, 0)))
    sites.structures.append(_finished(
            Structure.Kind.TRAINING_CAMP, Vector3(95, 0, 40)))
    _check(not production.blocker(Production.Kind.TANK, supply, sites,
            world.squads, Production.MAX_VEHICLES).is_empty(),
            "the vehicle park has a limit")
    _check(production.blocker(Production.Kind.TANK, supply, sites,
            world.squads, 3).is_empty(), "the factory takes an order")
    var built: Array[Tank] = []
    production.vehicle_built.connect(func(tank: Tank) -> void:
        built.append(tank))
    production.order(Production.Kind.TANK, supply)
    _check(not production.blocker(Production.Kind.RECRUITS, supply, sites,
            world.squads, 3).is_empty(), "a full force needs no recruits")
    for squad_id in 3:
        world.crowd.remove_units(squad_id, 1)
        world.squads[squad_id].soldiers = 0
    production.order(Production.Kind.RECRUITS, supply)
    for step in 500:
        production.step(world.state, sites, world.squads, world.crowd,
                Balance.SIM_STEP)
    _check(built.size() == 1 and built[0].spec.armed, "one tank rolls out")
    _check(world.squads[0].soldiers == 1
            and world.crowd.get_group_size(0) == 1
            and world.squads[0].rank() == Veterancy.REGULAR,
            "recruits fill the gaps as regulars")


func _test_shelter_capacity() -> void:
    # 200명이 오면 100명만 들어가고 나머지는 버림받는다.
    var world := _quiet_city()
    var hordes := HordeForce.new()
    var no_tanks: Array[Tank] = []
    var zone: Zone = world.zones[1]
    zone.survivors = 200
    _step_hordes(world, hordes, 1.0, no_tanks)
    var sites := Construction.new()
    var shelter := _finished(Structure.Kind.SHELTER,
            zone.pickup() + Vector3(0, 0, -40))
    sites.structures.append(shelter)
    var rules := ShelterRules.new()
    for step in 900:
        world.crowd.update(Balance.SIM_STEP)
        rules.step(world.state, world.zones, sites, world.crowd,
                Balance.SIM_STEP)
    _check(shelter.occupants == Structure.SHELTER_CAPACITY,
            "the shelter fills up (%d)" % shelter.occupants)
    _check(world.state.survivors_abandoned == 100 and zone.survivors == 0,
            "the rest are abandoned (%d)" % world.state.survivors_abandoned)
    _check(world.crowd.get_group_size(
            Balance.ABANDONED_GROUP_BASE + 1) == 100,
            "they are left outside the door")


func _test_forward_helipad() -> void:
    var world := _quiet_city()
    var support := FireSupport.new()
    support.setup(world.squads)
    var target := Vector3(900, 0, 0)
    support.pads.append(target + Vector3(0, 0, 80))
    support.request(FireSupport.Kind.GUNSHIP, target, world.state.supply,
            world.zones, world.crowd)
    _run_support(world, support, 70.0)
    _check(support.gunships[0].is_ready() and support.gunships[0].position
            .distance_to(support.pads[2]) < Helicopter.ARRIVE_RADIUS + 1.0,
            "the gunship lands on the forward pad (%s)"
            % support.gunships[0].position)


func _test_veterancy() -> void:
    _check(Veterancy.rank_of(0.0) == 0
            and Veterancy.rank_of(15.0) == Veterancy.VETERAN
            and Veterancy.rank_of(999.0) == Veterancy.NAMES.size() - 1,
            "experience sets the rank")
    var world := _quiet_city()
    var battle := BattleRules.new()
    # 총으로 잡은 좀비만 그 병사의 경험이 된다.
    var squad: Squad = world.squads[0]
    world.crowd.set_formation(400, 0.0, Balance.CROWD_SPACING, true)
    world.crowd.add_units(Balance.KIND_ZOMBIE, 400,
            squad.position + Vector3(45, 0, 0), 12)
    for step in 300:
        world.crowd.update(Balance.SIM_STEP)
        battle.step(world.state, world.zones, world.squads, world.crowd,
                Balance.SIM_STEP)
    var learned := 0.0
    for member: Squad in world.squads:
        if member.deployed:
            learned += member.experience
    _check(is_equal_approx(learned, 12.0),
            "twelve kills give twelve experience (%.1f)" % learned)


func _test_pilot_gunship() -> void:
    var world := _quiet_city()
    var support := FireSupport.new()
    support.setup(world.squads)
    var supply: Supply = world.state.supply
    var fuel := supply.fuel
    _check(support.take_gunship(
            support.gunships[0], supply).is_empty(), "the pilot takes off")
    var heli := support.gunships[0]
    var start := heli.position
    heli.throttle = 1.0
    _run_support(world, support, 12.0)
    _check(heli.position.distance_to(start) > 100.0, "it flies where told")
    _check(supply.fuel < fuel - 20, "flying burns fuel")
    world.crowd.set_formation(400, 0.0, Balance.CROWD_SPACING, true)
    var ahead := Vector3(sin(heli.heading), 0, cos(heli.heading))
    heli.throttle = 0.0
    _run_support(world, support, 4.0)
    var prey := heli.position + ahead * 50.0
    world.crowd.add_units(Balance.KIND_ZOMBIE, 400, prey, 10)
    heli.manual_aim = Vector3(prey.x, 0.0, prey.z)
    _run_support(world, support, 2.0)
    _check(world.crowd.get_group_size(400) == 10, "it holds fire")
    heli.trigger = true
    heli.rocket_trigger = true
    _run_support(world, support, 6.0)
    _check(world.crowd.get_group_size(400) < 5, "guns and rockets kill (%d)"
            % world.crowd.get_group_size(400))
    supply.fuel = 0
    _run_support(world, support, 40.0)
    _check(not heli.manual and heli.is_ready(),
            "an empty tank sends it home")


func _test_gunship_patrol() -> void:
    # 명령한 곳으로 날아가며 스스로 쏘고, 탄이 떨어지면 돌아와 채운다.
    var world := _quiet_city()
    var support := FireSupport.new()
    support.setup(world.squads)
    var supply: Supply = world.state.supply
    var heli := support.gunships[0]
    var goal := Vector3(600, 0, 0)
    world.crowd.set_formation(400, 0.0, Balance.CROWD_SPACING, true)
    world.crowd.add_units(Balance.KIND_ZOMBIE, 400, Vector3(300, 0, 0), 60)
    var fuel := supply.fuel
    _check(support.order_move(heli, goal, supply).is_empty(), "it takes off")
    _check(supply.fuel == fuel - 20, "taking off costs fuel")
    var fired_on_the_way := false
    for i in 25:
        _run_support(world, support, 1.0)
        if heli.speed > 20.0 and heli.gun_belt.share() < 1.0:
            fired_on_the_way = true
    _check(fired_on_the_way, "it fires while it flies")
    _check(heli.rockets.share() < 1.0, "it fires rockets at a pack")
    _check(world.crowd.get_group_size(400) < 45, "it kills on the way (%d)"
            % world.crowd.get_group_size(400))
    _check(Vector2(heli.position.x - goal.x, heli.position.z).length() < 12.0,
            "it holds over the ordered point (%s)" % heli.position)
    var spent := supply.fuel
    _check(support.order_move(heli, Vector3(500, 0, 60), supply).is_empty()
            and supply.fuel == spent, "a new order in the air is free")
    heli.gun_belt.left = 0
    heli.rockets.left = 0
    _run_support(world, support, 60.0)
    _check(heli.is_ready() and heli.gun_belt.share() > 0.5,
            "an empty gunship comes home and rearms")


func _test_more_helicopters() -> void:
    var world := _quiet_city()
    var support := FireSupport.new()
    support.setup(world.squads)
    var sites := Construction.new()
    var production := Production.new()
    var supply: Supply = world.state.supply
    supply.materials = 1000
    var kind := Production.Kind.TRANSPORT
    _check(not production.blocker(kind, supply, sites, world.squads, 0,
            support.open_pads()).is_empty(), "a helicopter needs a helipad")
    var pad := _finished(Structure.Kind.HELIPAD, Vector3(95, 0, 60))
    sites.structures.append(pad)
    support.pads.append(pad.position)
    _check(production.blocker(kind, supply, sites, world.squads, 0,
            support.open_pads()).is_empty(), "the pad takes an order")
    production.heli_built.connect(func(attack: bool) -> void:
        support.add_heli(attack))
    production.order(kind, supply)
    _check(not production.blocker(Production.Kind.GUNSHIP, supply, sites,
            world.squads, 0, support.open_pads()).is_empty(),
            "one pad holds one helicopter")
    for step in 300:
        production.step(world.state, sites, world.squads, world.crowd,
                Balance.SIM_STEP)
    _check(support.transports.size() == 2 and support.open_pads() == 0
            and support.transports[1].position == pad.position,
            "the second transport waits on the new pad")
    for zone_id: int in [2, 3]:
        _check(support.request(FireSupport.Kind.EVAC,
                world.zones[zone_id].center(), supply, world.zones,
                world.crowd).is_empty(), "both transports fly at once")
    _check(not support.request(FireSupport.Kind.EVAC,
            world.zones[4].center(), supply, world.zones,
            world.crowd).is_empty(), "there is no third one")


func _test_expedition_camp() -> void:
    # 원정지에는 포트 브래넌 기지가 없고, FOB의 자리와 병력의 자리가 비어 있다.
    var library := AssetLibrary.new()
    var plot := Structure.footprint_at(
            Structure.Kind.FOB, Scenario.CAMP_FOB)
    for id: StringName in Region.ORDER:
        var region := Region.new(id)
        _check(region.is_home == (id == Region.ALPINE),
                "Fort Brennan stands in Alpine only")
    _check(Scenario.BASE_RECT.encloses(plot), "the FOB fits the camp")
    for part: Array in Scenario.CAMP:
        var size := library.model_mesh(part[0]).get_aabb().size
        var reach := maxf(size.x, size.z) * 0.5
        var at := Vector2(part[1], part[2])
        _check(not plot.grow(reach).has_point(at),
                "%s is clear of the FOB" % part[0])
        for i in Scenario.INFANTRY_COUNT + Scenario.ENGINEER_COUNT:
            var spot := Scenario.squad_start(i)
            _check(at.distance_to(Vector2(spot.x, spot.z)) > reach,
                    "%s is clear of soldier %d" % [part[0], i])
        for pad: Vector3 in [Scenario.GUNSHIP_PAD, Scenario.TRANSPORT_PAD]:
            _check(at.distance_to(Vector2(pad.x, pad.z)) > reach + 9.5,
                    "%s is clear of the pads" % part[0])


func _zombie_crowd(kind: int, at: Vector3, count: int) -> CrowdSystem:
    var crowd := CrowdSystem.new()
    crowd.set_formation(100, 0.0, Balance.CROWD_SPACING, true)
    crowd.add_units(Balance.KIND_ZOMBIE, 100, at, count)
    if kind != Balance.KIND_ZOMBIE:
        crowd.mutate_units(100, kind, count)
    return crowd


func _test_mutants() -> void:
    var crowd := _zombie_crowd(Balance.KIND_ZOMBIE, Vector3.ZERO, 300)
    HordeForce.mutate(crowd, 100, 300)
    _check(crowd.get_group_size(100) == 300, "mutation keeps the head count")
    _check(crowd.get_zombies_near(Vector3.ZERO, 100.0).size() == 300,
            "every kind of infected counts as a zombie")
    _check(crowd.mutate_units(100, Balance.KIND_FESTER, 999) < 300 - 10,
            "some of the horde had already mutated")
    _check(not crowd.is_zombie_kind(Balance.KIND_CIVILIAN),
            "civilians are not zombies")


func _test_boomer() -> void:
    # 차량을 보면 달려와 터지고 장갑을 크게 깎는다.
    var crowd := _zombie_crowd(Balance.KIND_BOOMER, Vector3(30, 0, 0), 1)
    var force := TankForce.new()
    force.setup([Tank.new(TankSpec.stryker(), Vector3.ZERO, 0.0)])
    var lost: Array[Tank] = []
    var blasts := 0
    for step in 200:
        crowd.set_bodies(force.bodies())
        crowd.set_vehicles(force.bodies())
        _step(crowd)
        blasts += crowd.get_blast_events().size()
        lost.append_array(force.take_damage(crowd))
        if not lost.is_empty():
            break
    _check(crowd.get_group_size(100) == 0 and lost.size() == 1,
            "a boomer runs to a vehicle and destroys it")
    _check(blasts == CrowdSystem.BLAST_EVENT_FIELDS, "one boomer, one blast")

    # 무리 속에서 쏴 죽이면 둘레의 좀비가 함께 죽는다.
    crowd = _zombie_crowd(Balance.KIND_ZOMBIE, Vector3.ZERO, 9)
    crowd.mutate_units(100, Balance.KIND_BOOMER, 1)
    for zombie in crowd.get_zombies_near(Vector3.ZERO, 1.5):
        var at := Vector3(zombie.x, 0.0, zombie.y)
        crowd.add_strike(at, at, 0.7, 5000.0, false)
    _step(crowd)
    _check(crowd.get_group_size(100) < 4,
            "a boomer shot in the horde takes the horde with it (%d left)"
            % crowd.get_group_size(100))


func _test_fester_and_flybat() -> void:
    # 벽 너머의 병사에게: 페스터는 돌아서, 플라이베트는 넘어서 온다.
    var reached: Dictionary = {}
    for kind: int in [Balance.KIND_ZOMBIE, Balance.KIND_FESTER,
            Balance.KIND_FLYBAT]:
        var crowd := _zombie_crowd(kind, Vector3(20, 0, 0), 1)
        crowd.add_obstacle(
                Vector3(10, 0, 0), Vector2(4, 40), 0.0, false, 12.0)
        crowd.set_formation(0, 0.0, Balance.SQUAD_SPACING, false)
        crowd.add_units(Balance.KIND_CIVILIAN, 0, Vector3.ZERO, 1)
        reached[kind] = 999
        for step in 400:
            _step(crowd)
            if crowd.get_group_center(100).length() < 2.0:
                reached[kind] = step
                break
    _check(reached[Balance.KIND_FESTER] * 1.6 < reached[Balance.KIND_ZOMBIE],
            "festers outrun plain zombies (%s)" % reached)
    _check(reached[Balance.KIND_FLYBAT] < reached[Balance.KIND_FESTER],
            "flybats cross the building (%s)" % reached)

    # 높이 난 플라이베트에게 폭발은 닿지 않고 총은 닿는다.
    var sky := _zombie_crowd(Balance.KIND_FLYBAT, Vector3.ZERO, 1)
    var under := sky.get_group_center(100)
    sky.add_strike(under, under, 8.0, 1000.0, true)
    _step(sky)
    _check(sky.get_group_size(100) == 1, "blasts pass under a flybat")
    sky.add_strike(under, under, 1.6, 1000.0, true)
    _step(sky)
    _check(sky.get_group_size(100) == 0, "direct fire brings it down")


func _test_vehicle_loss() -> void:
    var force := TankForce.new()
    force.setup(Scenario.create_tanks())
    var count := force.tanks.size()
    var chosen := TankSelection.new()
    chosen.ids = [0, 2]
    force.remove(1)
    chosen.forget(1)
    _check(force.tanks.size() == count - 1 and chosen.ids == [0, 1],
            "losing a vehicle shifts the ones behind it")
    force.move(0.1)

    # 보통 좀비도 사람이 없으면 차를 두드린다.
    var crowd := _zombie_crowd(Balance.KIND_ZOMBIE, Vector3(8, 0, 0), 20)
    force.setup([Tank.new(TankSpec.stryker(), Vector3.ZERO, 0.0)])
    var full := force.tanks[0].health
    for step in 150:
        crowd.set_bodies(force.bodies())
        crowd.set_vehicles(force.bodies())
        _step(crowd)
        force.take_damage(crowd)
    var worn := force.tanks[0].health
    _check(worn < full and worn > full * 0.5,
            "a horde wears a parked vehicle down (%.0f)" % worn)
    force.repair([], Rect2(-10, -10, 20, 20), 5.0)
    _check(force.tanks[0].health > worn, "the base repairs vehicles")


func _test_transport() -> void:
    var world := _quiet_city()
    var transport := Transport.new()
    var stryker := Tank.new(TankSpec.stryker(), Vector3(80, 0, 0), 0.0)
    var ids: Array[int] = []
    for i in 16:
        ids.append(i)
    _check(transport.order_board(ids, stryker, world.squads, world.crowd)
            == 12, "a Stryker takes twelve")
    var battle := BattleRules.new()
    for step in 400:
        world.crowd.update(Balance.SIM_STEP)
        battle.step(world.state, world.zones, world.squads, world.crowd,
                Balance.SIM_STEP)
        transport.step(world.squads, world.crowd)
    _check(stryker.passengers.size() == 12,
            "twelve soldiers climb in (%d)" % stryker.passengers.size())
    var rider := stryker.passengers[0]
    _check(world.crowd.get_group_size(rider.id) == 0
            and not rider.is_on_foot(), "riders leave the field")
    stryker.position = Vector3(110, 0, 0)
    battle.step(world.state, world.zones, world.squads, world.crowd,
            Balance.SIM_STEP)
    _check(rider.position == stryker.position, "riders move with the vehicle")
    _check(transport.unload(stryker, world.crowd) == 12
            and world.crowd.get_group_size(rider.id) == 1
            and rider.is_on_foot(), "they dismount as units again")

    var bradley := Tank.new(TankSpec.bradley(), Vector3(110, 0, 10), 0.0)
    _check(transport.order_board(ids, bradley, world.squads, world.crowd)
            == 8, "a Bradley takes eight")
    for i in 8:
        world.crowd.remove_units(i, 1)
        world.squads[i].carrier = bradley
        bradley.passengers.append(world.squads[i])
    var lost := transport.bail_out(bradley, world.crowd)
    var alive := 0
    for i in 8:
        alive += world.squads[i].soldiers
    _check(lost + alive == 8 and bradley.passengers.is_empty(),
            "some escape a burning vehicle (%d lost)" % lost)


func _prop(model: String, at: Vector3, crowd: CrowdSystem) -> PropSite:
    var site := PropSite.new()
    site.model = model
    site.placement = Transform3D(Basis.IDENTITY, at)
    var size := AssetLibrary.new().model_mesh(model).get_aabb().size
    site.obstacles.append([crowd, crowd.add_obstacle(
            at, Vector2(size.x, size.z), 0.0, true, size.y), 0.0])
    return site


## 건물 둘레의 자리마다 포탄을 한 발씩 돌아가며 쏜다. 쏜 수를 돌려준다.
func _shell_building(
        ruins: Ruins, crowd: CrowdSystem, id: int, limit: int,
        fallen: Array[int]
) -> int:
    var spec := TankSpec.m1a2()
    var site := ruins.sites[id]
    var box := AssetLibrary.new().model_mesh(site.model).get_aabb()
    for shells in limit:
        if id in fallen:
            return shells
        var around := Vector2.from_angle(shells * 1.3)
        ruins.blast(site.center(box) + Vector3(
                around.x * box.size.x, 0.0, around.y * box.size.z) * 0.5,
                spec.blast_radius, spec.blast_damage)
        for step in 20:
            ruins.advance(crowd, 0.1)
    return limit


func _test_building_collapse() -> void:
    var crowd := CrowdSystem.new()
    var library := AssetLibrary.new()
    var ruins := Ruins.new()
    var house := _prop("buildings/house_b", Vector3(30, 0, 0), crowd)
    var tower := _prop("buildings/tower", Vector3(90, 0, 0), crowd)
    var spare := _prop("buildings/tower", Vector3(150, 0, 0), crowd)
    ruins.setup([house, tower, spare], library)
    var fallen: Array[int] = []
    ruins.collapsed.connect(func(id: int) -> void: fallen.append(id))
    _check(crowd.is_nav_blocked(Vector3(30, 0, 0)), "a house blocks the way")

    # 한 발은 맞은 쪽만 부순다. 남은 벽은 계속 길을 막고 안쪽은 열린다.
    var spec := TankSpec.m1a2()
    ruins.blast(Vector3(36, 0, 0), spec.blast_radius, spec.blast_damage)
    for step in 50:
        ruins.advance(crowd, 0.1)
    var scarred := ruins.core.get_health(0)
    _check(scarred < 1.0 and scarred > 0.5,
            "one shell breaks a part (%.2f)" % scarred)
    _check(fallen.is_empty(), "the rest of the house stands")
    _check(not ruins.core.get_ground_boxes(0).is_empty()
            and crowd.is_nav_blocked(Vector3(24, 0, 0)),
            "the far wall still blocks the way")
    _check(_shell_building(ruins, crowd, 0, 12, fallen) < 12
            and fallen == [0],
            "repeated shells bring it down")
    _check(ruins.core.get_health(1) == 1.0, "the next building stands")

    var shells := _shell_building(ruins, crowd, 1, 40, fallen)
    _check(shells > 6 and shells < 40 and 1 in fallen,
            "a tower is tougher than a house (%d)" % shells)

    # 1층 한쪽 기둥이 끊기면 더 맞지 않아도 보와 기둥의 피로로 무너진다.
    for side in [-4.0, 0.0, 4.0]:
        ruins.blast(Vector3(156, 0, side), spec.blast_radius, 900.0)
    ruins.advance(crowd, 0.1)
    var struck := ruins.core.get_health(2)
    for step in 1200:
        ruins.advance(crowd, 0.1)
    _check(struck > 0.8 and ruins.core.get_health(2) < struck - 0.1,
            "fatigue spreads the damage (%.2f to %.2f)"
            % [struck, ruins.core.get_health(2)])


func _test_car_chain() -> void:
    var crowd := _zombie_crowd(Balance.KIND_ZOMBIE, Vector3(5, 0, 3), 4)
    var ruins := Ruins.new()
    var cars: Array[PropSite] = []
    for i in 3:
        cars.append(_prop(
                "props/wrecked_car", Vector3(i * 7.0, 0, 0), crowd))
    ruins.setup(cars, AssetLibrary.new())
    var blown: Array[int] = []
    ruins.car_exploded.connect(func(id: int) -> void: blown.append(id))
    ruins.blast(Vector3.ZERO, 4.0, 400.0)
    for step in 40:
        ruins.step(crowd, Balance.SIM_STEP)
        crowd.update_combat(Balance.SIM_STEP, true)
    _check(blown == [0, 1, 2], "parked cars blow up in a chain %s" % [blown])
    _check(crowd.get_group_size(100) == 0, "the chain kills zombies nearby")


func _test_corpse_drag() -> void:
    # 시체가 쌓인 수의 제곱만큼 느려지고, 끝까지 막혀도 조금은 움직인다.
    var tank := Tank.new(TankSpec.m1a2(), Vector3.ZERO, 0.0)
    var limit := tank.spec.corpse_limit
    _check(tank.pace() == 1.0, "a clear road costs no speed")
    tank.corpses_ahead = limit / 2
    var half := 1.0 - tank.pace()
    tank.corpses_ahead = limit
    _check(is_equal_approx(half, 0.25) and tank.pace() == Tank.MIN_PACE,
            "the loss grows with the square (%.2f)" % half)
    tank.speed = -1.0
    _check(tank.pace() == 1.0, "it can still back out")
    _check(TankSpec.engineer_vehicle().corpse_limit > limit * 2,
            "the dozer blade clears bigger piles")


func _test_corpse_ragdoll() -> void:
    var corpses := CorpseView.new()
    root.add_child(corpses)
    corpses.setup(AssetLibrary.new())
    var deaths: PackedFloat32Array = []
    for i in 20:
        deaths.append_array([0.0, 6.0 + i * 0.3, i * 1.0, 2.0, 10.0])
    deaths.append_array([60.0, 0.0, 0.0, 2.0, 10.0])
    corpses.add_deaths(deaths)
    var spec := TankSpec.m1a2()
    var z := 0.0
    var loads: PackedInt32Array = []
    for step in 120:
        z += 4.0 / 60.0
        loads = corpses.push(1.0 / 60.0, PackedFloat32Array([
            0.0, z, 0.0, spec.hull_width, spec.hull_length, 4.0]))
    _check(corpses.core.get_awake_count() > 0,
            "touched corpses become ragdolls")
    _check(loads[0] > 5 and loads[1] <= loads[0],
            "the pile gathers in front (%s)" % loads)
    var moved := 0
    for slot in 20:
        moved += int(corpses.core.get_position(slot).z
                > 6.0 + slot * 0.3 + 1.5)
    _check(moved > 5, "the hull pushes them along (%d)" % moved)
    _check(corpses.core.get_position(20).distance_to(
            Vector3(60.0, 0.0, 0.0)) < 2.0, "far corpses stay asleep")
    for step in 600:
        corpses.push(1.0 / 60.0, PackedFloat32Array())
    _check(corpses.core.get_awake_count() == 0, "they fall asleep again")
    corpses.free()


func _test_ammunition() -> void:
    var world := _quiet_city()
    var sites := Construction.new()
    var state: GameState = world.state
    var tank := Tank.new(TankSpec.m1a2(), Vector3(300, 0, 0), 0.0)
    var force := TankForce.new()
    force.setup([tank])
    tank.cannon.left = 0
    tank.belt.left = 0
    _check(not tank.order_fire(Vector3(300, 0, 100)), "no shell, no shot")
    var crowd := _zombie_crowd(Balance.KIND_ZOMBIE, Vector3(300, 0, 30), 8)
    for step in 50:
        tank.move(Balance.SIM_STEP)
        tank.fight(crowd, Balance.SIM_STEP)
    _check(tank.shots.is_empty(), "an empty tank stays silent")
    for step in 300:
        force.rearm(state, sites, Balance.SIM_STEP)
    _check(tank.cannon.is_empty(), "it does not rearm in the field")
    var before := state.supply.ammo
    tank.position = Vector3.ZERO
    for step in 300:
        force.rearm(state, sites, Balance.SIM_STEP)
    var cost := tank.cannon.capacity * tank.cannon.price + tank.belt.capacity
    _check(tank.cannon.share() == 1.0 and tank.belt.share() == 1.0
            and state.supply.ammo == before - cost,
            "the base refills it from the stores")
    var fob := _finished(Structure.Kind.FOB, Vector3(300, 0, 0))
    sites.structures.append(fob)
    tank.position = fob.gate()
    tank.cannon.left = 0
    for step in 300:
        force.rearm(state, sites, Balance.SIM_STEP)
    _check(tank.cannon.share() == 1.0, "a FOB refills it too")

    var support := FireSupport.new()
    support.setup(world.squads)
    support.gunships[0].gun_belt.left = 0
    support.gunships[0].rockets.left = 0
    _check(not support.blocker(FireSupport.Kind.GUNSHIP, state.supply)
            .is_empty(), "an empty gunship does not take off")
    _run_support(world, support, 30.0)
    _check(support.gunships[0].rockets.share() == 1.0,
            "the gunship rearms on the base pad")


func _test_bradley_burst() -> void:
    var spec := TankSpec.bradley()
    var big := TankSpec.m1a2()
    _check(spec.blast_damage < big.blast_damage
            and spec.blast_radius < big.blast_radius,
            "a Bradley round is weaker than a tank shell")
    var tank := Tank.new(spec, Vector3.ZERO, 0.0)
    var crowd := _zombie_crowd(Balance.KIND_ZOMBIE, Vector3(0, 0, 40), 30)
    var shots := 0
    for step in 60:
        tank.move(Balance.SIM_STEP)
        tank.fight(crowd, Balance.SIM_STEP)
        _step(crowd)
        for shot in tank.shots:
            shots += int(shot.kind == TankShot.Kind.CANNON)
        tank.shots.clear()
    _check(shots >= 10 and tank.cannon.left == spec.cannon_rounds - shots,
            "it fires bursts and counts them (%d)" % shots)
    _check(crowd.get_group_size(100) < 24, "the bursts kill (%d left)"
            % crowd.get_group_size(100))


func _test_repair_vehicle() -> void:
    var tank := Tank.new(TankSpec.m1a2(), Vector3(300, 0, 0), 0.0)
    var helper := Tank.new(
            TankSpec.engineer_vehicle(), Vector3(400, 0, 0), 0.0)
    var force := TankForce.new()
    force.setup([tank, helper])
    var nobody: Array[Squad] = []
    tank.health = 500.0
    force.repair(nobody, Scenario.BASE_RECT, 10.0)
    _check(tank.health == 500.0, "nobody repairs a lone tank")
    helper.position = Vector3(308, 0, 0)
    force.repair(nobody, Scenario.BASE_RECT, 10.0)
    _check(tank.health > 600.0 and tank.mended and helper.working,
            "an engineer vehicle repairs its neighbour (%.0f)" % tank.health)
    var before := tank.health
    helper.position = Vector3(400, 0, 0)
    tank.position = Vector3.ZERO
    force.repair(nobody, Scenario.BASE_RECT, 10.0)
    _check(tank.health > before + 100.0, "the main base repairs too")


func _test_campaign() -> void:
    Campaign.reset()
    _check(Campaign.is_open(Region.ALPINE)
            and not Campaign.is_open(Region.WACO)
            and not Campaign.is_open(Region.KILLEEN)
            and not Campaign.is_open(Region.KELLY),
            "the campaign starts in Alpine")
    var squads := Scenario.create_squads()
    squads[5].experience = 80.0
    squads[6].soldiers = 0
    squads[6].experience = 90.0
    Campaign.capture(squads)
    _check(Campaign.is_held(Region.ALPINE)
            and Campaign.is_open(Region.WACO), "Alpine opens Waco")
    Campaign.region = Region.new(Region.WACO)
    Campaign.capture(squads)
    _check(Campaign.is_open(Region.KILLEEN), "Waco opens Killeen")
    Campaign.region = Region.new(Region.KILLEEN)
    Campaign.capture(squads)
    Campaign.region = Region.new(Region.KELLY)
    Campaign.capture(squads)
    _check(Campaign.has_air_force() and Campaign.is_complete(),
            "Kelly Field brings the air force")
    var state := GameState.new()
    var fresh := Scenario.create_squads()
    var tanks := Scenario.create_tanks()
    var count := tanks.size()
    var materials := state.supply.materials
    var fuel := state.supply.fuel
    Campaign.reinforce(state, fresh, tanks)
    _check(fresh[0].experience == 80.0, "veterans carry over, not the dead")
    _check(tanks.size() == count + 2
            and state.supply.materials > materials
            and state.supply.fuel > fuel,
            "held regions send help")
    Campaign.reset()


func _test_surveyed_regions() -> void:
    # 실측 지도마다 모든 구역이 제 몫을 갖고 걸어서도 전차로도 닿아야 한다.
    var library := AssetLibrary.new()
    var counts: Dictionary = {}
    var fewer := 0
    for id: StringName in Region.ORDER:
        var region := Region.new(id)
        _check(region.zombie_count() > fewer
                and region.zombie_count() <= ZoneRules.MAX_ZOMBIES,
                "%s has zombies to match its people (%d)"
                % [region.display_name, region.zombie_count()])
        fewer = region.zombie_count()
        var map := Scenario.plan_map(region.map_seed, region)
        var zones := Scenario.create_zones(map)
        Scenario.fill_map(map, zones, library)
        var zombies := 0
        for zone in zones:
            zombies += zone.zombies
        var extra := 1 + int(not region.outpost.is_empty())
        _check(zombies == region.zombie_count()
                and zones.size() == region.zone_count + extra,
                "%s shares out its zombies" % region.display_name)
        for i in range(1, zones.size()):
            for j in range(1, i):
                _check(not zones[i].rect.intersects(zones[j].rect),
                        "%s and %s keep apart" % [
                            zones[i].display_name, zones[j].display_name])
        _check_reach(map, zones, library)
        counts[map.core.get_road_count()] = true
        var ranches := map.placements("buildings/ranch_house").size()
        counts[[id, ranches]] = true
        var boxes := map.core.get_water_boxes()
        var water := 0.0
        for i in range(0, boxes.size(), 4):
            water += boxes[i + 2] * boxes[i + 3]
        _check((water > 50000.0) == (id == Region.WACO),
                "only Waco has the river (%d m2)" % int(water))
        _check_backdrop(map)
    _check(counts.size() == Region.ORDER.size() * 2,
            "every region has its own streets")


## 도시가 작전 지역의 경계에서 끊기지 않고 사방으로 이어져야 한다.
func _check_backdrop(map: CityMap) -> void:
    var area := Scenario.AREA
    var beyond: Array[int] = [0, 0, 0, 0]
    for model in map.names:
        if not model.begins_with("buildings/"):
            continue
        var spots := map.placements(model)
        for i in range(0, spots.size(), 4):
            beyond[0] += int(spots[i] < area.position.x)
            beyond[1] += int(spots[i] > area.end.x)
            beyond[2] += int(spots[i + 1] < area.position.y)
            beyond[3] += int(spots[i + 1] > area.end.y)
    # 산이 둘러싼 마을은 산기슭까지만 이어진다.
    var fewest := 100
    if map.region.has_hills:
        fewest = 10
    _check(beyond.min() > fewest, "%s goes on past the edges %s" % [
        map.region.display_name, beyond])
    for stray in map.strays:
        _check(area.has_point(Vector2(stray.x, stray.z)),
                "strays stay inside")


func _check_reach(
        map: CityMap, zones: Array[Zone], library: AssetLibrary
) -> void:
    var world := WorldView.new()
    var scene := Node3D.new()
    scene.name = "Map"
    world.add_child(scene)
    root.add_child(world)
    world.build(zones, library, map)
    for margin: float in [0.0, TankForce.CLEARANCE]:
        var crowd := CrowdSystem.new()
        world.register_obstacles(crowd, library, margin)
        for zone: Zone in zones.slice(1):
            var goal := zone.pickup()
            if margin > 0.0:
                goal = zone.center() + Vector3(
                        Scenario.TANK_LANE + 4.7, 0.0, 0.0)
            else:
                _check(not crowd.is_nav_blocked(goal),
                        "%s has a landing spot" % zone.display_name)
            var path := crowd.find_path(Vector3(82, 0, 0), goal)
            _check(not path.is_empty() and path[-1].distance_to(goal) < 3.0,
                    "%s can be reached (margin %.1f)"
                    % [zone.display_name, margin])
            var last := Vector3(82, 0, 0)
            var blocked := 0
            for point in path:
                for step in 20:
                    if crowd.is_nav_blocked(last.lerp(point, step / 20.0)):
                        blocked += 1
                last = point
            _check(blocked < path.size(),
                    "the way to %s is open (margin %.1f, %d of %d)"
                    % [zone.display_name, margin, blocked, path.size() * 20])
    world.free()


func _test_air_strike() -> void:
    var crowd := _zombie_crowd(Balance.KIND_ZOMBIE, Vector3(500, 0, 0), 60)
    var supply := Supply.new()
    supply.shells = 60
    supply.fuel = 200
    var force := AirForce.new()
    _check(not force.request(0, Munition.Kind.MK82, Vector3(500, 0, 0),
            supply).is_empty(), "no air force before Kelly Field")
    force.unlocked = true
    _check(force.request(0, Munition.Kind.MK84, Vector3(500, 0, 0),
            supply).is_empty(), "an F-16 takes off")
    _check(supply.shells == 54 and supply.fuel == 182, "a sortie costs")
    _check(not force.request(0, Munition.Kind.MK82, Vector3(500, 0, 0),
            supply).is_empty(), "the same jet is busy")
    var bombs := 0
    for step in 1200:
        force.move(crowd, 1.0 / 60.0)
        if step % 6 == 0:
            force.step(crowd, Balance.SIM_STEP)
            _step(crowd)
            bombs += force.jets[0].blasts.size()
            force.jets[0].blasts.clear()
    _check(bombs == 2, "two Mk-84s fall (%d)" % bombs)
    _check(crowd.get_group_size(100) < 10, "the bombs clear the block (%d)"
            % crowd.get_group_size(100))
    _check(force.jets[0].phase == Jet.Phase.REARMING, "it goes to rearm")


func _test_bombs_hurt_friends() -> void:
    var crowd := CrowdSystem.new()
    for group in 2:
        crowd.set_formation(group, 0.0, Balance.SQUAD_SPACING, false)
        crowd.add_units(Balance.KIND_INFANTRY, group,
                Vector3(500.0 + group * 200.0, 0, 0), 5)
    var near := Tank.new(TankSpec.stryker(), Vector3(508, 0, 0), 0.0)
    var far := Tank.new(TankSpec.stryker(), Vector3(700, 0, 20), 0.0)
    var tanks := TankForce.new()
    tanks.setup([near, far])
    var jet := Jet.f16()
    jet.dispatch(Munition.Kind.MK82, Vector3(500, 0, 0), PI * 0.5)
    for step in 1200:
        jet.move(crowd, 1.0 / 60.0)
        if step % 6 == 0:
            jet.strike(crowd, Balance.SIM_STEP)
            crowd.set_vehicles(tanks.bodies())
            crowd.update_combat(Balance.SIM_STEP, true)
            tanks.take_damage(crowd)
    _check(crowd.get_group_size(0) == 0 and near.health <= 0.0,
            "bombs do not spare friends (%d, %.0f)"
            % [crowd.get_group_size(0), near.health])
    _check(crowd.get_group_size(1) == 5
            and far.health == far.spec.health, "friends far away are safe")


func _test_air_to_air() -> void:
    var crowd := _zombie_crowd(Balance.KIND_FLYBAT, Vector3(500, 0, 200), 6)
    var supply := Supply.new()
    supply.shells = 60
    var force := AirForce.new()
    force.unlocked = true
    # AIM-9는 멀어서 못 쏘고 AIM-120은 닿는다.
    var left: Array[int] = []
    for kind: int in [Munition.Kind.AIM9, Munition.Kind.AIM120]:
        force.request(2, kind, Vector3(500, 0, 0), supply)
        for step in 7000:
            force.move(crowd, 1.0 / 60.0)
            if step % 6 == 0:
                force.step(crowd, Balance.SIM_STEP)
                _step(crowd)
        left.append(crowd.get_group_size(100))
    _check(left[0] == 6 and left[1] < 6,
            "only the long missile reaches the flybats (%s)" % [left])
