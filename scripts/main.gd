extends Node3D
## 게임 진행: 시간, 규칙 실행, 입력, 화면 갱신을 연결한다.

const SELECT_RADIUS: float = 15.0
const MAX_STEPS_PER_FRAME: int = 20

var state: GameState
var zones: Array[Zone]
var squads: Array[Squad]
var crowd: CrowdSystem
var speed: float = 1.0
var selected: int = -1

var _battle := BattleRules.new()
var _daily := DailyRules.new()
var _step_time: float = 0.0

@onready var camera: RtsCamera = $Camera
@onready var sun: DirectionalLight3D = $Sun
@onready var world: WorldView = $World
@onready var crowd_view: CrowdView = $Crowd
@onready var markers: SquadMarkers = $Markers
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
    hud.setup(squads)
    hud.squad_pressed.connect(_select_squad)
    hud.speed_pressed.connect(_set_speed)
    state.message.connect(hud.add_message)
    state.notify("포트 브래넌 기지. 병력 400명으로 도시를 되찾아야 한다.")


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
    world.refresh(zones)
    markers.refresh(squads, crowd, selected)
    var mouse := get_viewport().get_mouse_position()
    hud.refresh(state, squads, selected,
            _zone_at(camera.ground_point(mouse)), speed)


func _advance(sim_delta: float) -> void:
    crowd.update(sim_delta)
    _step_time = minf(_step_time + sim_delta,
            Balance.SIM_STEP * MAX_STEPS_PER_FRAME)
    while _step_time >= Balance.SIM_STEP:
        _step_time -= Balance.SIM_STEP
        _battle.step(state, zones, squads, crowd, Balance.SIM_STEP)

    state.day_time += sim_delta
    if state.day_time >= Balance.DAY_LENGTH:
        state.day_time -= Balance.DAY_LENGTH
        _daily.end_day(state, zones, squads, crowd)


func _unhandled_input(event: InputEvent) -> void:
    var button := event as InputEventMouseButton
    if button != null and button.pressed:
        var point := camera.ground_point(button.position)
        if button.button_index == MOUSE_BUTTON_LEFT:
            _select_at(point)
        elif button.button_index == MOUSE_BUTTON_RIGHT:
            _order_move(point)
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
            selected = -1
        KEY_R:
            if not state.outcome.is_empty():
                get_tree().reload_current_scene()


func _select_at(point: Vector3) -> void:
    selected = -1
    var best := SELECT_RADIUS
    for squad in squads:
        if squad.soldiers == 0:
            continue
        var distance := crowd.get_group_center(squad.id).distance_to(point)
        if distance < best:
            best = distance
            selected = squad.id


func _select_squad(squad_id: int) -> void:
    if selected == squad_id:
        selected = -1
    else:
        selected = squad_id


func _order_move(point: Vector3) -> void:
    if selected < 0 or not state.outcome.is_empty():
        return
    point.x = clampf(point.x, -55.0, 465.0)
    point.z = clampf(point.z, -100.0, 100.0)
    # 좀비가 남은 구역을 찍으면 그 구역을 확보하라는 명령이다.
    var zone := _zone_at(point)
    if zone != null and zone.zombies > 0:
        crowd.set_group_order(
                selected, zone.center(), Scenario.ZONE_SIZE * 0.5)
        return
    crowd.set_group_target(selected, point)


func _set_speed(value: float) -> void:
    speed = value


func _zone_at(point: Vector3) -> Zone:
    for zone in zones:
        if zone.contains(point):
            return zone
    return null
