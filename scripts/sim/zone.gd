class_name Zone
extends RefCounted
## 도시의 한 구역. 0번은 군사기지다.

var id: int
var display_name: String
var rect: Rect2  # x, z 평면 (미터)
var zombies: int
var civilians: int
var facility: String  # "", "power", "water", "hospital"
var loot: Dictionary  # 탈환 즉시 얻는 물자
var supplies: Dictionary  # 보병이 수색해야 얻는 물자
var controlled: bool = false
var repair: float = 0.0
var restored: bool = false
var kill_progress: float = 0.0
var loss_progress: float = 0.0


func _init(
        zone_id: int,
        zone_name: String,
        zone_rect: Rect2,
        zombie_count: int,
        civilian_count: int,
        facility_type: String = "",
        loot_table: Dictionary = {},
        supply_table: Dictionary = {},
) -> void:
    id = zone_id
    display_name = zone_name
    rect = zone_rect
    zombies = zombie_count
    civilians = civilian_count
    facility = facility_type
    loot = loot_table
    supplies = supply_table
    controlled = zombie_count == 0


func center() -> Vector3:
    var c := rect.get_center()
    return Vector3(c.x, 0.0, c.y)


func contains(point: Vector3) -> bool:
    return rect.has_point(Vector2(point.x, point.z))


func supply_left() -> float:
    var total := 0.0
    for key in supplies:
        total += supplies[key]
    return total


func facility_name() -> String:
    match facility:
        "power":
            return "발전소"
        "water":
            return "정수장"
        "hospital":
            return "병원"
    return ""
