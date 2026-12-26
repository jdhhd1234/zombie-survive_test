class_name TankForce
extends RefCounted
## 플레이어의 전차들: 이동 명령의 경로와 자리, 서로 겹치지 않게 하기.

# 보병 길찾기보다 이만큼 더 넓게 장애물을 피한다(차체 폭의 절반 남짓).
const CLEARANCE: float = 1.4
const SPACING: float = 9.0
const APART: float = 7.0
const PUSH_SPEED: float = 2.0
const PATH_STEP: float = 1.0
const GOAL_SEARCH: float = 24.0
# 이만큼 제자리걸음을 하면 막힌 것으로 보고, 목적지 근처면 멈추고 멀면 길을 새로 찾는다
const STUCK_TIME: float = 6.0
const STUCK_RADIUS: float = 2.0
# 정비: 기지 안에서 저절로, 밖에서는 곁의 공병과 공병차량이 고친다(초당 내구도)
const BASE_REPAIR: float = 18.0
const ENGINEER_REPAIR: float = 5.0
const REPAIR_RANGE: float = 9.0
const REPAIR_VEHICLE_RANGE: float = 15.0

var tanks: Array[Tank] = []
# 전차 폭으로 부풀린 장애물만 담은 길찾기 지도. 유닛은 넣지 않는다.
var nav := CrowdSystem.new()

var _stuck: PackedFloat32Array = []  # 전차마다 제자리걸음한 시간
var _anchors: PackedVector3Array = []  # 제자리걸음을 재기 시작한 자리


func setup(list: Array[Tank]) -> void:
    tanks = list
    _stuck.resize(tanks.size())
    _anchors.resize(tanks.size())


func add(tank: Tank) -> void:
    # 출고 자리에 다른 차가 서 있으면 가까운 빈자리에 세운다.
    var taken: PackedVector3Array = []
    for other in tanks:
        taken.append(other.position)
    tank.position = _free_spot(tank.position, taken)
    tanks.append(tank)
    _stuck.append(0.0)
    _anchors.append(tank.position)


## 부서진 차를 목록에서 뺀다. 뒤 차들의 번호가 하나씩 당겨진다.
func remove(id: int) -> void:
    tanks.remove_at(id)
    _stuck.remove_at(id)
    _anchors.remove_at(id)


## 좀비가 노리는 차체 상자들. CrowdSystem.set_vehicles에 넘긴다.
func bodies() -> PackedFloat32Array:
    var boxes: PackedFloat32Array = []
    for tank in tanks:
        boxes.append_array(tank.body())
    return boxes


## 이번 전투 단계에 받은 피해를 빼고, 부서진 차들을 돌려준다.
## set_vehicles를 부른 뒤로 목록이 바뀌지 않았어야 한다.
func take_damage(crowd: CrowdSystem) -> Array[Tank]:
    var bites := crowd.get_vehicle_bites()
    var blasts := crowd.get_vehicle_blasts()
    var lost: Array[Tank] = []
    for i in mini(tanks.size(), bites.size()):
        tanks[i].health -= bites[i] * tanks[i].spec.bite_share + blasts[i]
        if tanks[i].health <= 0.0:
            lost.append(tanks[i])
    return lost


## Construction.step이 working을 끈 뒤에 부른다.
func repair(squads: Array[Squad], base: Rect2, delta: float) -> void:
    for tank in tanks:
        tank.mended = false
        if tank.health >= tank.spec.health:
            continue
        var rate := 0.0
        if base.has_point(Vector2(tank.position.x, tank.position.z)):
            rate = BASE_REPAIR
        for squad in squads:
            if (squad.kind == Balance.KIND_ENGINEER and squad.soldiers > 0
                    and squad.carrier == null and not squad.moving
                    and squad.position.distance_to(tank.position)
                    < REPAIR_RANGE):
                rate += ENGINEER_REPAIR
        rate += _help_from_vehicles(tank)
        tank.mended = rate > 0.0
        tank.health = minf(tank.spec.health, tank.health + rate * delta)


## 멈춰 선 공병차량이 곁의 차를 고친다. 자기 자신은 고치지 못한다.
func _help_from_vehicles(tank: Tank) -> float:
    var rate := 0.0
    for helper in tanks:
        if (helper == tank or helper.spec.repair_rate <= 0.0
                or helper.is_moving() or helper.manual):
            continue
        var gap := helper.position.distance_to(tank.position)
        if gap < REPAIR_VEHICLE_RANGE:
            rate += helper.spec.repair_rate
            helper.working = true
            helper.work_point = tank.position
    return rate


## 기지나 완공한 FOB에 있는 차의 탄을 채우고, 탄이 떨어진 차를 알린다.
func rearm(state: GameState, sites: Construction, delta: float) -> void:
    for tank in tanks:
        if sites.is_depot(tank.position):
            tank.cannon.refill(state.supply, delta)
            tank.belt.refill(state.supply, delta)
        var out := (tank.spec.has_cannon and tank.cannon.is_empty()
                or tank.belt.is_empty())
        if not tank.spec.armed:
            continue
        if out and not tank.dry:
            state.notify("%s 탄약 소진. 기지나 FOB로 보내라."
                    % tank.spec.display_name)
        tank.dry = out


## 시체와 부딪히는 차체들. CorpseView.push에 넘긴다.
func pushers() -> PackedFloat32Array:
    var boxes: PackedFloat32Array = []
    for tank in tanks:
        boxes.append_array(tank.body())
        boxes.append(tank.speed)
    return boxes


