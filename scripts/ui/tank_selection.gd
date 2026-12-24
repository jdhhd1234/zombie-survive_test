class_name TankSelection
extends RefCounted
## 플레이어가 고른 전차 목록. 조작은 병사 선택(UnitSelection)과 같다.

const CLICK_RADIUS: float = 4.5

var ids: Array[int] = []


func clear() -> void:
    ids.clear()


func has(tank_id: int) -> bool:
    return tank_id in ids


func is_empty() -> bool:
    return ids.is_empty()


## 부서진 전차를 빼고, 뒤 전차들의 번호를 하나씩 당긴다.
func forget(tank_id: int) -> void:
    var left: Array[int] = []
    for id in ids:
        if id < tank_id:
            left.append(id)
        elif id > tank_id:
            left.append(id - 1)
    ids = left


func toggle(tank_id: int, additive: bool) -> void:
    var chosen := has(tank_id)
    if not additive:
        chosen = chosen and ids.size() == 1
        ids.clear()
    if chosen:
        ids.erase(tank_id)
    elif not has(tank_id):
        ids.append(tank_id)


## 누른 곳에 전차가 있으면 고르고 true를 돌려준다.
func pick_nearest(
        point: Vector3, tanks: Array[Tank], additive: bool
) -> bool:
    if not additive:
        ids.clear()
    for i in tanks.size():
        if tanks[i].position.distance_to(point) < CLICK_RADIUS:
            if not has(i):
                ids.append(i)
            return true
    return false


func pick_in_rect(
        rect: Rect2, camera: Camera3D, tanks: Array[Tank], additive: bool
) -> void:
    if not additive:
        ids.clear()
    for i in tanks.size():
        var center := tanks[i].position + Vector3.UP
        if has(i) or camera.is_position_behind(center):
            continue
        if rect.has_point(camera.unproject_position(center)):
            ids.append(i)
