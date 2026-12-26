class_name Tank
extends RefCounted
## 전차 한 대: 주행, 포탑 조준, 주포와 기관총 두 정의 사격.
##
## 각도는 +Z가 0이고 +X 쪽으로 커진다. 포탑 각은 차체, 옥상 기총 각은 포탑 기준이다.
## 좀비가 두드리거나 부머가 터지면 내구도(health)가 준다. 0이면 폭발한다.
## 사격은 병사와 같이 건물에 막히지 않는다.

const CANNON_MAX_RANGE: float = 250.0
# 스스로 쏘는 거리. 병사 사거리(70m)와 비슷하게 두어 먼 무리를 깨우지 않는다.
const AUTO_RANGE: float = 75.0
const CLUSTER_SAMPLES: int = 8

const ACCELERATION: float = 5.0
const WAYPOINT_RADIUS: float = 2.5
const ARRIVE_RADIUS: float = 1.0
const PIVOT_ANGLE: float = 0.5  # 이보다 틀어져 있으면 제자리에서 돈다
const TRACK_HALF: float = 1.4

const CANNON_AIM: float = deg_to_rad(1.0)
const GUN_AIM: float = deg_to_rad(4.0)
const ROOF_RATE: float = deg_to_rad(120.0)
const PITCH_RATE: float = deg_to_rad(20.0)
const PITCH_MIN: float = deg_to_rad(-9.0)
const GUN_HEIGHT: float = 1.9
const SHELL_SPEED: float = 260.0  # GunfireView.TRACER_SPEED와 같아야 한다
const REVERSE_RATIO: float = 0.4
# 포크레인이 일할 때 상부를 돌리고 팔을 내리는 폭과 빠르기
const DIG_SWING: float = 0.6
const DIG_PITCH: float = deg_to_rad(20.0)
const DIG_RATE: float = 1.3
const CRUSH_SPEED: float = 1.0
const CRUSH_RADIUS: float = 2.4
const CRUSH_DAMAGE: float = 1000.0
# 시체 더미에 막혀도 이만큼은 움직여 스스로 빠져나올 수 있다
const MIN_PACE: float = 0.05
const AIM_ASSIST: float = 4.0  # 직접 조종: 조준점에서 이 안의 좀비를 겨눈다
# 부서질 때의 폭발
const WRECK_RADIUS: float = 7.5
const WRECK_DAMAGE: float = 320.0

var spec: TankSpec
var position: Vector3
var heading: float
var speed: float = 0.0
var turret_yaw: float = 0.0
var gun_pitch: float = 0.0
var roof_yaw: float = 0.0
var reload: float = 0.0
var path: PackedVector3Array = []
var has_fire_order: bool = false
var fire_order := Vector3.ZERO
# 왼쪽과 오른쪽 궤도가 굴러간 거리
var left_track: float = 0.0
var right_track: float = 0.0
var shots: Array[TankShot] = []
# 직접 조종(DirectControl). 켜져 있으면 경로와 자동 주포 조준을 무시한다.
var manual: bool = false
var throttle: float = 0.0
var steer: float = 0.0
var manual_aim := Vector3.ZERO
var trigger: bool = false
var health: float
var passengers: Array[Squad] = []  # Transport가 태우고 내린다
var working: bool = false  # Construction과 TankForce.repair가 켠다
var mended: bool = false  # 정비를 받는 중
var cannon: Magazine
var belt: Magazine
var dry: bool = false  # 탄이 떨어졌다고 이미 알렸다
# 차체 앞과 뒤에 쌓인 시체 수(CorpseSystem.get_loads)
var corpses_ahead: int = 0
var corpses_behind: int = 0
var work_point := Vector3.ZERO

