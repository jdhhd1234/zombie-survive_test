class_name ZonePlan
extends RefCounted
## 구역이 될 자리 하나. ZonePlanner가 정하고 데이터만 담는다.

var at: Vector2  # 구역 블록이 품을 중심(x, z)
var kind: StringName  # ZoneRules.KINDS의 이름
var display_name: String = ""
var landmark: String = ""  # 한가운데 세울 건물


func _init(center: Vector2) -> void:
    at = center


func rule(key: String) -> Variant:
    return ZoneRules.KINDS[kind][key]
