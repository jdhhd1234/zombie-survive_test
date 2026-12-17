extends RefCounted
## 결속 비교용 전투: 병사 n명이 좀비 n x ratio마리와 싸운다.
## spread가 참이면 병사마다 따로 떨어져 각자 자기 몫의 좀비와 싸운다.

const SPREAD_GAP: float = 150.0
const ZOMBIE_DISTANCE: float = 24.0  # 분대 앞줄에서 가장 가까운 좀비까지
const STEP: float = 0.1


static func run(
        soldiers: int, ratio: int, spread: bool, seed_value: int,
        seconds: float = 180.0,
) -> Dictionary:
    var crowd := CrowdSystem.new()
    crowd.set_combat_seed(seed_value)
    var groups := 1
    var per_group := soldiers
    if spread:
        groups = soldiers
        per_group = 1
    # 무리 크기와 상관없이 가장 가까운 좀비가 같은 거리에서 출발하게 한다.
    var gap := (ZOMBIE_DISTANCE
            + _half_width(per_group, Balance.SQUAD_SPACING)
            + _half_width(per_group * ratio, Balance.CROWD_SPACING))
    for g in groups:
        var center := Vector3(g * SPREAD_GAP, 0.0, 0.0)
        var zombie_group := Balance.ZOMBIE_GROUP_BASE + g
        crowd.set_formation(g, Balance.SOLDIER_SPEED,
                Balance.SQUAD_SPACING, false)
        crowd.add_units(Balance.KIND_INFANTRY, g, center, per_group)
        crowd.set_group_skill(g, 0.85)
        crowd.set_formation(zombie_group, 0.0, Balance.CROWD_SPACING, true)
        crowd.add_units(Balance.KIND_ZOMBIE, zombie_group,
                center + Vector3(gap, 0.0, 0.0),
                per_group * ratio)

    var alive := soldiers
    var zombies := soldiers * ratio
    var time := 0.0
    while time < seconds and alive > 0 and zombies > 0:
        crowd.update(STEP)
        crowd.update_combat(STEP, true)
        for g in groups:
            alive -= crowd.get_combat_deaths(g)
            zombies -= crowd.get_combat_deaths(
                    Balance.ZOMBIE_GROUP_BASE + g)
        time += STEP
    return {
        "survivors": alive,
        "kills": soldiers * ratio - zombies,
        "time": time,
    }


static func _half_width(count: int, spacing: float) -> float:
    return (ceili(sqrt(count)) - 1) * spacing * 0.5
