class_name DirectControl
extends RefCounted
## 전차나 공격 헬기를 직접 몬다. 나머지 전장은 그대로 돌아간다.
## W/S 전진·후진, A/D 회전, 마우스 조준, 좌클릭 발사(전차 주포, 헬기 기관포),
## 우클릭 로켓(헬기).

const TANK_DISTANCE: float = 55.0
const HELI_DISTANCE: float = 125.0
const HELI_LEAD: float = 14.0  # 헬기는 앞쪽이 더 보이게 한다

var tank: Tank = null
var heli: Helicopter = null


func is_active() -> bool:
    return tank != null or heli != null


func start(target: Tank, camera: RtsCamera) -> void:
    stop(camera)
    tank = target
    tank.manual = true
    tank.path.clear()
    tank.has_fire_order = false
    camera.locked = true
    camera.focus_on(tank.position, TANK_DISTANCE)


## 조종간은 FireSupport.take_gunship이 이미 넘겨준 상태다.
func start_heli(target: Helicopter, camera: RtsCamera) -> void:
    stop(camera)
    heli = target
    camera.locked = true
    camera.focus_at(heli.position, HELI_DISTANCE)


func stop(camera: RtsCamera) -> void:
    if tank != null:
        tank.manual = false
        tank.throttle = 0.0
        tank.steer = 0.0
        tank.trigger = false
        tank = null
    if heli != null:
        if heli.manual:
            heli.release_control()
        heli = null
    camera.locked = false


## 마우스 단추. 전차는 우클릭을 쓰지 않는다.
func press(button: MouseButton, pressed: bool) -> void:
    if tank != null and button == MOUSE_BUTTON_LEFT:
        tank.trigger = pressed
    if heli != null and button == MOUSE_BUTTON_LEFT:
        heli.trigger = pressed
    if heli != null and button == MOUSE_BUTTON_RIGHT:
        heli.rocket_trigger = pressed


func update(camera: RtsCamera, mouse: Vector2) -> void:
    if heli != null and not heli.manual:
        stop(camera)  # 연료가 떨어져 헬기가 스스로 돌아간다
    if tank != null:
        tank.throttle = _axis(KEY_S, KEY_W)
        tank.steer = _axis(KEY_D, KEY_A)
        tank.manual_aim = camera.ground_point(mouse)
        camera.follow(tank.position + tank.forward() * 6.0)
    elif heli != null:
        heli.throttle = _axis(KEY_S, KEY_W)
        heli.steer = _axis(KEY_D, KEY_A)
        heli.manual_aim = camera.ground_point(mouse)
        var ahead := Vector3(sin(heli.heading), 0.0, cos(heli.heading))
        # 높이 뜬 헬기는 화면에서 먼 땅과 겹쳐 보이므로 그 땅을 본다.
        var view := Vector3(-sin(camera.yaw), 0.0, -cos(camera.yaw))
        var shift := heli.position.y / tan(camera.pitch())
        camera.follow(heli.position + ahead * HELI_LEAD + view * shift)


func _axis(negative: Key, positive: Key) -> float:
    var value := 0.0
    if Input.is_physical_key_pressed(negative):
        value -= 1.0
    if Input.is_physical_key_pressed(positive):
        value += 1.0
    return value
