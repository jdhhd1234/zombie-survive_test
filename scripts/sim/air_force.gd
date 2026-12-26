class_name AirForce
extends RefCounted
## 켈리 필드를 점령하면 쓰는 공군: 전투기와 무장을 골라 한 곳을 친다.

# 출격마다 들어오는 방향이 달라지는 폭(라디안). 폭탄에 아군도 다치므로 조준할 때
# 보여 주는 동서 방향의 띠에서 벗어나지 않게 작게 둔다.
const LEAN: float = 0.05

var jets: Array[Jet] = [Jet.f16(), Jet.f16(), Jet.f15e()]
var unlocked: bool = false

var _rng := RandomNumberGenerator.new()


func _init() -> void:
    _rng.seed = 16


## 부를 수 없으면 이유를, 부를 수 있으면 빈 문자열을 돌려준다.
func blocker(jet_id: int, kind: int, supply: Supply) -> String:
    var jet := jets[jet_id]
    if not unlocked:
        return "켈리 필드 점령 필요"
    if jet.phase == Jet.Phase.REARMING:
        return "재무장 %d초" % ceili(jet.wait)
    if jet.phase != Jet.Phase.READY:
        return "출격 중"
    if not supply.can_pay(shell_cost(jet_id, kind), jet.fuel):
        return "물자 부족"
    return ""


func shell_cost(jet_id: int, kind: int) -> int:
    return jets[jet_id].loads[kind] * Munition.SHELL_COSTS[kind]


## 출격시킨다. 거절되면 이유를 돌려준다.
func request(
        jet_id: int, kind: int, point: Vector3, supply: Supply
) -> String:
    var reason := blocker(jet_id, kind, supply)
    if not reason.is_empty():
        return reason
    supply.pay(shell_cost(jet_id, kind), jets[jet_id].fuel)
    # 기지가 있는 서쪽에서 들어온다.
    jets[jet_id].dispatch(kind, point,
            PI * 0.5 + _rng.randf_range(-LEAN, LEAN))
    return ""


func move(crowd: CrowdSystem, delta: float) -> void:
    for jet in jets:
        jet.move(crowd, delta)


func step(crowd: CrowdSystem, delta: float) -> void:
    for jet in jets:
        jet.strike(crowd, delta)


## 맞는 곳을 미리 보여 줄 띠의 길이와 폭(폭탄)이나 원의 반지름(미사일)
func strip_length(jet_id: int, kind: int) -> float:
    var count := jets[jet_id].loads[kind]
    return (count - 1) * Munition.SPACINGS[kind]
