class_name FireSupport
extends RefCounted
## 플레이어가 부르는 지원: 포격, 공격 헬기, 공중 강습, 생존자 구조.
## 물자를 쓰고, 포대와 헬기는 다시 준비될 때까지 기다려야 한다.
## 헬기는 착륙장 하나에 한 대씩 두며, 헬기착륙장을 지어 늘린다.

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

var battery_wait: float = 0.0  # 포대가 다시 쏠 수 있을 때까지
var gunships: Array[Helicopter] = [
    Helicopter.new(Scenario.GUNSHIP_PAD, 11, true),
]
var transports: Array[Helicopter] = [
    Helicopter.new(Scenario.TRANSPORT_PAD, 12, false),
]
var blasts: PackedVector3Array = []  # 이번에 터진 포탄. 표현 쪽이 읽고 비운다
var fired: int = 0  # 이번에 쏜 포 수. 표현 쪽이 읽고 비운다
var aim_points: PackedVector3Array = []  # 포격이 진행 중인 곳
# 헬기가 돌아와 앉을 수 있는 곳. 헬기착륙장을 지으면 늘어난다
var pads: Array[Vector3] = [Scenario.GUNSHIP_PAD, Scenario.TRANSPORT_PAD]

var sites := Construction.new()  # 탄약을 채울 FOB를 찾는다. main이 바꿔 넣는다

var _squads: Array[Squad] = []
var _reserves: Array[Squad] = []
var _recruited: int = 0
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


## 공격 헬기 다음에 수송 헬기. 화면의 카드도 이 순서다.
func helis() -> Array[Helicopter]:
    var all: Array[Helicopter] = []
    all.append_array(gunships)
    all.append_array(transports)
    return all


## 빈 착륙장에 헬기를 더한다. 빈 곳이 없으면 null이다.
func add_heli(attack: bool) -> Helicopter:
    var taken: Array[Vector3] = []
    for heli in helis():
        taken.append(heli.pad)
    for pad in pads:
        if pad in taken:
            continue
        var heli := Helicopter.new(pad, 13 + taken.size(), attack)
        if attack:
            gunships.append(heli)
        else:
            transports.append(heli)
        return heli
    return null


func open_pads() -> int:
    return pads.size() - gunships.size() - transports.size()


## 공격 헬기의 조종간을 잡는다. 땅에 있으면 출격 비용을 낸다. 거절되면 이유를 돌려준다.
func take_gunship(heli: Helicopter, supply: Supply) -> String:
    var reason := _launch(heli, supply)
    if reason.is_empty():
        heli.take_control()
    return reason


## 공격 헬기를 point로 보낸다. 가는 길에도, 닿은 뒤에도 스스로 싸운다.
func order_move(heli: Helicopter, point: Vector3, supply: Supply) -> String:
    var reason := _launch(heli, supply)
    if reason.is_empty():
        heli.patrol(point)
    return reason


## 땅에 있으면 출격 비용을 내고 띄운다. 이미 떠 있으면 아무것도 하지 않는다.
func _launch(heli: Helicopter, supply: Supply) -> String:
    if not heli.is_ready():
        return ""
    var reason := _heli_blocker(heli)
    if not reason.is_empty():
        return reason
    if not supply.can_pay(0, FUEL_COSTS[Kind.GUNSHIP]):
        return "물자 부족"
    supply.pay(0, FUEL_COSTS[Kind.GUNSHIP])
    heli.rest = COOLDOWNS[Kind.GUNSHIP]
    heli.burn = 0.0
    return ""


## 이 헬기가 지금 뜰 수 없는 이유
func _heli_blocker(heli: Helicopter) -> String:
    if not heli.is_ready():
        return "작전 중"
    if heli.attack and heli.is_dry():
        return "탄약 없음"
    if heli.rest > 0.0:
        return "재정비 %d초" % ceili(heli.rest)
    return ""


## 이 지원을 맡을 헬기들. 포격이면 비어 있다.
func _fleet(kind: Kind) -> Array[Helicopter]:
    if kind == Kind.GUNSHIP:
        return gunships
    if kind == Kind.AIRLIFT or kind == Kind.EVAC:
        return transports
    return []


## 지금 뜰 수 있는 헬기. 없으면 null이다.
func ready_heli(kind: Kind) -> Helicopter:
    for heli in _fleet(kind):
        if _heli_blocker(heli).is_empty():
            return heli
    return null