func move(delta: float) -> void:
    var before: PackedVector3Array = []
    for tank in tanks:
        before.append(tank.position)
        tank.move(delta)
        _keep_off_walls(tank)
    for i in tanks.size():
        for j in range(i + 1, tanks.size()):
            _push_apart(tanks[i], tanks[j], delta)
            _separate_hulls(tanks[i], tanks[j])
    if delta <= 0.0:
        return
    for i in tanks.size():
        # 막혀서 못 간 만큼 속도도 잃는다.
        var gone := (tanks[i].position - before[i]).dot(tanks[i].forward())
        var pace := absf(gone) / delta
        tanks[i].speed = clampf(tanks[i].speed, -pace, pace)
        _stuck[i] += delta
        var strayed := tanks[i].position.distance_to(_anchors[i])
        if strayed > STUCK_RADIUS or tanks[i].path.is_empty():
            _stuck[i] = 0.0
            _anchors[i] = tanks[i].position
        elif _stuck[i] > STUCK_TIME:
            _stuck[i] = 0.0
            _give_way(tanks[i])


func _give_way(tank: Tank) -> void:
    var goal := tank.path[-1]
    tank.path.clear()
    if goal.distance_to(tank.position) > GOAL_SEARCH:
        tank.path = _route(tank.position, goal)


## 차체의 앞, 가운데, 뒤가 벽에 걸리면 걸린 만큼 밀어낸다.
## nav가 이미 CLEARANCE만큼 부풀어 있어 유닛 크기의 원만 밀면 된다.
func _keep_off_walls(tank: Tank) -> void:
    for offset in tank.hull_offsets():
        var spot := tank.position + tank.forward() * offset
        tank.position += nav.push_out(spot) - spot


func _separate_hulls(a: Tank, b: Tank) -> void:
    var room := (a.spec.hull_width + b.spec.hull_width) * 0.5
    for from in a.hull_offsets():
        for to in b.hull_offsets():
            var gap := (b.position + b.forward() * to
                    - a.position - a.forward() * from)
            var distance := gap.length()
            if distance >= room or distance < 0.01:
                continue
            var step := gap / distance * (room - distance) * 0.5
            a.position -= step
            b.position += step
    _keep_off_walls(a)
    _keep_off_walls(b)


func fight(crowd: CrowdSystem, delta: float) -> void:
    for tank in tanks:
        tank.fight(crowd, delta)


func order_move(ids: Array[int], point: Vector3) -> void:
    if ids.is_empty():
        return
    var center := Vector3.ZERO
    for id in ids:
        center += tanks[id].position / ids.size()
    var ahead := (point - center).normalized()
    var side := Vector3(ahead.z, 0.0, -ahead.x)
    # 지금 왼쪽에 있는 전차가 왼쪽 자리로 가야 서로 엇갈리지 않는다.
    var order := ids.duplicate()
    order.sort_custom(func(a: int, b: int) -> bool:
        return tanks[a].position.dot(side) < tanks[b].position.dot(side))
    var goals: PackedVector3Array = []
    for slot in order.size():
        var tank := tanks[order[slot]]
        var lateral := (slot - (order.size() - 1) * 0.5) * SPACING
        var goal := _free_spot(point + side * lateral, goals)
        goals.append(goal)
        tank.path = _route(tank.position, goal)


## 한 대라도 쏠 수 있으면 true
func order_fire(ids: Array[int], point: Vector3) -> bool:
    var accepted := false
    for id in ids:
        if tanks[id].order_fire(point):
            accepted = true
    return accepted


## 막히지 않고, 다른 전차가 갈 자리(goals)와도 떨어진 가장 가까운 자리
func _free_spot(point: Vector3, goals: PackedVector3Array) -> Vector3:
    var radius := 0.0
    while radius <= GOAL_SEARCH:
        for i in 12:
            var angle := TAU * i / 12.0
            var spot := point + Vector3(sin(angle), 0.0, cos(angle)) * radius
            var is_open := not nav.is_nav_blocked(spot)
            for goal in goals:
                is_open = is_open and goal.distance_to(spot) > APART
            if is_open:
                return spot
        radius += 2.0
    return point


## 길이 완전히 막혀 있으면 막힌 곳 바로 앞까지만 간다.
func _route(from: Vector3, to: Vector3) -> PackedVector3Array:
    var route: PackedVector3Array = []
    var last := from
    var was_free := not nav.is_nav_blocked(from)
    var clear := from  # 마지막으로 지나온 빈 자리
    for point in nav.find_path(from, to):
        var steps := maxi(1, ceili(last.distance_to(point) / PATH_STEP))
        for step in range(1, steps + 1):
            var spot := last.lerp(point, float(step) / steps)
            if not nav.is_nav_blocked(spot):
                was_free = true
                clear = spot
            elif was_free and _is_wall(spot):
                # 벽 안에 찍힌 점은 버리고 마지막 빈 자리에서 끝낸다.
                while (not route.is_empty()
                        and nav.is_nav_blocked(route[-1])):
                    route.remove_at(route.size() - 1)
                route.append(clear)
                return route
        route.append(point)
        last = point
    return route


## 모서리를 스친 것이 아니라 둘레까지 막힌 자리인지 본다.
func _is_wall(spot: Vector3) -> bool:
    for offset: Vector3 in [
        Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK,
    ]:
        if not nav.is_nav_blocked(spot + offset * 2.0):
            return false
    return true


func _push_apart(a: Tank, b: Tank, delta: float) -> void:
    var gap := b.position - a.position
    if gap.length() >= APART or gap.length() < 0.01:
        return
    var step := gap.normalized() * PUSH_SPEED * delta
    if not nav.is_nav_blocked(a.position - step):
        a.position -= step
    if not nav.is_nav_blocked(b.position + step):
        b.position += step
