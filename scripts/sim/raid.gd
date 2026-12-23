class_name Raid
extends RefCounted
## 통제 구역으로 행군하는 좀비 무리 하나. 데이터만 담는다.

var group: int
var zone_id: int
var origin: Vector3
var size: int


func _init(
        raid_group: int, target_zone: int, start: Vector3, count: int
) -> void:
    group = raid_group
    zone_id = target_zone
    origin = start
    size = count
