class_name MachineGun
extends RefCounted
## 전차 기관총 하나의 점사와 명중 판정.

const BURST_PAUSE: float = 0.9
const HIT_RADIUS: float = 0.7
const MISS_SPREAD: float = 2.0
const RANGE_FALLOFF: float = 0.5  # 최대 사거리에서 명중률이 이만큼 준다

var kind: TankShot.Kind
var interval: float
var burst: int
var damage: float
var accuracy: float
var radius: float = HIT_RADIUS  # 기관포탄은 둘레까지 다치게 한다
var explosive: bool = false  # 터지는 탄은 빗나가도 떨어진 곳을 다치게 한다

var _cooldown: float = 0.0
var _fired: int = 0


func _init(
        gun_kind: TankShot.Kind,
        shot_interval: float,
        burst_length: int,
        shot_damage: float,
        hit_chance: float,
) -> void:
    kind = gun_kind
    interval = shot_interval
    burst = burst_length
    damage = shot_damage
    accuracy = hit_chance


func tick(delta: float) -> void:
    _cooldown = maxf(0.0, _cooldown - delta)


## 쏠 수 있으면 한 발 쏘고 사건을, 아니면 null을 돌려준다.
func fire(
        crowd: CrowdSystem,
        from: Vector3,
        target: Vector3,
        max_range: float,
        rng: RandomNumberGenerator,
) -> TankShot:
    if _cooldown > 0.0:
        return null
    _cooldown = interval
    _fired += 1
    # 소리는 점사마다 한 번만 알려도 좀비가 듣기에 충분하다.
    var loud := _fired == 1
    if _fired >= burst:
        _fired = 0
        _cooldown = BURST_PAUSE

    var share := from.distance_to(target) / max_range
    var hit := rng.randf() < accuracy * (1.0 - RANGE_FALLOFF * share)
    var at := target
    var dealt := damage
    if not hit:
        at += Vector3(rng.randf_range(-1.0, 1.0), 0.0,
                rng.randf_range(-1.0, 1.0)) * MISS_SPREAD
        if not explosive:
            dealt = 0.0
    if dealt > 0.0 or loud:
        crowd.add_strike(from, at, radius, dealt, loud)
    return TankShot.new(kind, at, hit)
