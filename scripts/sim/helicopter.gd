class_name Helicopter
extends RefCounted
## 헬기 한 대의 비행과 임무. 공격 헬기는 목표 둘레를 돌며 쏘거나, 명령받은 곳으로
## 날아가며 스스로 표적을 골라 싸우고(PATROL, 판단은 C++ AirGunner),
## 수송 헬기는 병력을 줄로 내리거나 착륙해 생존자를 태운다.

enum Phase { PARKED, OUTBOUND, WORKING, RETURNING }
enum Mission { GUNSHIP, AIRLIFT, EVAC, PATROL }

const GROUND_HEIGHT: float = 1.0  # 이보다 낮으면 유닛이 동체에 부딪힌다
const BODY_SIZE := Vector2(3.4, 14.0)
const SPEED: float = 65.0
const ACCELERATION: float = 18.0
const CLIMB: float = 9.0
const TURN_RATE: float = 2.2
const CRUISE_HEIGHT: float = 42.0  # 가장 높은 건물(36m)보다 높다
const ARRIVE_RADIUS: float = 6.0

const ORBIT_RADIUS: float = 30.0
const ORBIT_RATE: float = 0.5  # 초당 라디안
const ORBIT_TIME: float = 20.0
const GUN_RANGE: float = 70.0
const ROCKET_INTERVAL: float = 3.0
const ROCKET_SPEED: float = 130.0
const GUN_BLAST: float = 1.9  # 기관포탄이 터지는 반지름. 빗나가도 둘레는 다친다
const ROCKET_RADIUS: float = 5.0
const ROCKET_DAMAGE: float = 200.0

# 스스로 싸우기
const HUNT_RANGE: float = 95.0
const HUNT_ROCKET_INTERVAL: float = 1.8
const HUNT_SPEED: float = 26.0  # 쏠 상대가 있으면 이 속도로 늦춘다
const HUNT_CLUSTER: int = 4  # 이만큼 모여 있어야 로켓을 쓴다

# 직접 조종
const MANUAL_SPEED: float = 42.0
const MANUAL_REVERSE: float = 0.4
const MANUAL_RANGE: float = 120.0
const MANUAL_ROCKET_INTERVAL: float = 1.2
const FIRE_ARC: float = deg_to_rad(100.0)  # 기수에서 이 각도 안만 쏜다
const AIM_ASSIST: float = 4.0  # 조준점에서 이 안의 좀비를 겨눈다

const GUN_ROUNDS: int = 1200
const ROCKETS: int = 38
const ROCKET_PRICE: int = 60

const ROPE_HEIGHT: float = 14.0
const DROP_INTERVAL: float = 0.6
const BOARD_INTERVAL: float = 0.2
const SEATS: int = 30
const LANDING_CLEARANCE: float = 18.0  # 이 안에 좀비가 있으면 내리지 못한다
const LANDING_PATIENCE: float = 25.0
const BOARD_CLEARANCE: float = 7.0  # 태우는 중에 좀비가 이만큼 오면 뜬다

var phase: Phase = Phase.PARKED
var mission: Mission = Mission.GUNSHIP
var pad: Vector3
var position: Vector3
var heading: float = PI * 0.5
var speed: float = 0.0
var target := Vector3.ZERO
var zone: Zone = null  # 구조 임무의 구역
var troops: Array[Squad] = []  # 태우고 가는 병력
var aboard: int = 0  # 태운 생존자
var shots: Array[TankShot] = []
var missiles: Array[Missile] = []  # 날아가는 로켓
var attack: bool  # 공격 헬기인지. 아니면 수송 헬기다
var rest: float = 0.0  # 다시 뜰 수 있을 때까지 남은 정비 시간
var burn: float = 0.0  # 연료 1을 다 쓰기까지 흐른 시간
# 직접 조종(DirectControl). 켜져 있으면 임무 대신 입력을 따른다.
var manual: bool = false
var throttle: float = 0.0
var steer: float = 0.0
var manual_aim := Vector3.ZERO
var trigger: bool = false
var rocket_trigger: bool = false
var gun_belt := Magazine.new(GUN_ROUNDS, 1)
var rockets := Magazine.new(ROCKETS, ROCKET_PRICE)