var _coax := MachineGun.new(TankShot.Kind.COAX, 0.1, 20, 50.0, 0.55)
var _roof := MachineGun.new(TankShot.Kind.ROOF, 0.15, 12, 120.0, 0.6)
var _rng := RandomNumberGenerator.new()
var _aim_point := Vector3.ZERO
var _has_aim: bool = false
var _roof_point := Vector3.ZERO
var _has_roof_aim: bool = false
var _shell_points: PackedVector3Array = []
var _shell_times: PackedFloat32Array = []
var _dig: float = 0.0
var _clip: int


func _init(tank_spec: TankSpec, start: Vector3, facing: float) -> void:
    spec = tank_spec
    position = start
    heading = facing
    health = spec.health
    _rng.seed = hash(spec.model)
    cannon = Magazine.new(spec.cannon_rounds, spec.cannon_price)
    belt = Magazine.new(spec.belt, 1)
    _clip = spec.clip


func forward() -> Vector3:
    return Vector3(sin(heading), 0.0, cos(heading))


## 유닛이 부딪히는 차체 상자. CrowdSystem.set_bodies의 한 칸이다.
func body() -> PackedFloat32Array:
    var center := position + forward() * spec.hull_shift
    return [center.x, center.z, heading, spec.hull_width, spec.hull_length]


## 차체를 덮는 원들의 중심이 position에서 앞으로 떨어진 거리
func hull_offsets() -> PackedFloat32Array:
    var reach := (spec.hull_length - spec.hull_width) * 0.5
    return [spec.hull_shift - reach, spec.hull_shift, spec.hull_shift + reach]


func is_moving() -> bool:
    return not path.is_empty()


## 시체 더미가 깎는 속도. 쌓인 수의 제곱만큼 느려진다.
func pace() -> float:
    var load := corpses_ahead
    if speed < 0.0 or (manual and throttle < 0.0):
        load = corpses_behind
    var share := float(load) / spec.corpse_limit
    return maxf(MIN_PACE, 1.0 - share * share)


func order_fire(point: Vector3) -> bool:
    if not spec.armed or not spec.has_cannon or cannon.is_empty():
        return false
    var distance := position.distance_to(point)
    if distance < spec.min_range or distance > CANNON_MAX_RANGE:
        return false
    has_fire_order = true
    fire_order = point
    return true


## 매 프레임: 차체를 몰고 포탑과 기총을 조준점으로 돌린다.
func move(delta: float) -> void:
    _drive(delta)
    var turret_goal := 0.0
    var pitch_goal := 0.0
    if working:
        _dig += delta * DIG_RATE
        turret_goal = sin(_dig) * DIG_SWING
        if not spec.rear_arm:
            turret_goal += _bearing(work_point) - heading
        pitch_goal = -absf(cos(_dig * 2.0)) * DIG_PITCH
    elif _has_aim:
        turret_goal = _bearing(_aim_point) - heading
        pitch_goal = maxf(PITCH_MIN,
                -atan2(GUN_HEIGHT, position.distance_to(_aim_point)))
    turret_yaw = rotate_toward(
            turret_yaw, turret_goal, spec.turret_rate * delta)
    gun_pitch = move_toward(gun_pitch, pitch_goal, PITCH_RATE * delta)
    var roof_goal := 0.0
    if _has_roof_aim:
        roof_goal = _bearing(_roof_point) - heading - turret_yaw
    roof_yaw = rotate_toward(roof_yaw, roof_goal, ROOF_RATE * delta)


