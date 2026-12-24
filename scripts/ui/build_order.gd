class_name BuildOrder
extends RefCounted
## 건설 명령: 지도에서 자리를 고르는 상태와, 부지가 정해지면 건설 인원을 보내는 일.

const NONE: int = -1
const CREW_LIMIT: int = 10  # 포크레인이 없을 때 스스로 가는 공병 수

var kind: int = NONE  # 자리를 고르는 중인 시설
var at := Vector3.ZERO
var problem: String = ""  # 여기에 지을 수 없는 이유


func is_active() -> bool:
    return kind != NONE


func cancel() -> void:
    kind = NONE


## 마우스가 가리키는 자리를 살핀다.
func aim(
        point: Vector3, sites: Construction, zones: Array[Zone],
        crowd: CrowdSystem
) -> void:
    at = point
    problem = sites.site_problem(kind, at, zones, crowd)


## 고른 공병과 포크레인을 보낸다. 고른 건설 인원이 없으면 가장 가까운 쪽이 스스로 간다.
func send_crew(
        structure: Structure,
        squads: Array[Squad],
        selection: UnitSelection,
        tanks: TankForce,
        tank_selection: TankSelection,
        crowd: CrowdSystem,
) -> void:
    var crew := UnitSelection.new()
    for squad_id in selection.ids:
        if squads[squad_id].kind == Balance.KIND_ENGINEER:
            crew.ids.append(squad_id)
    var diggers: Array[int] = []
    for tank_id in tank_selection.ids:
        if tanks.tanks[tank_id].spec.builder:
            diggers.append(tank_id)
    if crew.is_empty() and diggers.is_empty():
        diggers = _nearest_digger(structure.position, tanks.tanks)
        if diggers.is_empty():
            crew.ids = _nearest_engineers(structure.position, squads)
    var half := Structure.SIZES[structure.kind] * 0.5
    tanks.order_move(diggers, structure.position
            + Vector3(-half.x - 4.5, 0.0, half.y - 3.0))
    var targets := crew.formation_targets(
            structure.position + Vector3(0.0, 0.0, half.y + 5.0), crowd)
    for squad_id: int in targets:
        crowd.set_group_target(squad_id, targets[squad_id])


func _nearest_digger(point: Vector3, tanks: Array[Tank]) -> Array[int]:
    var found: Array[int] = []
    var best := INF
    for i in tanks.size():
        var gap := tanks[i].position.distance_to(point)
        if tanks[i].spec.builder and not tanks[i].manual and gap < best:
            best = gap
            found = [i]
    return found


func _nearest_engineers(
        point: Vector3, squads: Array[Squad]
) -> Array[int]:
    var ids: Array[int] = []
    for squad in squads:
        if squad.kind == Balance.KIND_ENGINEER and squad.soldiers > 0:
            ids.append(squad.id)
    ids.sort_custom(func(a: int, b: int) -> bool:
        return (squads[a].position.distance_squared_to(point)
                < squads[b].position.distance_squared_to(point)))
    return ids.slice(0, CREW_LIMIT)