var _prey := Vector3.INF  # 떠 있는 동안 기수를 돌릴 곳
var _timer: float = 0.0
var _work_time: float = 0.0
var _orbit: float = 0.0
var _gun := MachineGun.new(TankShot.Kind.ROOF, 0.1, 20, 55.0, 0.65)
var _rng := RandomNumberGenerator.new()


## 날아가는 로켓 한 발. 데이터만 담는다.
class Missile:
    var from: Vector3
    var to: Vector3
    var time: float = 0.0
    var span: float


func _init(home: Vector3, seed_value: int, is_attack: bool) -> void:
    pad = home
    position = home
    attack = is_attack
    _gun.radius = GUN_BLAST
    _gun.explosive = true
    _rng.seed = seed_value


func is_ready() -> bool:
    return phase == Phase.PARKED


func is_dry() -> bool:
    return gun_belt.is_empty() and rockets.is_empty()


## 착륙장에 앉아 탄을 채운다.
func rearm(supply: Supply, delta: float) -> void:
    gun_belt.refill(supply, delta)
    rockets.refill(supply, delta)


func dispatch(new_mission: Mission, point: Vector3) -> void:
    mission = new_mission
    target = Vector3(point.x, 0.0, point.z)
    phase = Phase.OUTBOUND
    _work_time = 0.0
    _timer = 0.0


## 떠 있든 앉아 있든 point로 날아가며 싸운다. 닿으면 그 위에 머문다.
func patrol(point: Vector3) -> void:
    mission = Mission.PATROL
    phase = Phase.WORKING
    target = Vector3(point.x, 0.0, point.z)
    _prey = Vector3.INF
    _timer = 0.0


func go_home() -> void:
    phase = Phase.RETURNING


## 연료를 계속 쓰는 비행인지
func burns_fuel() -> bool:
    return manual or (
            mission == Mission.PATROL and phase == Phase.WORKING)


func take_control() -> void:
    manual = true
    mission = Mission.GUNSHIP
    phase = Phase.WORKING
    _timer = 0.0


## 조종을 놓으면 기지로 돌아간다.
func release_control() -> void:
    manual = false
    throttle = 0.0
    steer = 0.0
    trigger = false
    rocket_trigger = false
    phase = Phase.RETURNING


## 땅에 내려앉은 동체 상자. CrowdSystem.set_bodies의 한 칸이다.
func body() -> PackedFloat32Array:
    return [position.x, position.z, heading, BODY_SIZE.x, BODY_SIZE.y]


func move(delta: float) -> void:
    if manual:
        _fly_by_hand(delta)
        return
    match phase:
        Phase.PARKED:
            speed = 0.0
        Phase.OUTBOUND:
            if _fly_to(target, delta):
                phase = Phase.WORKING
                _orbit = atan2(position.x - target.x, position.z - target.z)
        Phase.WORKING:
            _hold(delta)
        Phase.RETURNING:
            if _fly_to(pad, delta) and _descend(pad.y, delta):
                phase = Phase.PARKED


## 전투 단계마다: 임무를 진행한다.
func work(state: GameState, crowd: CrowdSystem, delta: float) -> void:
    if phase == Phase.PARKED and aboard > 0:
        state.notify("생존자 %d명이 기지에 도착했다." % aboard)
        aboard = 0
    if phase != Phase.WORKING:
        return
    if manual:
        _fire_by_hand(crowd, delta)
        return
    _work_time += delta
    match mission:
        Mission.GUNSHIP:
            _strafe(crowd, delta)
        Mission.PATROL:
            _hunt(crowd, delta)
        Mission.AIRLIFT:
            _drop_troops(crowd, delta)
        Mission.EVAC:
            _board(state, crowd, delta)


## 날아가던 로켓이 닿으면 터뜨린다. 헬기가 돌아가는 중에도 부른다.
func strike(crowd: CrowdSystem, delta: float) -> void:
    for i in range(missiles.size() - 1, -1, -1):
        var missile := missiles[i]
        missile.time += delta
        if missile.time < missile.span:
            continue
        crowd.add_strike(missile.from, missile.to, ROCKET_RADIUS,
                ROCKET_DAMAGE, true)
        shots.append(TankShot.new(
                TankShot.Kind.BLAST, missile.to, true, ROCKET_RADIUS))
        missiles.remove_at(i)


