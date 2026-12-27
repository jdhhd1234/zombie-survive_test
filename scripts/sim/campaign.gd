class_name Campaign
extends RefCounted
## 지역을 하나씩 점령해 가는 진행 상황. 장면이 바뀌어도 남도록 static으로 두고
## user://에 저장한다. 점령한 지역은 다음 작전에 보탬이 된다.

const SAVE_PATH: String = "user://campaign.cfg"
const SECTION: String = "campaign"
const HELD_FUEL: int = 60  # 앨파인을 점령하면 더 받는 연료
const HELD_MATERIALS: int = 80  # 웨이코를 점령하면 더 받는 자재

static var region := Region.new()
static var held: Array[StringName] = []
# 살아남은 병사의 경험. 다음 작전의 병사들이 이어받는다(많은 순서)
static var veterans: PackedFloat32Array = []


static func is_held(id: StringName) -> bool:
    return id in held


## 먼저 점령해야 하는 지역을 모두 점령했는지
static func is_open(id: StringName) -> bool:
    for need in Region.new(id).needs:
        if not is_held(need):
            return false
    return true


static func has_air_force() -> bool:
    # return not is_held(Region.KELLY)
    return true


static func is_complete() -> bool:
    return held.size() == Region.ORDER.size()


## 이긴 작전의 지역을 점령지로 만들고 병사의 경험을 남긴다.
static func capture(squads: Array[Squad]) -> void:
    if not is_held(region.id):
        held.append(region.id)
    veterans.clear()
    for squad in squads:
        if squad.soldiers > 0 or not squad.deployed:
            veterans.append(squad.experience)
    veterans.sort()
    veterans.reverse()


## 새 작전을 시작할 때 점령지의 보탬과 병사의 경험을 준다.
static func reinforce(
        state: GameState, squads: Array[Squad], tanks: Array[Tank]
) -> void:
    if is_held(Region.ALPINE):
        state.supply.fuel += HELD_FUEL
    if is_held(Region.WACO):
        state.supply.materials += HELD_MATERIALS
    if is_held(Region.KILLEEN):
        for spec: TankSpec in [TankSpec.m1a2(), TankSpec.bradley()]:
            var row := 14.0 * (tanks.size() % 2 * 2 - 1)
            tanks.append(Tank.new(spec, Vector3(106.0, 0.0, row), PI * 0.5))
    for i in mini(veterans.size(), squads.size()):
        squads[i].experience = maxf(squads[i].experience, veterans[i])


static func save() -> void:
    var file := ConfigFile.new()
    file.set_value(SECTION, "held", held)
    file.set_value(SECTION, "veterans", veterans)
    var error := file.save(SAVE_PATH)
    if error != OK:
        push_warning("campaign was not saved: %s" % error_string(error))


## 저장한 것이 없거나 읽지 못하면 처음부터 시작한다.
static func restore() -> void:
    reset()
    var file := ConfigFile.new()
    if file.load(SAVE_PATH) != OK:
        return
    for id: Variant in file.get_value(SECTION, "held", []):
        if Region.ALL.has(id) and not is_held(id):
            held.append(id)
    var kept: Variant = file.get_value(SECTION, "veterans", null)
    if kept is PackedFloat32Array:
        veterans = kept


static func reset() -> void:
    held.clear()
    veterans.clear()
    region = Region.new()