## 전투 단계마다: 표적을 고르고 쏜다.
func fight(crowd: CrowdSystem, delta: float) -> void:
    if not spec.armed:
        _crush(crowd)
        return
    reload = maxf(0.0, reload - delta)
    _coax.tick(delta)
    _roof.tick(delta)
    _land_shells(crowd, delta)
    _crush(crowd)

    var zombies := crowd.get_zombies_near(position, AUTO_RANGE)
    var nearest := _nearest(zombies, PI)
    var hand_held := manual and not spec.has_cannon
    if hand_held:
        _roof_point = _assist(zombies)
        _has_roof_aim = true
    elif nearest >= 0:
        _roof_point = _ground(zombies[nearest])
        _has_roof_aim = true
    else:
        _has_roof_aim = false
    if _has_roof_aim and (trigger or not hand_held):
        if _off_aim(_roof_point, turret_yaw + roof_yaw) < GUN_AIM:
            _fire_gun(_roof, crowd, _roof_point)
    if not spec.has_cannon:
        return

    _aim_cannon(zombies, nearest)
    var loaded := reload <= 0.0 and not cannon.is_empty()
    if _has_aim and loaded and _cannon_wanted(zombies):
        if _off_aim(_aim_point, turret_yaw) < CANNON_AIM:
            _fire_cannon()
    # 동축기관총은 포탑이 보는 쪽에 있는 좀비만 쏜다.
    var ahead := _nearest(zombies, GUN_AIM)
    if ahead >= 0:
        _fire_gun(_coax, crowd, _ground(zombies[ahead]))


func _fire_gun(gun: MachineGun, crowd: CrowdSystem, at: Vector3) -> void:
    if belt.is_empty():
        return
    var shot := gun.fire(crowd, position, at, AUTO_RANGE, _rng)
    if shot != null:
        belt.use()
        shots.append(shot)


func _drive(delta: float) -> void:
    var turned := 0.0
    var goal_speed := 0.0
    if manual:
        turned = steer * spec.turn_rate * delta
        heading = wrapf(heading + turned, -PI, PI)
        goal_speed = throttle * spec.speed
        if throttle < 0.0:
            goal_speed *= REVERSE_RATIO
    elif not path.is_empty():
        var offset := path[0] - position
        offset.y = 0.0
        var reach := WAYPOINT_RADIUS
        if path.size() == 1:
            reach = ARRIVE_RADIUS
        if offset.length() < reach:
            path.remove_at(0)
        else:
            var off := angle_difference(heading, atan2(offset.x, offset.z))
            turned = clampf(off, -spec.turn_rate * delta,
                    spec.turn_rate * delta)
            heading = wrapf(heading + turned, -PI, PI)
            goal_speed = spec.speed * maxf(0.0, 1.0 - absf(off) / PIVOT_ANGLE)
            if _must_stop_ahead():
                goal_speed = minf(goal_speed,
                        sqrt(2.0 * ACCELERATION * offset.length()))
    goal_speed *= pace()
    speed = move_toward(speed, goal_speed, ACCELERATION * 2.0 * delta)
    position += forward() * speed * delta
    left_track += speed * delta - turned * TRACK_HALF
    right_track += speed * delta + turned * TRACK_HALF


## 마지막 점이거나 다음 점에서 급하게 꺾으면 미리 속도를 줄인다.
func _must_stop_ahead() -> bool:
    if path.size() == 1:
        return true
    var leg := path[1] - path[0]
    var turn := angle_difference(_bearing(path[0]), atan2(leg.x, leg.z))
    return absf(turn) > PIVOT_ANGLE


## 우선순위: 플레이어가 찍은 곳, 뭉친 좀비(장전됐을 때), 가장 가까운 좀비.
func _aim_cannon(zombies: PackedVector2Array, nearest: int) -> void:
    if manual:
        _aim_point = manual_aim
        _has_aim = true
        return
    if has_fire_order:
        _aim_point = fire_order
        _has_aim = true
        return
    if reload <= 0.0 or _clip < spec.clip:
        if _has_aim and _count_around(zombies, _aim_point) >= spec.cluster:
            return
        var cluster := _find_cluster(zombies)
        if cluster >= 0:
            _aim_point = _ground(zombies[cluster])
            _has_aim = true
            return
    _has_aim = nearest >= 0
    if _has_aim:
        _aim_point = _ground(zombies[nearest])


