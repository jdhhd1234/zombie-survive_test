class_name Structure
extends RefCounted
## 건설한 시설 하나. 정면(출입구)은 +Z다.
## shortcut: 좀비가 시설을 부수지 않는다. 시설 방어가 놀이가 되면 체력을 넣는다.

enum Kind { HELIPAD, TANK_FACTORY, TRAINING_CAMP, FOB, SHELTER }

const NAMES: Array[String] = [
    "헬기착륙장", "전차공장", "병력훈련소", "FOB", "생존자대피소",
]
const COSTS: Array[int] = [50, 140, 90, 80, 60]  # 자재
const WORK: Array[float] = [60.0, 200.0, 140.0, 160.0, 120.0]
const SIZES: Array[Vector2] = [
    Vector2(20.0, 20.0), Vector2(30.0, 22.0), Vector2(30.0, 24.0),
    Vector2(30.0, 30.0), Vector2(28.0, 22.0),
]
# 시설을 이루는 모델과 자리(시설 중심에서 x, z), 방향(도)
const PARTS: Array = [
    [],
    [
        ["buildings/warehouse", Vector2(0.0, -3.5), 0.0],
        ["props/crate_stack", Vector2(-11.0, 7.0), 0.0],
        ["props/barrel_cluster", Vector2(-8.5, 7.5), 0.0],
        ["vehicles/military_truck", Vector2(11.5, 6.8), 0.0],
    ],
    [
        ["buildings/barracks", Vector2(-7.0, -5.0), 0.0],
        ["props/military_tent", Vector2(5.0, -7.5), 0.0],
        ["props/military_tent", Vector2(11.4, -0.4), 0.0],
        ["props/sandbags", Vector2(-10.0, 9.0), 0.0],
        ["props/sandbags", Vector2(-5.0, 9.0), 0.0],
        ["props/sandbags", Vector2(5.0, 9.0), 0.0],
        ["props/sandbags", Vector2(10.0, 9.0), 0.0],
    ],
    [
        ["buildings/command_post", Vector2(0.0, -5.0), 0.0],
        ["props/military_tent", Vector2(-9.0, 6.5), 0.0],
        ["props/military_tent", Vector2(9.0, 6.5), 0.0],
        ["props/watchtower", Vector2(-11.0, -11.5), 0.0],
        ["props/watchtower", Vector2(11.0, -11.5), 0.0],
    ],
    [
        ["buildings/field_hospital", Vector2(0.0, -4.5), 0.0],
        ["props/military_tent", Vector2(-9.5, 6.5), 0.0],
        ["props/military_tent", Vector2(9.5, 6.5), 0.0],
    ],
]
const GABION: String = "props/gabion_wall"
const GABION_LENGTH: float = 3.0
const GATE_HALF: float = 6.0  # FOB 정면 벽에 비워 두는 폭의 절반
const SHELTER_CAPACITY: int = 100

var kind: Kind
var position: Vector3
var progress: float = 0.0  # 1이 되면 완공이다
var occupants: int = 0  # 대피소에 들어온 생존자


func _init(structure_kind: Kind, at: Vector3) -> void:
    kind = structure_kind
    position = at


func is_done() -> bool:
    return progress >= 1.0


func footprint() -> Rect2:
    return footprint_at(kind, position)


## 출입구 앞. 새 전차와 훈련병이 나오고 생존자가 줄을 서는 곳이다.
func gate() -> Vector3:
    return position + Vector3(0.0, 0.0, SIZES[kind].y * 0.5 + 6.0)


static func footprint_at(structure_kind: Kind, at: Vector3) -> Rect2:
    var size := SIZES[structure_kind]
    return Rect2(Vector2(at.x, at.z) - size * 0.5, size)


## 모델마다 [이름, 시설 중심에서 잰 자리와 방향]
static func parts_of(structure_kind: Kind) -> Array:
    var parts: Array = []
    for part: Array in PARTS[structure_kind]:
        parts.append([part[0], _spot(part[1], part[2])])
    if structure_kind == Kind.FOB:
        _add_wall(parts)
    return parts


static func _add_wall(parts: Array) -> void:
    var half := SIZES[Kind.FOB].x * 0.5 - 0.5
    var along := -half + GABION_LENGTH * 0.5
    while along < half:
        parts.append([GABION, _spot(Vector2(along, -half), 0.0)])
        parts.append([GABION, _spot(Vector2(-half, along), 90.0)])
        parts.append([GABION, _spot(Vector2(half, along), 90.0)])
        if absf(along) > GATE_HALF:
            parts.append([GABION, _spot(Vector2(along, half), 0.0)])
        along += GABION_LENGTH


static func _spot(at: Vector2, degrees: float) -> Transform3D:
    return Transform3D(Basis(Vector3.UP, deg_to_rad(degrees)),
            Vector3(at.x, 0.0, at.y))
