class_name Squad
extends RefCounted
## 플레이어가 지휘하는 병사 한 명(무리 하나). id는 CrowdSystem의 무리 번호와 같다.

var id: int
var display_name: String
var kind: int
var soldiers: int
var fatigue: float = 0.0
var experience: float = 0.0  # Veterancy의 등급을 정한다
var zone_id: int = -1
var moving: bool = false
var team: int = 0  # HUD에서 함께 고르는 분대
var position := Vector3.ZERO
var carrier: Tank = null  # 타고 있는 장갑차. 타면 전장에 유닛이 없다
var deployed: bool = true  # false면 기지에서 강습을 기다리는 예비대


func _init(
        squad_id: int, squad_name: String, unit_kind: int, size: int
) -> void:
    id = squad_id
    display_name = squad_name
    kind = unit_kind
    soldiers = size


## 전장에 서 있어 고르고 명령할 수 있다.
func is_on_foot() -> bool:
    return soldiers > 0 and carrier == null


func rank() -> int:
    return Veterancy.rank_of(experience)


## 비어 있던 자리에 병사 한 명을 from에 세우고 to로 보낸다.
func deploy(crowd: CrowdSystem, from: Vector3, to: Vector3) -> void:
    deployed = true
    soldiers = 1
    position = to
    crowd.set_formation(id, Balance.SOLDIER_SPEED,
            Balance.SQUAD_SPACING, false)
    crowd.add_units(kind, id, from, soldiers)
    crowd.set_group_target(id, to)


func kind_name() -> String:
    if kind == Balance.KIND_ENGINEER:
        return "공병"
    return "보병"
