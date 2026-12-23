class_name DirectControl
extends RefCounted
## Tab으로 고른 전차를 직접 몬다: W/S 전진·후진, A/D 회전, 마우스 조준, 좌클릭 발사.
## 나머지 전장은 그대로 돌아간다.

const START_DISTANCE: float = 55.0

var tank: Tank = null


func is_active() -> bool:
    return tank != null


func start(target: Tank, camera: RtsCamera) -> void:
    tank = target
    tank.manual = true
    tank.path.clear()
    tank.has_fire_order = false
    camera.locked = true
    camera.focus_on(tank.position, START_DISTANCE)


func stop(camera: RtsCamera) -> void:
    if tank == null:
        return
    tank.manual = false
    tank.throttle = 0.0
    tank.steer = 0.0
    tank.trigger = false
    tank = null
    camera.locked = false


func update(camera: RtsCamera, mouse: Vector2) -> void:
    if tank == null:
        return
    tank.throttle = _axis(KEY_S, KEY_W)
    tank.steer = _axis(KEY_D, KEY_A)
    tank.manual_aim = camera.ground_point(mouse)
    camera.follow(tank.position + tank.forward() * 6.0)


func _axis(negative: Key, positive: Key) -> float:
    var value := 0.0
    if Input.is_physical_key_pressed(negative):
        value -= 1.0
    if Input.is_physical_key_pressed(positive):
        value += 1.0
    return value
