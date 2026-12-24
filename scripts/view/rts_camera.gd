class_name RtsCamera
extends Camera3D
## 전략 카메라.
## WASD/방향키 또는 휠 버튼 드래그: 이동, Q/E: 회전, 휠: 커서 쪽으로 확대.
## 가까이 갈수록 비스듬히, 멀어질수록 위에서 내려다본다.

const FOV_DEGREES: float = 36.0
const MIN_DISTANCE: float = 4.0
const MAX_DISTANCE: float = 1700.0
const PITCH_DISTANCE: float = 560.0  # 이보다 멀면 더 눕거나 서지 않는다
const NEAR_RATIO: float = 0.03
const NEAR_PITCH: float = deg_to_rad(32.0)
const FAR_PITCH: float = deg_to_rad(64.0)
const ZOOM_STEP: float = 0.82
const SMOOTHING: float = 14.0
const PAN_SPEED: float = 0.8
const ROTATE_SPEED: float = 1.6
const BOUNDS := Scenario.AREA
const SHAKE_TIME: float = 0.6
const SHAKE_RANGE: float = 220.0  # 화면 가운데에서 이보다 먼 폭발은 흔들지 않는다
const SHAKE_SIZE: float = 0.012  # 보는 거리에 대한 흔들림 폭의 비율

var focus := Vector3(10.0, 0.0, 0.0)
var distance: float = 150.0
var yaw: float = 0.0
# 유닛을 직접 조종하는 동안에는 방향키로 화면을 움직이지 않는다.
var locked: bool = false

var _goal_focus := focus
var _goal_distance: float = distance
var _goal_yaw: float = yaw
var _dragging: bool = false
var _shake: float = 0.0


func _ready() -> void:
    fov = FOV_DEGREES
    _apply()


## 지정한 곳을 화면 가운데로 옮긴다. 너무 멀리 있으면 조금 다가간다.
func focus_on(point: Vector3, max_distance: float = 120.0) -> void:
    _goal_focus = _clamp_focus(Vector3(point.x, 0.0, point.z))
    _goal_distance = minf(_goal_distance, max_distance)


## 지정한 곳을 정해진 거리에서 본다.
func focus_at(point: Vector3, exact_distance: float) -> void:
    _goal_focus = _clamp_focus(Vector3(point.x, 0.0, point.z))
    _goal_distance = exact_distance


## 움직이는 유닛을 화면 가운데에 붙잡아 둔다.
func follow(point: Vector3) -> void:
    _goal_focus = _clamp_focus(Vector3(point.x, 0.0, point.z))


## 부드럽게 옮기지 않고 바로 그 자리에 선다(스크린샷, 테스트용).
func snap_to(point: Vector3, new_distance: float, new_yaw: float = 0.0) -> void:
    focus = _clamp_focus(Vector3(point.x, 0.0, point.z))
    distance = clampf(new_distance, MIN_DISTANCE, MAX_DISTANCE)
    yaw = new_yaw
    _goal_focus = focus
    _goal_distance = distance
    _goal_yaw = yaw
    _apply()


## 폭발에 화면이 흔들린다. 멀거나 높이서 볼수록 약하다.
func shake(at: Vector3, strength: float) -> void:
    var near_share := 1.0 - focus.distance_to(at) / SHAKE_RANGE
    var zoom_share := clampf(1.3 - distance / 300.0, 0.0, 1.0)
    _shake = maxf(_shake, strength * maxf(0.0, near_share) * zoom_share)


func ground_point(screen_position: Vector2) -> Vector3:
    var origin := project_ray_origin(screen_position)
    var normal := project_ray_normal(screen_position)
    if absf(normal.y) < 0.0001:
        return focus
    return origin + normal * (-origin.y / normal.y)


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
    if direction != Vector2.ZERO and not locked:
        _pan(direction.normalized() * _goal_distance * PAN_SPEED * delta)
    if _held(KEY_Q) and not locked:
        _goal_yaw -= ROTATE_SPEED * delta
    if _held(KEY_E) and not locked:
        _goal_yaw += ROTATE_SPEED * delta

    var blend := 1.0 - exp(-SMOOTHING * delta)
    focus = focus.lerp(_goal_focus, blend)
    distance = lerpf(distance, _goal_distance, blend)
    yaw = lerpf(yaw, _goal_yaw, blend)
    _apply()
    _shake = maxf(0.0, _shake - delta / SHAKE_TIME)
    var sway := _shake * distance * SHAKE_SIZE
    h_offset = randf_range(-sway, sway)
    v_offset = randf_range(-sway, sway)


func _unhandled_input(event: InputEvent) -> void:
    var motion := event as InputEventMouseMotion
    if motion != null and _dragging:
        _pan(-motion.relative * _meters_per_pixel())
        return

    var button := event as InputEventMouseButton
    if button == null:
        return
    if button.button_index == MOUSE_BUTTON_MIDDLE:
        _dragging = button.pressed
    elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
        _zoom_toward(button.position, ZOOM_STEP)
    elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
        _zoom_toward(button.position, 1.0 / ZOOM_STEP)


## 커서가 가리키는 땅이 화면에서 제자리에 머물도록 확대한다.
func _zoom_toward(screen_position: Vector2, ratio: float) -> void:
    var new_distance := clampf(
            _goal_distance * ratio, MIN_DISTANCE, MAX_DISTANCE)
    var applied := new_distance / _goal_distance
    var point := ground_point(screen_position)
    point.y = 0.0
    _goal_focus = _clamp_focus(point + (_goal_focus - point) * applied)
    _goal_distance = new_distance


## screen_step: 화면 기준 이동량(x 오른쪽, y 아래쪽), 단위는 미터.
func _pan(screen_step: Vector2) -> void:
    var right := Vector3(cos(_goal_yaw), 0.0, -sin(_goal_yaw))
    var down := Vector3(sin(_goal_yaw), 0.0, cos(_goal_yaw))
    _goal_focus = _clamp_focus(
            _goal_focus + right * screen_step.x + down * screen_step.y)


func _meters_per_pixel() -> float:
    var height := get_viewport().get_visible_rect().size.y
    return 2.0 * distance * tan(deg_to_rad(fov) * 0.5) / maxf(1.0, height)


func _clamp_focus(point: Vector3) -> Vector3:
    point.x = clampf(point.x, BOUNDS.position.x, BOUNDS.end.x)
    point.z = clampf(point.z, BOUNDS.position.y, BOUNDS.end.y)
    return point


func pitch() -> float:
    var t := inverse_lerp(
            log(MIN_DISTANCE), log(PITCH_DISTANCE), log(distance))
    return lerpf(NEAR_PITCH, FAR_PITCH, clampf(t, 0.0, 1.0))


func _apply() -> void:
    var tilt := pitch()
    var back := Vector3(
            sin(yaw) * cos(tilt), sin(tilt), cos(yaw) * cos(tilt))
    position = focus + back * distance
    # near가 작으면 멀리서 깊이 정밀도가 모자라 도로와 바닥이 겹쳐 깨진다.
    near = distance * NEAR_RATIO
    # 가까이서는 땅이 아니라 병사 가슴께를 본다.
    var look_height := lerpf(1.2, 0.0, clampf(distance / 40.0, 0.0, 1.0))
    look_at(focus + Vector3.UP * look_height)


func _held(key: Key) -> bool:
    return Input.is_physical_key_pressed(key)
