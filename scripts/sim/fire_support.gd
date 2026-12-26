class_name FireSupport
extends RefCounted
## 플레이어가 부르는 지원: 포격, 공격 헬기, 공중 강습, 생존자 구조.
## 물자를 쓰고, 포대와 헬기는 다시 준비될 때까지 기다려야 한다.

enum Kind { ARTILLERY, GUNSHIP, AIRLIFT, EVAC }

const NAMES: Array[String] = ["포격", "공격 헬기", "공중 강습", "생존자 구조"]
const SHELL_COSTS: Array[int] = [6, 0, 0, 0]
const FUEL_COSTS: Array[int] = [0, 20, 15, 8]
const COOLDOWNS: Array[float] = [22.0, 30.0, 12.0, 4.0]
# 지도에서 조준할 때 보이는 원의 반지름
const RADII: Array[float] = [18.0, 30.0, 6.0, 8.0]

# 구조한 생존자가 이만큼 모일 때마다 한 명이 전사자의 자리에 자원한다
const SURVIVORS_PER_RECRUIT: int = 4

const LOW_AMMO: float = 0.3  # 탄이 이보다 적으면 채울 수 있는 착륙장으로 간다

const FLIGHT_TIME: float = 4.0
const BURN_INTERVAL: float = 2.0  # 직접 조종할 때 연료 1을 쓰는 시간
const ROUNDS: int = 9
const ROUND_INTERVAL: float = 0.45
const BLAST_RADIUS: float = 7.0
const BLAST_DAMAGE: float = 220.0

var cooldowns: Array[float] = [0.0, 0.0, 0.0, 0.0]
var gunship := Helicopter.new(Scenario.GUNSHIP_PAD, 11)
var transport := Helicopter.new(Scenario.TRANSPORT_PAD, 12)
var blasts: PackedVector3Array = []  # 이번에 터진 포탄. 표현 쪽이 읽고 비운다
var fired: int = 0  # 이번에 쏜 포 수. 표현 쪽이 읽고 비운다
var aim_points: PackedVector3Array = []  # 포격이 진행 중인 곳
# 헬기가 돌아와 앉을 수 있는 곳. 헬기착륙장을 지으면 늘어난다
var pads: Array[Vector3] = [Scenario.GUNSHIP_PAD, Scenario.TRANSPORT_PAD]

var sites := Construction.new()  # 탄약을 채울 FOB를 찾는다. main이 바꿔 넣는다

var _squads: Array[Squad] = []
var _reserves: Array[Squad] = []
var _recruited: int = 0
var _burn: float = 0.0
var _impacts: PackedVector3Array = []
var _times: PackedFloat32Array = []
var _launches: PackedFloat32Array = []
var _rng := RandomNumberGenerator.new()


func setup(squads: Array[Squad]) -> void:
    _rng.seed = 155
    _squads = squads
    for squad in squads:
        if not squad.deployed:
            _reserves.append(squad)


func reserve_count() -> int:
    return _reserves.size()


## 공격 헬기의 조종간을 잡는다. 땅에 있으면 출격 비용을 낸다. 거절되면 이유를 돌려준다.
func take_gunship(supply: Supply) -> String:
    if gunship.is_ready():
        var reason := blocker(Kind.GUNSHIP, supply)
        if not reason.is_empty():
            return reason
        supply.pay(0, FUEL_COSTS[Kind.GUNSHIP])
        cooldowns[Kind.GUNSHIP] = COOLDOWNS[Kind.GUNSHIP]
    _burn = 0.0
    gunship.take_control()
    return ""


## 부를 수 없으면 이유를, 부를 수 있으면 빈 문자열을 돌려준다.
func blocker(kind: Kind, supply: Supply) -> String:
    if cooldowns[kind] > 0.0:
        return "재정비 %d초" % ceili(cooldowns[kind])
    if kind == Kind.GUNSHIP and not gunship.is_ready():
        return "작전 중"
    if kind == Kind.GUNSHIP and gunship.is_dry():
        return "탄약 없음"
    if kind == Kind.AIRLIFT or kind == Kind.EVAC:
        if not transport.is_ready():
            return "작전 중"
    if kind == Kind.AIRLIFT and _reserves.is_empty():
        return "예비대 없음"
    if not supply.can_pay(SHELL_COSTS[kind], FUEL_COSTS[kind]):
        return "물자 부족"
    return ""