func _cannon_wanted(zombies: PackedVector2Array) -> bool:
    if manual:
        return trigger
    if has_fire_order:
        return true
    return (position.distance_to(_aim_point) >= spec.min_range
            and _count_around(zombies, _aim_point) >= spec.cluster)


func _fire_cannon() -> void:
    cannon.use()
    _clip -= 1
    reload = spec.clip_interval
    if _clip <= 0 or cannon.is_empty():
        _clip = spec.clip
        reload = spec.reload_time
        has_fire_order = false
    _shell_points.append(_aim_point)
    _shell_times.append(position.distance_to(_aim_point) / SHELL_SPEED)
    shots.append(TankShot.new(TankShot.Kind.CANNON, _aim_point, true))


func _land_shells(crowd: CrowdSystem, delta: float) -> void:
    for i in range(_shell_times.size() - 1, -1, -1):
        _shell_times[i] -= delta
        if _shell_times[i] > 0.0:
            continue
        var at := _shell_points[i]
        crowd.add_strike(
                position, at, spec.blast_radius, spec.blast_damage, true)
        shots.append(TankShot.new(
                TankShot.Kind.BLAST, at, true, spec.blast_radius))
        _shell_times.remove_at(i)
        _shell_points.remove_at(i)


## 달리는 전차는 차체에 닿은 좀비를 깔아뭉갠다.
func _crush(crowd: CrowdSystem) -> void:
    if speed < CRUSH_SPEED:
        return
    # 앞 원이 차체보다 먼저 닿아야 좀비가 밀려나지 않고 깔린다.
    for reach: float in [spec.hull_shift + spec.hull_length * 0.5, -1.5]:
        var at := position + forward() * reach
        crowd.add_strike(position, at, CRUSH_RADIUS, CRUSH_DAMAGE, false)


## 직접 조종하는 기총의 표적: 조준점 곁의 좀비, 없으면 조준점
func _assist(zombies: PackedVector2Array) -> Vector3:
    var best := manual_aim
    var nearest := AIM_ASSIST
    for zombie in zombies:
        var gap := _ground(zombie).distance_to(manual_aim)
        if gap < nearest:
            nearest = gap
            best = _ground(zombie)
    return best


## 포탑 방향에서 cone 안에 있는 가장 가까운 좀비 번호. 없으면 -1
func _nearest(zombies: PackedVector2Array, cone: float) -> int:
    var best := -1
    var best_distance := INF
    var here := Vector2(position.x, position.z)
    for i in zombies.size():
        var distance := here.distance_squared_to(zombies[i])
        if distance >= best_distance:
            continue
        if cone < PI and _off_aim(_ground(zombies[i]), turret_yaw) > cone:
            continue
        best = i
        best_distance = distance
    return best


## 몇 마리를 뽑아 둘레에 좀비가 가장 많은 것을 고른다. 모자라면 -1
func _find_cluster(zombies: PackedVector2Array) -> int:
    var best := -1
    var best_count := spec.cluster - 1
    for sample in mini(CLUSTER_SAMPLES, zombies.size()):
        var i := _rng.randi_range(0, zombies.size() - 1)
        var point := _ground(zombies[i])
        if position.distance_to(point) < spec.min_range:
            continue
        var count := _count_around(zombies, point)
        if count > best_count:
            best = i
            best_count = count
    return best


func _count_around(zombies: PackedVector2Array, point: Vector3) -> int:
    var center := Vector2(point.x, point.z)
    var radius := spec.blast_radius * spec.blast_radius
    var count := 0
    for zombie in zombies:
        if center.distance_squared_to(zombie) < radius:
            count += 1
    return count


func _off_aim(point: Vector3, yaw_from_hull: float) -> float:
    return absf(angle_difference(heading + yaw_from_hull, _bearing(point)))


func _bearing(point: Vector3) -> float:
    return atan2(point.x - position.x, point.z - position.z)


func _ground(point: Vector2) -> Vector3:
    return Vector3(point.x, 0.0, point.y)