## 목표 위에 도착하면 true. 출발과 이동 중에는 순항 고도를 지킨다.
func _fly_to(point: Vector3, delta: float) -> bool:
    var offset := Vector2(point.x - position.x, point.z - position.z)
    var distance := offset.length()
    if distance < ARRIVE_RADIUS:
        speed = move_toward(speed, 0.0, ACCELERATION * 2.0 * delta)
        return true
    position.y = move_toward(position.y, CRUISE_HEIGHT, CLIMB * delta)
    # 건물 높이를 넘기 전에는 천천히 나아간다.
    var goal := SPEED * clampf(position.y / CRUISE_HEIGHT, 0.0, 1.0)
    if mission == Mission.PATROL and _prey.is_finite():
        goal = minf(goal, HUNT_SPEED)
    goal = minf(goal, sqrt(2.0 * ACCELERATION * distance))
    speed = move_toward(speed, goal, ACCELERATION * delta)
    _face(atan2(offset.x, offset.y), delta)
    var step := offset / distance * minf(speed * delta, distance)
    position += Vector3(step.x, 0.0, step.y)
    return false


func _fly_by_hand(delta: float) -> void:
    position.y = move_toward(position.y, CRUISE_HEIGHT, CLIMB * delta)
    var goal := MANUAL_SPEED * throttle * position.y / CRUISE_HEIGHT
    if throttle < 0.0:
        goal *= MANUAL_REVERSE
    speed = move_toward(speed, goal, ACCELERATION * delta)
    heading = wrapf(heading + steer * TURN_RATE * 0.7 * delta, -PI, PI)
    position += Vector3(sin(heading), 0.0, cos(heading)) * speed * delta
    var area := Scenario.AREA
    position.x = clampf(position.x, area.position.x, area.end.x)
    position.z = clampf(position.z, area.position.y, area.end.y)


func _fire_by_hand(crowd: CrowdSystem, delta: float) -> void:
    _gun.tick(delta)
    _timer = maxf(0.0, _timer - delta)
    var ground := Vector3(position.x, 0.0, position.z)
    var offset := manual_aim - ground
    if offset.length() > MANUAL_RANGE:
        return
    if not _bears_on(manual_aim):
        return
    if trigger:
        _fire_gun(crowd, ground, _assist(crowd), MANUAL_RANGE)
    if rocket_trigger and _timer <= 0.0 and not rockets.is_empty():
        _timer = MANUAL_ROCKET_INTERVAL
        _fire_rocket(manual_aim)


func _fire_gun(
        crowd: CrowdSystem, from: Vector3, at: Vector3, reach: float
) -> void:
    if gun_belt.is_empty():
        return
    var shot := _gun.fire(crowd, from, at, reach, _rng)
    if shot != null:
        gun_belt.use()
        shots.append(shot)


## 조준점에서 가장 가까운 좀비. 없으면 조준점 그대로다.
func _assist(crowd: CrowdSystem) -> Vector3:
    var best := manual_aim
    var nearest := AIM_ASSIST
    for zombie in crowd.get_zombies_near(manual_aim, AIM_ASSIST):
        var at := Vector3(zombie.x, 0.0, zombie.y)
        var gap := at.distance_to(manual_aim)
        if gap < nearest:
            nearest = gap
            best = at
    return best


func _fire_rocket(at: Vector3) -> void:
    rockets.use()
    var missile := Missile.new()
    missile.from = position
    missile.to = at
    missile.span = position.distance_to(at) / ROCKET_SPEED
    missiles.append(missile)


func _hold(delta: float) -> void:
    if mission == Mission.PATROL:
        if _fly_to(target, delta):
            position.y = move_toward(
                    position.y, CRUISE_HEIGHT, CLIMB * delta)
            if _prey.is_finite():
                _face(atan2(_prey.x - position.x, _prey.z - position.z),
                        delta)
        return
    if mission == Mission.GUNSHIP:
        _orbit += ORBIT_RATE * delta
        var goal := target + Vector3(
                sin(_orbit), 0.0, cos(_orbit)) * ORBIT_RADIUS
        goal.y = position.y
        var before := position
        position = position.move_toward(goal, SPEED * 0.6 * delta)
        speed = before.distance_to(position) / maxf(delta, 0.0001)
        _face(atan2(target.x - position.x, target.z - position.z), delta)
        return
    speed = 0.0
    position.x = move_toward(position.x, target.x, 4.0 * delta)
    position.z = move_toward(position.z, target.z, 4.0 * delta)


