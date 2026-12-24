class_name Zone
extends RefCounted
## 도시의 한 구역. 0번은 군사기지다. 좀비를 모두 잡으면 통제 구역이 되고,
## 지키는 병력 없이 습격을 받으면 다시 빼앗긴다.

enum Status { LOST, CRISIS, HELD }

var id: int
var display_name: String
var rect: Rect2  # x, z 평면 (미터)
var zombies: int
var controlled: bool = false
# 이 구역에 자리 잡은 좀비 무리 번호
var groups: Array[int] = []
var survivors: int = 0
# 통제할 때 보급마다 더해지는 (소총탄, 포탄, 연료)
var income := Vector3i.ZERO
# 정찰로 알아낸 좀비 수. 아직 본 적이 없으면 -1
var known_zombies: int = -1
var threat: int = 0  # 통제 구역에 들어온 습격 좀비 수
var fall: float = 0.0  # 1이 되면 빼앗긴다
var refuge: Structure = null  # 생존자가 걸어가는 대피소
var cry_wait: float = 0.0  # 생존자 피습 경보를 다시 울릴 때까지


func _init(
        zone_id: int, zone_name: String, zone_rect: Rect2, zombie_count: int,
        survivor_count: int = 0, zone_income: Vector3i = Vector3i.ZERO
) -> void:
    id = zone_id
    display_name = zone_name
    rect = zone_rect
    zombies = zombie_count
    survivors = survivor_count
    income = zone_income
    controlled = zombie_count == 0
    groups.append(Balance.ZOMBIE_GROUP_BASE + zone_id)


func center() -> Vector3:
    var c := rect.get_center()
    return Vector3(c.x, 0.0, c.y)


## 생존자가 모이는 곳이자 구조 헬기가 내리는 곳. 큰길 반대쪽 빈터다.
func pickup() -> Vector3:
    var side := 1.0
    if center().z < 0.0:
        side = -1.0
    return center() + Vector3(0.0, 0.0, (rect.size.y * 0.5 - 4.0) * side)


func contains(point: Vector3) -> bool:
    return rect.has_point(Vector2(point.x, point.z))


func status() -> Status:
    if not controlled:
        return Status.LOST
    if threat > 0:
        return Status.CRISIS
    return Status.HELD
