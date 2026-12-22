extends Node3D
## 게임 진행: 시간, 규칙 실행, 입력, 화면 갱신을 연결한다.

const MAX_STEPS_PER_FRAME: int = 20
# 마우스를 이만큼(픽셀) 넘게 끌어야 박스 선택으로 본다.
const DRAG_THRESHOLD: float = 6.0

var state: GameState
var zones: Array[Zone]
var squads: Array[Squad]
var crowd: CrowdSystem
var speed: float = 1.0
var selection := UnitSelection.new()

var _battle := BattleRules.new()
var _daily := DailyRules.new()
var _step_time: float = 0.0
var _drag_start := Vector2.ZERO
var _drag_pressed: bool = false

@onready var camera: RtsCamera = $Camera
@onready var sun: DirectionalLight3D = $Sun
@onready var world: WorldView = $World
@onready var crowd_view: CrowdView = $Crowd
@onready var markers: SquadMarkers = $Markers
@onready var gunfire: GunfireView = $Gunfire
@onready var hud: Hud = $Ui/Hud


func _ready() -> void:
    sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
    var library := AssetLibrary.new()

    state = GameState.new(20261216)
    zones = Scenario.create_zones()
    squads = Scenario.create_squads()
    crowd = CrowdSystem.new()
    crowd.set_combat_seed(20261216)
    crowd.configure_lods(
            PackedFloat32Array(Balance.LOD_MIN_PIXELS),
            PackedInt32Array(Balance.LOD_CAPACITIES))
    spawn_units(crowd, zones, squads)

    world.build(zones, library)
    world.register_obstacles(crowd, library)
    crowd_view.setup(crowd, library)
    markers.setup(squads, library.font)
    hud.setup(squads, zones)
    hud.squad_pressed.connect(_select_squad)
    hud.speed_pressed.connect(_set_speed)
    hud.zone_pressed.connect(_focus_zone)
    state.message.connect(hud.add_message)
    state.notify("포트 브래넌 기지. 병력 20명으로 도시를 되찾아야 한다.")


static func spawn_units(
        target: CrowdSystem, zone_list: Array[Zone], squad_list: Array[Squad]
) -> void:
    for squad in squad_list:
        target.set_formation(squad.id, Balance.SOLDIER_SPEED,
                Balance.SQUAD_SPACING, false)
        target.add_units(squad.kind, squad.id,
                Scenario.squad_start(squad.id), squad.soldiers)
    target.set_formation(Balance.BASE_CIVILIAN_GROUP,
            Balance.CIVILIAN_SPEED, Balance.SQUAD_SPACING, false)
    for zone in zone_list:
        var zombie_group := Balance.ZOMBIE_GROUP_BASE + zone.id
        var civilian_group := Balance.CIVILIAN_GROUP_BASE + zone.id
        target.set_formation(zombie_group, 0.0, Balance.CROWD_SPACING, true)
        target.set_formation(civilian_group, Balance.CIVILIAN_SPEED,
                Balance.CROWD_SPACING, true)
        target.add_units(Balance.KIND_ZOMBIE, zombie_group, zone.center(),
                zone.zombies)
        target.add_units(Balance.KIND_CIVILIAN, civilian_group,
                zone.center() + Vector3(20, 0, 20), zone.civilians)


func _process(delta: float) -> void:
    if state.outcome.is_empty() and speed > 0.0:
        _advance(delta * speed)
    _drop_dead_from_selection()
    world.refresh(zones)
    markers.refresh(squads, crowd, selection)
    # 가까이 볼수록 그림자를 좁은 범위에 촘촘히 그린다.
    sun.directional_shadow_max_distance = clampf(
            camera.distance * 3.0, 80.0, 600.0)
    var mouse := get_viewport().get_mouse_position()
    hud.refresh(state, zones, squads, crowd, selection,
            _zone_at(camera.ground_point(mouse)), speed)


func _advance(sim_delta: float) -> void:
    crowd.update(sim_delta)
    _step_time = minf(_step_time + sim_delta,
            Balance.SIM_STEP * MAX_STEPS_PER_FRAME)
    while _step_time >= Balance.SIM_STEP:
        _step_time -= Balance.SIM_STEP
        _battle.step(state, zones, squads, crowd, Balance.SIM_STEP)
        gunfire.add_shots(crowd.get_shot_events())

    state.day_time += sim_delta
    if state.day_time >= Balance.DAY_LENGTH:
        state.day_time -= Balance.DAY_LENGTH
        _daily.end_day(state, zones, squads, crowd)


## 드래그 중의 움직임과 놓기는 UI 위에서 일어나도 받아야 하므로 여기서 처리한다.
func _input(event: InputEvent) -> void:
    if not _drag_pressed:
        return
    var motion := event as InputEventMouseMotion
    if motion != null:
        if _drag_start.distance_to(motion.position) > DRAG_THRESHOLD:
            hud.show_selection_box(_drag_rect(motion.position))
        return
    var button := event as InputEventMouseButton
    if button == null or button.button_index != MOUSE_BUTTON_LEFT:
        return
    if not button.pressed:
        _finish_drag(button.position)
        get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
    var button := event as InputEventMouseButton
    if button != null and button.pressed:
        if button.button_index == MOUSE_BUTTON_LEFT:
            _drag_pressed = true
            _drag_start = button.position
        elif button.button_index == MOUSE_BUTTON_RIGHT:
            _order_move(camera.ground_point(button.position))
        return

    var key := event as InputEventKey
    if key == null or not key.pressed or key.echo:
        return
    match key.physical_keycode:
        KEY_SPACE:
            if speed == 0.0:
                _set_speed(1.0)
            else:
                _set_speed(0.0)
        KEY_1:
            _set_speed(1.0)
        KEY_2:
            _set_speed(2.0)
        KEY_3:
            _set_speed(4.0)
        KEY_ESCAPE:
            selection.clear()
        KEY_R:
            if not state.outcome.is_empty():
                get_tree().reload_current_scene()


func _finish_drag(release: Vector2) -> void:
    _drag_pressed = false
    hud.hide_selection_box()
    var additive := Input.is_key_pressed(KEY_SHIFT)
    if _drag_start.distance_to(release) <= DRAG_THRESHOLD:
        selection.pick_nearest(
                camera.ground_point(release), squads, crowd, additive)
        return
    selection.pick_in_rect(
            _drag_rect(release), camera, squads, crowd, additive)


func _drag_rect(corner: Vector2) -> Rect2:
    return Rect2(_drag_start, Vector2.ZERO).expand(corner)


func _select_squad(squad_id: int) -> void:
    selection.toggle(squad_id, Input.is_key_pressed(KEY_SHIFT))
    if selection.has(squad_id):
        camera.focus_on(crowd.get_group_center(squad_id), 60.0)


func _drop_dead_from_selection() -> void:
    for squad in squads:
        if squad.soldiers == 0 and selection.has(squad.id):
            selection.ids.erase(squad.id)


func _focus_zone(zone_id: int) -> void:
    camera.focus_on(zones[zone_id].center(), 180.0)


func _order_move(point: Vector3) -> void:
    if selection.is_empty() or not state.outcome.is_empty():
        return
    var targets := selection.formation_targets(point, crowd)
    for squad_id in targets:
        var target: Vector3 = targets[squad_id]
        target.x = clampf(target.x, -55.0, 465.0)
        target.z = clampf(target.z, -100.0, 100.0)
        crowd.set_group_target(squad_id, target)


func _set_speed(value: float) -> void:
    speed = value


func _zone_at(point: Vector3) -> Zone:
    for zone in zones:
        if zone.contains(point):
            return zone
    return null