## 부를 수 없으면 이유를, 부를 수 있으면 빈 문자열을 돌려준다.
func blocker(kind: Kind, supply: Supply) -> String:
    if kind == Kind.ARTILLERY and battery_wait > 0.0:
        return "재정비 %d초" % ceili(battery_wait)
    var fleet := _fleet(kind)
    if not fleet.is_empty() and ready_heli(kind) == null:
        # 여러 대면 가장 먼저 준비될 한 대의 사정을 알린다.
        var next := fleet[0]
        for heli in fleet:
            if heli.is_ready() and (
                    not next.is_ready() or heli.rest < next.rest):
                next = heli
        return _heli_blocker(next)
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
    var heli := ready_heli(kind)
    match kind:
        Kind.ARTILLERY:
            _plan_barrage(point)
            battery_wait = COOLDOWNS[kind]
        Kind.GUNSHIP:
            heli.dispatch(Helicopter.Mission.GUNSHIP, point)
        Kind.AIRLIFT:
            if crowd.is_nav_blocked(point):
                return "건물 위에는 내릴 수 없다"
            for i in mini(Scenario.RESERVE_TEAM_SIZE, _reserves.size()):
                heli.troops.append(_reserves.pop_front())
            heli.dispatch(Helicopter.Mission.AIRLIFT, point)
        Kind.EVAC:
            var zone := _evac_zone(point, zones)
            if zone == null:
                return "생존자가 남은 구역을 골라야 한다"
            if zone.refuge != null:
                return "대피소로 걸어가는 중이다"
            heli.zone = zone
            heli.dispatch(Helicopter.Mission.EVAC, zone.pickup())
    supply.pay(SHELL_COSTS[kind], FUEL_COSTS[kind])
    if heli != null:
        heli.rest = COOLDOWNS[kind]
    return ""


func move(delta: float) -> void:
    for heli in helis():
        _choose_pad(heli)
        heli.move(delta)


func step(state: GameState, crowd: CrowdSystem, delta: float) -> void:
    battery_wait = maxf(0.0, battery_wait - delta)
    _recruit(state)
    _fire_battery(crowd, delta)
    for heli in helis():
        if heli.is_ready():
            # 헬기는 착륙장에 돌아와야 재정비가 시작된다.
            heli.rest = maxf(0.0, heli.rest - delta)
            if heli.attack and sites.is_depot(heli.pad):
                heli.rearm(state.supply, delta)
        _burn_fuel(heli, state, delta)
        heli.work(state, crowd, delta)
        heli.strike(crowd, delta)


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


func _burn_fuel(
        heli: Helicopter, state: GameState, delta: float
) -> void:
    if not heli.burns_fuel():
        return
    if heli.mission == Helicopter.Mission.PATROL and heli.is_dry():
        state.alert("탄을 다 써서 공격 헬기가 돌아간다.")
        heli.go_home()
        return
    heli.burn += delta
    if heli.burn < BURN_INTERVAL:
        return
    heli.burn -= BURN_INTERVAL
    if state.supply.fuel <= 0:
        state.alert("연료가 떨어져 공격 헬기가 돌아간다.")
        if heli.manual:
            heli.release_control()
        heli.go_home()
        return
    state.supply.pay(0, 1)


## 날아다니는 동안 가장 가까운 착륙장을 돌아갈 곳으로 삼는다. 다른 헬기의 자리는 뺀다.
## 탄이 모자란 공격 헬기는 기지나 FOB 곁의 착륙장만 고른다.
func _choose_pad(heli: Helicopter) -> void:
    if heli.phase != Helicopter.Phase.WORKING:
        return
    var taken: Array[Vector3] = []
    for other in helis():
        if other != heli:
            taken.append(other.pad)
    var low := heli.attack and minf(
            heli.gun_belt.share(), heli.rockets.share()) < LOW_AMMO
    var best := INF
    for pad in pads:
        if low and not sites.is_depot(pad):
            continue
        var gap := pad.distance_to(heli.target)
        if heli.manual or heli.mission == Helicopter.Mission.PATROL:
            gap = pad.distance_to(heli.position)
        if not pad in taken and gap < best:
            best = gap
            heli.pad = pad


## 통제하지 못한 구역에서도 착륙지만 비어 있으면 숨은 생존자를 태운다.
func _evac_zone(point: Vector3, zones: Array[Zone]) -> Zone:
    for zone in zones:
        var near := zone.pickup().distance_to(point) < 25.0
        if zone.survivors > 0:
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
