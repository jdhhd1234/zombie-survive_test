class_name HeliSelection
extends RefCounted
## 플레이어가 고른 공격 헬기. 조작은 전차 선택(TankSelection)과 같다.
## 헬기는 높이 떠 있어 땅이 아니라 화면에서 누른 자리로 찾는다.

const CLICK_PIXELS: float = 34.0
const SPACING: float = 22.0  # 여러 대가 함께 날 때의 간격

var helis: Array[Helicopter] = []


func clear() -> void:
    helis.clear()


func has(heli: Helicopter) -> bool:
    return heli in helis


func is_empty() -> bool:
    return helis.is_empty()


func toggle(heli: Helicopter, additive: bool) -> void:
    var chosen := has(heli)
    if not additive:
        chosen = chosen and helis.size() == 1
        helis.clear()
    if chosen:
        helis.erase(heli)
    elif not has(heli):
        helis.append(heli)


## 누른 곳에 헬기가 있으면 고르고 true를 돌려준다.
func pick_nearest(
        spot: Vector2, camera: Camera3D, fleet: Array[Helicopter],
        additive: bool
) -> bool:
    if not additive:
        helis.clear()
    for heli in fleet:
        if camera.is_position_behind(heli.position):
            continue
        var gap := camera.unproject_position(heli.position).distance_to(spot)
        if gap < CLICK_PIXELS:
            if not has(heli):
                helis.append(heli)
            return true
    return false


func pick_in_rect(
        rect: Rect2, camera: Camera3D, fleet: Array[Helicopter],
        additive: bool
) -> void:
    if not additive:
        helis.clear()
    for heli in fleet:
        if has(heli) or camera.is_position_behind(heli.position):
            continue
        if rect.has_point(camera.unproject_position(heli.position)):
            helis.append(heli)


## 고른 헬기마다 갈 자리. 옆으로 벌려 겹치지 않게 한다.
func spots(point: Vector3) -> Array[Vector3]:
    var places: Array[Vector3] = []
    for i in helis.size():
        var side := i - (helis.size() - 1) * 0.5
        places.append(point + Vector3(0.0, 0.0, side * SPACING))
    return places
