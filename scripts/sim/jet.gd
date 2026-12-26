class_name Jet
extends RefCounted
## 전투기 한 대. 부르면 맵 밖에서 날아와 폭탄을 줄지어 떨어뜨리거나
## 플라이베트에게 미사일을 쏘고 그대로 빠져나간다.

enum Phase { READY, INBOUND, LEAVING, REARMING }

const HEIGHT: float = 95.0  # 가장 높은 건물(80m)보다 높다
const APPROACH: float = 900.0  # 목표에서 이만큼 떨어진 곳에 나타난다
const EXIT: float = 1100.0
const FALL_TIME: float = 2.6  # 폭탄이 떨어지는 시간
const MISSILE_TIME: float = 1.1
const MISSILE_BLAST: float = 3.0  # 화면에 보이는 폭발의 크기
const CHASE_RANGE: float = 40.0  # 날아가는 동안 표적이 움직인 거리의 한도
const HIT_RADIUS: float = 1.5  # 이보다 넓은 폭발은 나는 좀비를 놓친다

var display_name: String
var model: String
var loads: Array[int]  # Munition.Kind마다 싣는 수
var fuel: int
var turnaround: float
var speed: float

var phase: Phase = Phase.READY
var position := Vector3.ZERO
var heading: float = 0.0
var wait: float = 0.0
var munition: int = 0
var target := Vector3.ZERO
var weapons: Array[Weapon] = []  # 떨어지는 폭탄과 날아가는 미사일
var blasts: Array[TankShot] = []  # 이번에 터진 것. 표현 쪽이 읽고 비운다

var _carried: int = 0


## 날아가는 폭탄이나 미사일 하나. 데이터만 담는다.
class Weapon:
    var kind: int
    var from: Vector3
    var to: Vector3
    var time: float = 0.0
    var span: float


static func f16() -> Jet:
    var jet := Jet.new()
    jet.display_name = "F-16C Bl.50"
    jet.model = "vehicles/f16"
    jet.loads = [6, 4, 2, 2, 4]
    jet.fuel = 18
    jet.turnaround = 40.0
    jet.speed = 190.0
    return jet


static func f15e() -> Jet:
    var jet := Jet.new()
    jet.display_name = "F-15E"
    jet.model = "vehicles/f15e"
    jet.loads = [12, 7, 4, 4, 4]
    jet.fuel = 32
    jet.turnaround = 65.0
    jet.speed = 180.0
    return jet


func is_flying() -> bool:
    return phase == Phase.INBOUND or phase == Phase.LEAVING


func forward() -> Vector3:
    return Vector3(sin(heading), 0.0, cos(heading))


func dispatch(kind: int, point: Vector3, approach: float) -> void:
    munition = kind
    target = Vector3(point.x, 0.0, point.z)
    heading = approach
    position = target - forward() * APPROACH + Vector3.UP * HEIGHT
    phase = Phase.INBOUND
    _carried = loads[kind]


func move(crowd: CrowdSystem, delta: float) -> void:
    if phase == Phase.REARMING:
        wait -= delta
        if wait <= 0.0:
            phase = Phase.READY
    if not is_flying():
        return
    position += forward() * speed * delta
    var ahead := (target - position).dot(forward())
    if phase == Phase.INBOUND:
        if Munition.is_missile(munition):
            if ahead < speed * MISSILE_TIME:
                _launch_missiles(crowd)
                phase = Phase.LEAVING
        else:
            _drop_bombs(ahead)
    if ahead < -EXIT:
        phase = Phase.REARMING
        wait = turnaround


## 전투 단계마다: 날아가던 것이 닿으면 터뜨린다.
func strike(crowd: CrowdSystem, delta: float) -> void:
    for i in range(weapons.size() - 1, -1, -1):
        var weapon := weapons[i]
        weapon.time += delta
        if weapon.time < weapon.span:
            continue
        if Munition.is_missile(weapon.kind):
            _hit_flyer(crowd, weapon)
        else:
            # 폭탄은 아군 병사와 차량, 생존자도 가리지 않는다.
            crowd.add_strike(weapon.to, weapon.to,
                    Munition.RADII[weapon.kind],
                    Munition.DAMAGES[weapon.kind], true, true)
            blasts.append(TankShot.new(TankShot.Kind.BLAST, weapon.to, true,
                    Munition.RADII[weapon.kind]))
        weapons.remove_at(i)


## 폭탄이 목표를 가운데 두고 줄지어 떨어지게 하나씩 놓는다.
func _drop_bombs(ahead: float) -> void:
    var total := loads[munition]
    while _carried > 0:
        var order := total - _carried
        var along := (order - (total - 1) * 0.5) * Munition.SPACINGS[munition]
        if ahead + along > speed * FALL_TIME:
            return
        _release(target + forward() * along, FALL_TIME)
        _carried -= 1
    phase = Phase.LEAVING


## 찍은 곳에서 가까운 플라이베트부터 한 발씩 맡는다.
func _launch_missiles(crowd: CrowdSystem) -> void:
    var here := Vector2(target.x, target.z)
    var flyers := Array(crowd.get_kind_near(
            Balance.KIND_FLYBAT, target, Munition.RADII[munition]))
    flyers.sort_custom(func(a: Vector2, b: Vector2) -> bool:
        return a.distance_squared_to(here) < b.distance_squared_to(here))
    for i in mini(_carried, flyers.size()):
        _release(Vector3(flyers[i].x, 0.0, flyers[i].y), MISSILE_TIME)
    _carried = 0


func _release(to: Vector3, span: float) -> void:
    var weapon := Weapon.new()
    weapon.kind = munition
    weapon.from = position
    weapon.to = to
    weapon.span = span
    weapons.append(weapon)


## 미사일은 날아가는 동안 움직인 표적을 따라간다.
func _hit_flyer(crowd: CrowdSystem, weapon: Weapon) -> void:
    var best := INF
    var at := weapon.to
    for flyer in crowd.get_kind_near(
            Balance.KIND_FLYBAT, weapon.to, CHASE_RANGE):
        var spot := Vector3(flyer.x, 0.0, flyer.y)
        var gap := spot.distance_to(weapon.to)
        if gap < best:
            best = gap
            at = spot
    crowd.add_strike(weapon.from, at, HIT_RADIUS,
            Munition.DAMAGES[weapon.kind], false)
    blasts.append(TankShot.new(
            TankShot.Kind.BLAST, at, true, MISSILE_BLAST))