func _descend(height: float, delta: float) -> bool:
    position.y = move_toward(position.y, height, CLIMB * delta)
    return is_equal_approx(position.y, height)


func _face(goal: float, delta: float) -> void:
    heading = rotate_toward(heading, goal, TURN_RATE * delta)


func _strafe(crowd: CrowdSystem, delta: float) -> void:
    _gun.tick(delta)
    _timer -= delta
    var ground := Vector3(position.x, 0.0, position.z)
    var zombies := crowd.get_zombies_near(target, ORBIT_RADIUS)
    if not zombies.is_empty():
        var pick := zombies[_rng.randi_range(0, zombies.size() - 1)]
        var at := Vector3(pick.x, 0.0, pick.y)
        _fire_gun(crowd, ground, at, GUN_RANGE)
        if _timer <= 0.0 and not rockets.is_empty():
            _timer = ROCKET_INTERVAL
            _fire_rocket(at)
    if _work_time >= ORBIT_TIME or is_dry():
        phase = Phase.RETURNING


## 기수 쪽에서 가장 가까운 좀비에게 기관포를, 가장 빽빽한 곳에 로켓을 쏜다.
func _hunt(crowd: CrowdSystem, delta: float) -> void:
    _gun.tick(delta)
    _timer -= delta
    var ground := Vector3(position.x, 0.0, position.z)
    # 머물러 있을 때는 뒤쪽도 살펴 그쪽으로 돌아선다.
    var arc := FIRE_ARC
    if speed < 1.0:
        arc = PI
    var targets := crowd.find_air_targets(ground, heading, arc, HUNT_RANGE)
    _prey = Vector3.INF
    if targets.is_empty():
        return
    _prey = Vector3(targets[0].x, 0.0, targets[0].z)
    var pack := Vector3(targets[1].x, 0.0, targets[1].z)
    if _bears_on(_prey):
        _fire_gun(crowd, ground, _prey, HUNT_RANGE)
    if (targets[1].y >= HUNT_CLUSTER and _timer <= 0.0
            and not rockets.is_empty() and _bears_on(pack)):
        _timer = HUNT_ROCKET_INTERVAL
        _fire_rocket(pack)


func _bears_on(at: Vector3) -> bool:
    var bearing := atan2(at.x - position.x, at.z - position.z)
    return absf(angle_difference(heading, bearing)) <= FIRE_ARC


func _drop_troops(crowd: CrowdSystem, delta: float) -> void:
    if not _descend(ROPE_HEIGHT, delta):
        return
    _timer -= delta
    if _timer > 0.0:
        return
    _timer = DROP_INTERVAL
    if troops.is_empty():
        phase = Phase.RETURNING
        return
    var squad: Squad = troops.pop_back()
    var angle := troops.size() * TAU / Scenario.RESERVE_TEAM_SIZE
    var spot := target + Vector3(sin(angle), 0.0, cos(angle)) * 4.0
    squad.deploy(crowd, target, spot)


func _board(state: GameState, crowd: CrowdSystem, delta: float) -> void:
    var landed := is_zero_approx(position.y)
    if not landed:
        var near := crowd.get_zombies_near(target, LANDING_CLEARANCE)
        if not near.is_empty():
            position.y = move_toward(position.y, ROPE_HEIGHT, CLIMB * delta)
            if _work_time > LANDING_PATIENCE:
                state.alert("착륙지에 좀비가 있어 구조 헬기가 돌아간다.")
                phase = Phase.RETURNING
            return
        _descend(0.0, delta)
        return
    if not crowd.get_zombies_near(target, BOARD_CLEARANCE).is_empty():
        state.alert("착륙지에 좀비가 몰려와 구조 헬기가 뜬다.")
        phase = Phase.RETURNING
        return
    _timer -= delta
    if _timer > 0.0:
        return
    _timer = BOARD_INTERVAL
    if aboard >= SEATS or zone.survivors <= 0:
        phase = Phase.RETURNING
        return
    # 통제하지 못한 구역의 생존자는 아직 숨어 있어 전장에 나와 있지 않다.
    var group := Balance.SURVIVOR_GROUP_BASE + zone.id
    if zone.controlled and crowd.remove_units(group, 1) == 0:
        phase = Phase.RETURNING
        return
    aboard += 1
    zone.survivors -= 1
    state.survivors_saved += 1
