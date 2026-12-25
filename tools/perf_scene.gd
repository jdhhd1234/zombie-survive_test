extends SceneTree
## 정해진 전투를 화면 없이 돌리며 구간별 시간을 잰다. tools/perf.py가 부른다.
##
## godot --headless --path . --script res://tools/perf_scene.gd -- 좀비수
##
## 도심 곁에 병사 80명과 차량을 세우고 총소리로 좀비를 부른다. 같은 코드면 늘 같은
## 전투가 되므로, 좀비 위치의 해시로 결과가 바뀌었는지 알 수 있다.
## 결과는 "PERF {JSON}" 한 줄로 낸다. 시간은 한 프레임 평균(ms)이다.

const FRAME: float = 1.0 / 60.0
# 막 태어난 유닛은 5초 동안 깨어 있어서(WAKE_TIME) 그 뒤부터 잰다.
const WARM_FRAMES: int = 360
const MEASURE_FRAMES: int = 120
const FIGHT_ZONE: int = 7
const SOLDIER_GROUP: int = 80
const TEAMS: int = 8
const TEAM_SIZE: int = 10
const VIEW_HEIGHT: float = 900.0
const VIEW_DISTANCE: float = 120.0
# 한 프레임 안에서 서로 겹치지 않는 구간. path는 move 안에 들어 있다.
const PARTS: Array[String] = [
    "cohesion", "move", "grid", "pairs", "separate", "walls", "combat",
    "vision",
]

var _main: Node
var _frames: int = 0


func _initialize() -> void:
    _main = load("res://scenes/main.tscn").instantiate()
    _main.map_seed = Scenario.DEFAULT_SEED
    # 재기 전에 실제 시간만큼 게임이 흐르면 매번 다른 전투가 된다.
    _main.speed = 0.0
    root.add_child(_main)


func _process(_delta: float) -> bool:
    # 카메라와 화면 노드가 트리에서 한 번 돈 뒤에 시작한다.
    _frames += 1
    if _frames < 2:
        return false
    _main.set_process(false)
    print("PERF " + JSON.stringify(_measure()))
    return true


func _measure() -> Dictionary:
    var crowd: CrowdSystem = _main.crowd
    _fill_zones(crowd, int(OS.get_cmdline_user_args()[0]))
    var spot := _stage_fight(crowd)
    var has_profiler := crowd.has_method("set_profiling")
    var times: PackedFloat32Array = []
    var places := 0
    var render := 0.0
    var units := 0
    for frame in WARM_FRAMES + MEASURE_FRAMES:
        if frame % 60 == 0:
            crowd.add_strike(spot, spot, 0.5, 1.0, true)
            places = hash([places, crowd.get_zombies_near(
                    Vector3.ZERO, 9000.0)])
        if frame == WARM_FRAMES:
            units = crowd.get_unit_count()
            if has_profiler:
                crowd.call("set_profiling", true)
        var started := Time.get_ticks_usec()
        _main._advance(FRAME)
        var advanced := Time.get_ticks_usec()
        crowd.update_render(_main.camera, VIEW_HEIGHT, FRAME)
        var ended := Time.get_ticks_usec()
        if frame >= WARM_FRAMES:
            times.append((ended - started) / 1000.0)
            render += (ended - advanced) / 1000.0
    places = hash([places, crowd.get_zombies_near(Vector3.ZERO, 9000.0)])
    var profile: Dictionary = {}
    if has_profiler:
        profile = crowd.call("take_profile")
    return _summarize(times, render, profile, units, places)


func _summarize(
        times: PackedFloat32Array, render: float, profile: Dictionary,
        units: int, places: int
) -> Dictionary:
    var total := 0.0
    for time in times:
        total += time
    times.sort()
    var result := {
        "units": units, "places": str(places),
        "frame": total / times.size(),
        "worst": times[times.size() * 95 / 100],
        "render": render / times.size(),
    }
    if profile.is_empty():
        return result
    var rest := total - render
    for part in PARTS:
        result[part] = profile[part] / times.size()
        rest -= profile[part]
    result["path"] = profile["path"] / times.size()
    result["rest"] = rest / times.size()
    var steps := maxi(1, profile["steps"])
    for tally: String in ["active", "pair_count", "path_count"]:
        result[tally] = float(profile[tally]) / steps
    return result


## 게임 설정(ZoneRules.TOTAL_ZOMBIES)과 상관없이 구역 좀비를 total마리로 맞춘다.
func _fill_zones(crowd: CrowdSystem, total: int) -> void:
    var before := 0
    for zone: Zone in _main.zones:
        before += zone.zombies
    for zone: Zone in _main.zones:
        if zone.zombies == 0:
            continue
        var group := Balance.ZOMBIE_GROUP_BASE + zone.id
        crowd.remove_units(group, crowd.get_group_size(group))
        zone.zombies = roundi(float(total) * zone.zombies / before)
        crowd.add_units(Balance.KIND_ZOMBIE, group, zone.center(),
                zone.zombies)
        HordeForce.mutate(crowd, group, zone.zombies)


func _stage_fight(crowd: CrowdSystem) -> Vector3:
    var zone: Zone = _main.zones[FIGHT_ZONE]
    var spot := crowd.push_out(zone.center() + Vector3(70.0, 0.0, -10.0))
    for team in TEAMS:
        var group := SOLDIER_GROUP + team
        crowd.set_formation(group, Balance.SOLDIER_SPEED,
                Balance.SQUAD_SPACING, false)
        crowd.add_units(Balance.KIND_INFANTRY, group,
                spot + Vector3(0.0, 0.0, (team - 3.5) * 9.0), TEAM_SIZE)
    var tanks: TankForce = _main.tanks
    for i in tanks.tanks.size():
        tanks.tanks[i].position = tanks.nav.push_out(
                spot + Vector3((i - 2) * 10.0, 0.0, 8.0))
    _main.camera.snap_to(spot, VIEW_DISTANCE)
    return spot
