class_name RtsCamera
extends Camera3D
## WASD 또는 방향키로 이동하고 마우스 휠로 확대하는 전략 카메라.

const PITCH: float = deg_to_rad(55.0)
const MIN_DISTANCE: float = 40.0
const MAX_DISTANCE: float = 480.0
const PAN_SPEED: float = 0.9
const BOUNDS := Rect2(-120.0, -170.0, 660.0, 340.0)

var focus := Vector3(160.0, 0.0, 0.0)
var distance: float = 300.0


func _ready() -> void:
    _apply()


func _process(delta: float) -> void:
    var direction := Vector2.ZERO
    if _held(KEY_W) or _held(KEY_UP):
        direction.y -= 1.0
    if _held(KEY_S) or _held(KEY_DOWN):
        direction.y += 1.0
    if _held(KEY_A) or _held(KEY_LEFT):
        direction.x -= 1.0
    if _held(KEY_D) or _held(KEY_RIGHT):
        direction.x += 1.0
    if direction == Vector2.ZERO:
        return
    var step := direction.normalized() * distance * PAN_SPEED * delta
    focus.x = clampf(focus.x + step.x, BOUNDS.position.x, BOUNDS.end.x)
    focus.z = clampf(focus.z + step.y, BOUNDS.position.y, BOUNDS.end.y)
    _apply()


func _unhandled_input(event: InputEvent) -> void:
    var button := event as InputEventMouseButton
    if button == null or not button.pressed:
        return
    if button.button_index == MOUSE_BUTTON_WHEEL_UP:
        distance = maxf(MIN_DISTANCE, distance * 0.88)
        _apply()
    elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
        distance = minf(MAX_DISTANCE, distance * 1.12)
        _apply()


func ground_point(screen_position: Vector2) -> Vector3:
    var origin := project_ray_origin(screen_position)
    var normal := project_ray_normal(screen_position)
    if absf(normal.y) < 0.0001:
        return focus
    return origin + normal * (-origin.y / normal.y)


func _apply() -> void:
    position = focus + Vector3(0.0, sin(PITCH), cos(PITCH)) * distance
    look_at(focus)


func _held(key: Key) -> bool:
    return Input.is_physical_key_pressed(key)
