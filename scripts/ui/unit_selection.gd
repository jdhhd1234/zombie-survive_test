class_name UnitSelection
extends RefCounted
## 플레이어가 고른 병사 목록. 클릭, 드래그 박스, Shift 추가 선택과
## 여러 명에게 내리는 이동 명령의 대형 자리를 계산한다.

const CLICK_RADIUS: float = 3.0
const SLOT_SPACING: float = 2.5
const MAX_ROWS: int = 40

var ids: Array[int] = []


func clear() -> void:
    ids.clear()


func has(squad_id: int) -> bool:
    return squad_id in ids


func is_empty() -> bool:
    return ids.is_empty()


## 분대 단추: 분대원을 모두 고른다. 이미 그 분대만 골랐으면 해제한다.
func pick_team(team: int, squads: Array[Squad], additive: bool) -> void:
    var members: Array[int] = []
    for squad in squads:
        if squad.team == team and squad.is_on_foot():
            members.append(squad.id)
    var same := not members.is_empty() and ids.size() == members.size()
    for squad_id in members:
        same = same and has(squad_id)
    if not additive or same:
        ids.clear()
    if same:
        return
    for squad_id in members:
        if not has(squad_id):
            ids.append(squad_id)


## 지도 클릭: 가장 가까운 병사 하나. 빈 땅을 누르면(추가 선택이 아니면) 해제한다.
func pick_nearest(
        point: Vector3,
        squads: Array[Squad],
        crowd: CrowdSystem,
        additive: bool,
) -> void:
    var best_id := -1
    var best := CLICK_RADIUS
    for squad in squads:
        if not squad.is_on_foot():
            continue
        var distance := crowd.get_group_center(squad.id).distance_to(point)
        if distance < best:
            best = distance
            best_id = squad.id
    if not additive:
        ids.clear()
    if best_id >= 0 and not has(best_id):
        ids.append(best_id)


## 드래그 박스: 화면에서 상자 안에 보이는 병사를 모두 고른다.
func pick_in_rect(
        rect: Rect2,
        camera: Camera3D,
        squads: Array[Squad],
        crowd: CrowdSystem,
        additive: bool,
) -> void:
    if not additive:
        ids.clear()
    for squad in squads:
        if not squad.is_on_foot() or has(squad.id):
            continue
        var center := crowd.get_group_center(squad.id) + Vector3.UP
        if camera.is_position_behind(center):
            continue
        if rect.has_point(camera.unproject_position(center)):
            ids.append(squad.id)


## 고른 병사들이 point 둘레에 겹치지 않게 설 자리. 결과는 병사 id -> 자리.
## 이동 방향에 가로로 줄을 세우고, 원래 왼쪽에 있던 병사가 왼쪽 자리에 선다.
## 건물에 막힌 자리는 건너뛰고 뒷줄을 늘려 한곳에 몰리지 않게 한다.
func formation_targets(point: Vector3, crowd: CrowdSystem) -> Dictionary:
    var targets: Dictionary = {}
    if ids.is_empty():
        return targets
    var centroid := Vector3.ZERO
    for squad_id in ids:
        centroid += crowd.get_group_center(squad_id)
    centroid /= ids.size()

    var forward := point - centroid
    forward.y = 0.0
    if forward.length() < 0.1:
        forward = Vector3.FORWARD
    forward = forward.normalized()
    var right := Vector3(-forward.z, 0.0, forward.x)

    var order := ids.duplicate()
    order.sort_custom(func(a: int, b: int) -> bool:
        var side_a := crowd.get_group_center(a).dot(right)
        var side_b := crowd.get_group_center(b).dot(right)
        return side_a < side_b)

    var columns := ceili(sqrt(float(order.size())))
    var rows := ceili(float(order.size()) / columns)
    for slot in columns * MAX_ROWS:
        if targets.size() == order.size():
            break
        var column := slot % columns
        var row := slot / columns
        var lateral := (column - (columns - 1) * 0.5) * SLOT_SPACING
        var depth := (row - (rows - 1) * 0.5) * SLOT_SPACING
        var place := point + right * lateral - forward * depth
        if not crowd.is_nav_blocked(place):
            targets[order[targets.size()]] = place
    return targets
