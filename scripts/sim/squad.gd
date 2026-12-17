class_name Squad
extends RefCounted
## 플레이어가 지휘하는 분대. id는 CrowdSystem의 무리 번호와 같다.

var id: int
var display_name: String
var kind: int
var soldiers: int
var infected: int = 0
var fatigue: float = 0.0
var zone_id: int = -1
var moving: bool = false
var tactic: int = 0  # 분대 작전 상태(CrowdSystem.SQUAD_*)
var phase: int = 0  # 명령 진행 단계(CrowdSystem.PHASE_*)
var contacts: int = 0  # 분대가 보고받아 아는 좀비 수
var panicking: int = 0  # 무너져 달아나는 병사 수


func _init(
        squad_id: int, squad_name: String, unit_kind: int, size: int
) -> void:
    id = squad_id
    display_name = squad_name
    kind = unit_kind
    soldiers = size


func kind_name() -> String:
    if kind == Balance.KIND_ENGINEER:
        return "공병"
    return "보병"
