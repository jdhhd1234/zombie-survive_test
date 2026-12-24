class_name Transport
extends RefCounted
## 장갑차의 병력 수송: 걸어와 타고, 내리고, 부서진 차에서 빠져나온다.
## 탄 병사는 전장(CrowdSystem)에서 빠지고 Squad.carrier가 그 차를 가리킨다.

const BOARD_RANGE: float = 3.5  # 차체 끝에서 이만큼 안이면 탄다
const CHASE_GAP: float = 4.0  # 차가 이만큼 움직이면 다시 따라간다
const ROW_SIZE: int = 4
const SEAT_SPACING: float = 1.8
const SURVIVAL: float = 0.5  # 부서진 차에서 살아 나오는 비율

var _boarding: Dictionary = {}  # 병사 id -> 타려는 차
var _targets: Dictionary = {}  # 병사 id -> 마지막으로 보낸 자리
var _rng := RandomNumberGenerator.new()


func _init() -> void:
    _rng.seed = 12


## 빈자리만큼 태우러 보낸다. 보낸 수를 돌려준다.
func order_board(
        ids: Array[int], vehicle: Tank, squads: Array[Squad],
        crowd: CrowdSystem
) -> int:
    var free := vehicle.spec.seats - vehicle.passengers.size()
    for id: int in _boarding:
        if _boarding[id] == vehicle and not id in ids:
            free -= 1
    var sent := 0
    var order := ids.duplicate()
    order.sort_custom(func(a: int, b: int) -> bool:
        return (squads[a].position.distance_squared_to(vehicle.position)
                < squads[b].position.distance_squared_to(vehicle.position)))
    for id: int in order:
        if sent >= free:
            break
        if squads[id].soldiers == 0 or squads[id].carrier != null:
            continue
        _boarding[id] = vehicle
        _send(id, vehicle, crowd)
        sent += 1
    return sent


## 다른 명령을 받은 병사는 타러 가던 것을 그만둔다.
func cancel(ids: Array[int]) -> void:
    for id in ids:
        _boarding.erase(id)
        _targets.erase(id)


func step(squads: Array[Squad], crowd: CrowdSystem) -> void:
    for id: int in _boarding.keys():
        var vehicle: Tank = _boarding[id]
        var full := vehicle.passengers.size() >= vehicle.spec.seats
        if squads[id].soldiers == 0 or vehicle.health <= 0.0 or full:
            cancel([id])
            continue
        var reach := vehicle.spec.hull_length * 0.5 + BOARD_RANGE
        var at := crowd.get_group_center(id)
        if at.distance_to(vehicle.position) > reach:
            if vehicle.position.distance_to(_targets[id]) > CHASE_GAP:
                _send(id, vehicle, crowd)
            continue
        cancel([id])
        if crowd.remove_units(id, 1) == 1:
            squads[id].carrier = vehicle
            vehicle.passengers.append(squads[id])


## 모두 차 뒤로 내린다. 내린 수를 돌려준다.
func unload(vehicle: Tank, crowd: CrowdSystem) -> int:
    var count := vehicle.passengers.size()
    var back := -vehicle.forward()
    var side := Vector3(back.z, 0.0, -back.x)
    var ramp := (vehicle.position
            + back * (vehicle.spec.hull_length * 0.5 + 1.2))
    for i in count:
        var row := i / ROW_SIZE
        var column := i % ROW_SIZE - (ROW_SIZE - 1) * 0.5
        var spot := ramp + (back * (1.5 + row * SEAT_SPACING)
                + side * column * SEAT_SPACING)
        vehicle.passengers[i].carrier = null
        vehicle.passengers[i].deploy(crowd, crowd.push_out(ramp), spot)
    vehicle.passengers.clear()
    return count


## 차가 터지면 일부만 살아서 뛰어내린다. 죽은 병사 수를 돌려준다.
func bail_out(vehicle: Tank, crowd: CrowdSystem) -> int:
    var lost := 0
    var alive: Array[Squad] = []
    for squad in vehicle.passengers:
        if _rng.randf() < SURVIVAL:
            alive.append(squad)
            continue
        squad.carrier = null
        squad.soldiers = 0
        lost += 1
    vehicle.passengers = alive
    unload(vehicle, crowd)
    return lost


func _send(id: int, vehicle: Tank, crowd: CrowdSystem) -> void:
    _targets[id] = vehicle.position
    crowd.set_group_target(id, vehicle.position
            - vehicle.forward() * (vehicle.spec.hull_length * 0.5 + 1.0))
