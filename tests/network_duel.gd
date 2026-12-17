extends RefCounted
## 연결망 비교용 전투: 병사 n명이 좀비 n x ratio마리와 싸운다.
## spacing은 대열 간격이다. 12m 안이어야 목소리로 연결된다.
## network가 거짓이면 연결과 무전을 모두 끈다(같은 밀도, 다른 연결성).
## spread가 참이면 병사마다 따로 떨어져 각자 자기 몫의 좀비와 싸운다.
## command가 거짓이면 분대 지휘 AI를 끈다. 병사는 처음 명령만 따른다.

const SPREAD_GAP: float = 150.0
const ZOMBIE_DISTANCE: float = 24.0  # 분대 앞줄에서 가장 가까운 좀비까지
const STEP: float = 0.1


static func run(
        soldiers: int, ratio: int, spacing: float, network: bool,
        seed_value: int, spread: bool = false, command: bool = true,
        seconds: float = 180.0,
) -> Dictionary:
    var crowd := CrowdSystem.new()
    crowd.set_combat_seed(seed_value)
    crowd.set_network_enabled(network)
    crowd.set_command_enabled(command)
    var groups := 1
    var per_group := soldiers
    if spread:
        groups = soldiers
        per_group = 1
    # 무리 크기와 상관없이 가장 가까운 좀비가 같은 거리에서 출발하게 한다.
    var gap := (ZOMBIE_DISTANCE
            + _half_width(per_group, spacing)
            + _half_width(per_group * ratio, Balance.CROWD_SPACING))
    for g in groups:
        var center := Vector3(g * SPREAD_GAP, 0.0, 0.0)
        var zombie_group := Balance.ZOMBIE_GROUP_BASE + g
        crowd.set_formation(g, Balance.SOLDIER_SPEED, spacing, false)
        crowd.add_units(Balance.KIND_INFANTRY, g, center, per_group)
        crowd.set_group_skill(g, 0.85)
        crowd.set_formation(zombie_group, 0.0, Balance.CROWD_SPACING, true)
        crowd.add_units(Balance.KIND_ZOMBIE, zombie_group,
                center + Vector3(gap, 0.0, 0.0),
                per_group * ratio)
        # 분대는 좀비 무리 쪽으로 전진하다가 좀비가 가까워지면 멈춰서 쏜다.
        crowd.set_group_target(g, center + Vector3(gap, 0.0, 0.0))

    var alive := soldiers
    var zombies := soldiers * ratio
    var time := 0.0
    var links := 0.0
    var samples := 0
    while time < seconds and alive > 0 and zombies > 0:
        crowd.update(STEP)
        crowd.update_combat(STEP, true)
        for g in groups:
            alive -= crowd.get_combat_deaths(g)
            zombies -= crowd.get_combat_deaths(
                    Balance.ZOMBIE_GROUP_BASE + g)
        if not spread:
            links += crowd.get_group_links(0)
            samples += 1
        time += STEP
    return {
        "survivors": alive,
        "kills": soldiers * ratio - zombies,
        "time": time,
        "links": links / maxi(1, samples),
    }


static func _half_width(count: int, spacing: float) -> float:
    return (ceili(sqrt(count)) - 1) * spacing * 0.5
