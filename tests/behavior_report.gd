extends "res://tests/test_rules.gd"
## 실제 지도(건물·소품 충돌 포함)에서 네 소대가 한 구역을 확보하는 동안
## 병사 상태별 최대 인원과 한 단계 계산 시간을 출력한다.
##
## godot --headless --path . --script res://tests/behavior_report.gd -- 1
## 인자는 구역 번호다(기본 1).

const STATES: Dictionary = {
    "감지": CrowdSystem.SOLDIER_ALERT,
    "탐색": CrowdSystem.SOLDIER_SEARCH,
    "엄폐이동": CrowdSystem.SOLDIER_TAKE_COVER,
    "엄폐": CrowdSystem.SOLDIER_IN_COVER,
    "지원요청": CrowdSystem.SOLDIER_RADIO,
    "명령수신": CrowdSystem.SOLDIER_LISTEN,
    "붕대": CrowdSystem.SOLDIER_BANDAGE,
    "치료받음": CrowdSystem.SOLDIER_TREATED,
    "물러남": CrowdSystem.SOLDIER_REPOSITION,
}
const GROUPS: Array[int] = [0, 1, 2, 3]


func _process(_delta: float) -> bool:
    var world := _world()
    var view := WorldView.new()
    var library := AssetLibrary.new()
    view.build(world.zones, library)
    view.register_obstacles(world.crowd, library)
    print("obstacles %d, cover points %d" % [
        world.crowd.get_obstacle_count(), world.crowd.get_cover_count()])

    var zone_id := 1
    var args := OS.get_cmdline_user_args()
    if args.size() > 0:
        zone_id = int(args[0])
    var zone: Zone = world.zones[zone_id]
    for group in GROUPS:
        world.crowd.set_group_order(group, zone.center(),
                Scenario.ZONE_SIZE * 0.5)
    var peaks := {}
    for name in STATES:
        peaks[name] = 0
    var worst := 0.0
    var total := 0.0
    var steps := 0
    for second in 240:
        var started := Time.get_ticks_usec()
        _run(world, 1.0)
        var spent := (Time.get_ticks_usec() - started) / 10.0 / 1000.0
        total += spent
        worst = maxf(worst, spent)
        steps += 10
        for name in STATES:
            var count := 0
            for group in GROUPS:
                count += world.crowd.get_group_state_count(
                        group, STATES[name])
            peaks[name] = maxi(peaks[name], count)
    var alive := 0
    for group in GROUPS:
        alive += world.crowd.get_group_size(group)
    print("zone zombies left %d, soldiers alive %d/160" % [
        zone.zombies, alive])
    print("step ms: avg %.2f, worst 1s-avg %.2f" % [total / 240.0, worst])
    for name in STATES:
        print("%s: %d" % [name, peaks[name]])
    view.free()
    quit(0)
    return true
