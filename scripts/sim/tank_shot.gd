class_name TankShot
extends RefCounted
## 전차가 낸 사격 사건 하나. TankView가 읽어 화면 효과로 바꾼다.

enum Kind { CANNON, COAX, ROOF, BLAST }

var kind: Kind
var at: Vector3
var hit: bool
var size: float  # 폭발의 반지름


func _init(
        shot_kind: Kind, point: Vector3, has_hit: bool, radius: float = 0.0
) -> void:
    kind = shot_kind
    at = point
    hit = has_hit
    size = radius
