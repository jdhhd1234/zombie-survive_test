class_name Zone
extends RefCounted
## 도시의 한 구역. 0번은 군사기지다. 좀비를 모두 잡으면 통제 구역이 된다.

var id: int
var display_name: String
var rect: Rect2  # x, z 평면 (미터)
var zombies: int
var controlled: bool = false


func _init(
        zone_id: int, zone_name: String, zone_rect: Rect2, zombie_count: int
) -> void:
    id = zone_id
    display_name = zone_name
    rect = zone_rect
    zombies = zombie_count
    controlled = zombie_count == 0


func center() -> Vector3:
    var c := rect.get_center()
    return Vector3(c.x, 0.0, c.y)


func contains(point: Vector3) -> bool:
    return rect.has_point(Vector2(point.x, point.z))