## 지원을 부른다. 거절되면 이유를 돌려준다.
func request(
        kind: Kind, point: Vector3, supply: Supply, zones: Array[Zone],
        crowd: CrowdSystem
) -> String:
    var reason := blocker(kind, supply)
    if not reason.is_empty():
        return reason
    match kind:
        Kind.ARTILLERY:
            _plan_barrage(point)
        Kind.GUNSHIP:
            gunship.dispatch(Helicopter.Mission.GUNSHIP, point)
        Kind.AIRLIFT:
            if crowd.is_nav_blocked(point):
                return "건물 위에는 내릴 수 없다"
            for i in mini(Scenario.RESERVE_TEAM_SIZE, _reserves.size()):
                transport.troops.append(_reserves.pop_front())
            transport.dispatch(Helicopter.Mission.AIRLIFT, point)
        Kind.EVAC:
            var zone := _evac_zone(point, zones)
            if zone == null:
                return "생존자가 모인 통제 구역을 골라야 한다"
            if zone.refuge != null:
                return "대피소로 걸어가는 중이다"
            transport.zone = zone
            transport.dispatch(Helicopter.Mission.EVAC, zone.pickup())
    supply.pay(SHELL_COSTS[kind], FUEL_COSTS[kind])
    cooldowns[kind] = COOLDOWNS[kind]
    return ""


func move(delta: float) -> void:
    _choose_pad(gunship, transport)
    _choose_pad(transport, gunship)
    gunship.move(delta)
    transport.move(delta)


func step(state: GameState, crowd: CrowdSystem, delta: float) -> void:
    for kind in cooldowns.size():
        if _is_home(kind):
            cooldowns[kind] = maxf(0.0, cooldowns[kind] - delta)
    _recruit(state)
    _fire_battery(crowd, delta)
    _burn_fuel(state, delta)
    if gunship.is_ready() and sites.is_depot(gunship.pad):
        gunship.rearm(state.supply, delta)
    gunship.work(state, crowd, delta)
    transport.work(state, crowd, delta)


## 기지에 도착한 생존자가 예비대로 자원한다. 빈자리가 없으면 다음 전사자를 기다린다.
func _recruit(state: GameState) -> void:
    var joined := 0
    for squad in _squads:
        var due := state.survivors_saved / SURVIVORS_PER_RECRUIT - _recruited
        if due <= 0:
            break
        if squad.deployed and squad.soldiers == 0:
            squad.deployed = false
            squad.fatigue = 0.0
            squad.experience = 0.0
            _reserves.append(squad)
            _recruited += 1
            joined += 1
    if joined > 0:
        state.notify("구조한 생존자 %d명이 예비대에 자원했다. 공중 강습으로 투입하라."
                % joined)


func _burn_fuel(state: GameState, delta: float) -> void:
    if not gunship.manual:
        return
    _burn += delta
    if _burn < BURN_INTERVAL:
        return
    _burn -= BURN_INTERVAL
    if state.supply.fuel <= 0:
        state.alert("연료가 떨어져 공격 헬기가 돌아간다.")
        gunship.release_control()
        return
    state.supply.pay(0, 1)


## 날아다니는 동안 가장 가까운 착륙장을 돌아갈 곳으로 삼는다. 다른 헬기의 자리는 뺀다.
## 탄이 모자란 공격 헬기는 기지나 FOB 곁의 착륙장만 고른다.
func _choose_pad(heli: Helicopter, other: Helicopter) -> void:
    if heli.phase != Helicopter.Phase.WORKING:
        return
    var low := heli == gunship and minf(
            heli.gun_belt.share(), heli.rockets.share()) < LOW_AMMO
    var best := INF
    for pad in pads:
        if low and not sites.is_depot(pad):
            continue
        var gap := pad.distance_to(heli.target)
        if heli.manual:
            gap = pad.distance_to(heli.position)
        if pad != other.pad and gap < best:
            best = gap
            heli.pad = pad


## 헬기는 착륙장에 돌아와야 재정비가 시작된다.
func _is_home(kind: int) -> bool:
    if kind == Kind.GUNSHIP:
        return gunship.is_ready()
    if kind == Kind.AIRLIFT or kind == Kind.EVAC:
        return transport.is_ready()
    return true


func _evac_zone(point: Vector3, zones: Array[Zone]) -> Zone:
    for zone in zones:
        var near := zone.pickup().distance_to(point) < 25.0
        if zone.controlled and zone.survivors > 0:
            if near or zone.contains(point):
                return zone
    return null


func _plan_barrage(point: Vector3) -> void:
    for i in ROUNDS:
        var angle := _rng.randf_range(0.0, TAU)
        var spread := sqrt(_rng.randf()) * (RADII[Kind.ARTILLERY] - 4.0)
        _impacts.append(point
                + Vector3(sin(angle), 0.0, cos(angle)) * spread)
        _launches.append(ROUND_INTERVAL * i)
        _times.append(FLIGHT_TIME + ROUND_INTERVAL * i)


func _fire_battery(crowd: CrowdSystem, delta: float) -> void:
    for i in range(_launches.size() - 1, -1, -1):
        _launches[i] -= delta
        if _launches[i] <= 0.0:
            fired += 1
            _launches.remove_at(i)
    for i in range(_times.size() - 1, -1, -1):
        _times[i] -= delta
        if _times[i] > 0.0:
            continue
        crowd.add_strike(
                _impacts[i], _impacts[i], BLAST_RADIUS, BLAST_DAMAGE, true)
        blasts.append(_impacts[i])
        _times.remove_at(i)
        _impacts.remove_at(i)
    aim_points = _impacts
