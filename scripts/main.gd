extends Node3D
## 게임 진행: 시간, 규칙 실행, 입력, 화면 갱신을 연결한다.

const MAX_STEPS_PER_FRAME: int = 20
# 마우스를 이만큼(픽셀) 넘게 끌어야 박스 선택으로 본다.
const DRAG_THRESHOLD: float = 6.0
const SUPPORT_KEYS: Dictionary = {
    KEY_Z: FireSupport.Kind.ARTILLERY, KEY_X: FireSupport.Kind.GUNSHIP,
    KEY_C: FireSupport.Kind.AIRLIFT, KEY_V: FireSupport.Kind.EVAC,
}
const BUILD_KEYS: Dictionary = {
    KEY_5: Structure.Kind.HELIPAD, KEY_6: Structure.Kind.TANK_FACTORY,
    KEY_7: Structure.Kind.TRAINING_CAMP, KEY_8: Structure.Kind.FOB,
    KEY_9: Structure.Kind.SHELTER,
}
const PRODUCE_KEYS: Dictionary = {
    KEY_T: Production.Kind.TANK, KEY_Y: Production.Kind.EXCAVATOR,
    KEY_U: Production.Kind.RECRUITS, KEY_I: Production.Kind.STRYKER,
    KEY_O: Production.Kind.BRADLEY,
    KEY_P: Production.Kind.ENGINEER_VEHICLE,
    KEY_N: Production.Kind.GUNSHIP, KEY_0: Production.Kind.TRANSPORT,
}
const NO_SUPPORT: int = -1
const NO_JET: int = -1
const PAD_CLICK: float = 11.0  # 헬기장을 누른 것으로 보는 거리
const CAMPAIGN_SCENE: String = "res://scenes/campaign.tscn"
# 무너진 기지에서 시작부터 부서져 있는 건물의 비율
const RUINED_SHARE: float = 0.6
const HUD_INTERVAL: float = 0.1  # 분대 상태는 전체 유닛을 훑어 세므로 드물게 고친다
# 병사가 아닌 관측자의 시야 반지름
const BASE_SIGHT: float = 110.0
const ZONE_SIGHT: float = 62.0
const TANK_SIGHT: float = 90.0
const AIR_SIGHT: float = 100.0
const FOB_SIGHT: float = 110.0
const MUTANT_CORPSES: int = 150  # 특수 좀비 종류마다 남기는 시체 수
const MUTANT_RAGDOLLS: int = 16
const SOLDIER_BODY := Vector2(0.6, 0.6)  # 시체에 부딪히는 병사의 폭과 길이

# 0이면 지역의 실측 지도를 쓴다. 다른 번호면 그 번호로 지어낸 도시가 나오고
# (같은 번호면 같은 맵), -1이면 지어낸 도시를 매번 새로 고른다.
@export var map_seed: int = 0

var state: GameState
var zones: Array[Zone]
var squads: Array[Squad]
var crowd: CrowdSystem
var speed: float = 1.0
var selection := UnitSelection.new()
var tanks := TankForce.new()
var tank_selection := TankSelection.new()
var heli_selection := HeliSelection.new()
var support := FireSupport.new()
var hordes := HordeForce.new()
var direct := DirectControl.new()
var sites := Construction.new()
var production := Production.new()
var building := BuildOrder.new()
var ruins := Ruins.new()
var transport := Transport.new()
var air_force := AirForce.new()

var _battle := BattleRules.new()
var _shelters := ShelterRules.new()
var _library := AssetLibrary.new()
var _step_time: float = 0.0
var _hud_wait: float = 0.0
var _drag_start := Vector2.ZERO
var _drag_pressed: bool = false
var _ruin_view := RuinView.new()
var _mutant_corpses: Array[CorpseView] = []
var _jet_view := JetView.new()
var _pending: int = NO_SUPPORT  # 지도에서 자리를 고르는 중인 지원
var _sortie: int = NO_JET  # 표적을 고르는 중인 전투기

@onready var camera: RtsCamera = $Camera
@onready var sun: DirectionalLight3D = $Sun
@onready var world: WorldView = $World
@onready var crowd_view: CrowdView = $Crowd
@onready var markers: SquadMarkers = $Markers
@onready var gunfire: GunfireView = $Gunfire
@onready var horde: HordeView = $Horde
@onready var tank_view: TankView = $Tanks
@onready var air_view: AirView = $Air
@onready var structure_view: StructureView = $Structures
@onready var blood: BloodView = $Blood
@onready var corpses: CorpseView = $Corpses
@onready var sound: BattleSound = $Sound
@onready var vision_view: VisionView = $Vision
@onready var ops_map: OpsMap = $Ui/Map
@onready var hud: Hud = $Ui/Hud


func _ready() -> void:
    sun.rotation_degrees = Vector3(-42.0, 38.0, 0.0)
    var library := _library

    state = GameState.new()
    if map_seed < 0:
        map_seed = randi_range(1, 999999)
    var map: CityMap = null
    if map_seed == 0:
        map = Scenario.plan_map(Campaign.region.map_seed, Campaign.region)
    else:
        map = Scenario.plan_map(map_seed)
    zones = Scenario.create_zones(map)
    Scenario.fill_map(map, zones, library)
    squads = Scenario.create_squads()
    crowd = CrowdSystem.new()
    crowd.set_combat_seed(20261216)
    crowd.configure_lods(
            PackedFloat32Array(Balance.LOD_MIN_PIXELS),
            PackedInt32Array(Balance.LOD_CAPACITIES))
    spawn_units(crowd, zones, squads)

    world.build(zones, library, map)
    world.register_obstacles(crowd, library)
    hordes.scatter(map.strays, crowd)
    var vehicles := Scenario.create_tanks()
    Campaign.reinforce(state, squads, vehicles)
    tanks.setup(vehicles)
    world.register_obstacles(tanks.nav, library, TankForce.CLEARANCE)
    structure_view.setup(library)
    if not map.region.is_home:
        _pitch_camp()
    crowd_view.setup(crowd, library)
    corpses.setup(library)
    for kind: int in [Balance.KIND_FLYBAT, Balance.KIND_FESTER]:
        var pile := CorpseView.new()
        pile.kind = kind
        pile.capacity = MUTANT_CORPSES
        pile.ragdolls = MUTANT_RAGDOLLS
        add_child(pile)
        pile.setup(library)
        _mutant_corpses.append(pile)
    gunfire.sound = sound
    markers.setup(squads)
    tank_view.setup(tanks.tanks, gunfire)
    ruins.setup(world.breakables, library)
    add_child(_ruin_view)
    _ruin_view.setup(ruins, library, tank_view.blasts, sound)
    tank_view.blasts.shook.connect(camera.shake)
    if map.survey != null and map.region.outpost == &"fort":
        ruins.batter(Outpost.RECTS[&"fort"], RUINED_SHARE, crowd)
    air_force.unlocked = Campaign.has_air_force()
    add_child(_jet_view)
    _jet_view.setup(air_force, gunfire, camera)
    _jet_view.bombed.connect(world.flatten_plants)
    support.sites = sites
    support.setup(squads)
    air_view.setup(support, gunfire)
    ops_map.setup(self, camera, library.font)
    hud.setup(squads, zones, Campaign.region)
    hud.sortie_pressed.connect(_aim_sortie)
    hud.move_to_zone_pressed.connect(_move_to_zone)
    hud.shell_zone_pressed.connect(_shell_zone)
    hud.rescue_pressed.connect(_rescue_zone)
    hud.team_pressed.connect(_select_team)
    hud.speed_pressed.connect(_set_speed)
    hud.zone_pressed.connect(_focus_zone)
    hud.tank_pressed.connect(_select_tank)
    hud.support_pressed.connect(_aim_support)
    hud.build_pressed.connect(_aim_build)
    hud.produce_pressed.connect(_produce)
    hud.heli_pressed.connect(_select_heli)
    sites.started.connect(_open_site)
    sites.finished.connect(_open_structure)
    production.vehicle_built.connect(_add_vehicle)
    production.heli_built.connect(_add_heli)
    state.message.connect(hud.add_message)
    state.alarm.connect(hud.show_alarm)
    state.notify("%s. %s (H: 도움말)" % [
        zones[Scenario.BASE_ZONE].display_name, Campaign.region.brief])
    _look()


## 원정대는 완공된 FOB 하나를 차리고 시작한다. 기지의 보급은 그대로다.
func _pitch_camp() -> void:
    var fob := Structure.new(Structure.Kind.FOB, Scenario.CAMP_FOB)
    fob.progress = 1.0
    sites.structures.append(fob)
    world.register_structure(fob, crowd, _library)
    world.register_structure(
            fob, tanks.nav, _library, TankForce.CLEARANCE)
    structure_view.add(fob)


static func spawn_units(
        target: CrowdSystem, zone_list: Array[Zone], squad_list: Array[Squad]
) -> void:
    for squad in squad_list:
        if not squad.deployed:
            continue
        target.set_formation(squad.id, Balance.SOLDIER_SPEED,
                Balance.SQUAD_SPACING, false)
        target.add_units(squad.kind, squad.id,
                Scenario.squad_start(squad.id), squad.soldiers)
    for zone in zone_list:
        var zombie_group := Balance.ZOMBIE_GROUP_BASE + zone.id
        target.set_formation(zombie_group, 0.0, Balance.CROWD_SPACING, true)
        target.add_units(Balance.KIND_ZOMBIE, zombie_group, zone.center(),
                zone.zombies)
        HordeForce.mutate(target, zombie_group, zone.zombies)


func _process(delta: float) -> void:
    var mouse := get_viewport().get_mouse_position()
    direct.update(camera, mouse)
    if state.outcome.is_empty() and speed > 0.0:
        _advance(delta * speed)
    _drop_dead_from_selection()
    world.refresh(zones)
    markers.refresh(squads, crowd, selection)
    tank_view.refresh(tanks.tanks, tank_selection, delta)
    air_view.refresh(support, delta * speed)
    _jet_view.refresh(delta)
    structure_view.refresh()
    _ruin_view.refresh(delta)
    corpses.refresh(camera)
    for pile in _mutant_corpses:
        pile.refresh(camera)
    hud.refresh_tanks(tanks.tanks, tank_selection)
    # 가까이 볼수록 그림자를 좁은 범위에 촘촘히 그린다.
    sun.directional_shadow_max_distance = clampf(
            camera.distance * 3.0, 80.0, 600.0)
    ops_map.aim_radius = 0.0
    ops_map.aim_length = 0.0
    if _pending != NO_SUPPORT:
        ops_map.aim_radius = FireSupport.RADII[_pending]
        ops_map.aim_point = camera.ground_point(mouse)
    elif _sortie != NO_JET:
        var kind := hud.air_panel().munition
        ops_map.aim_radius = Munition.RADII[kind]
        ops_map.aim_length = air_force.strip_length(_sortie, kind)
        ops_map.aim_point = camera.ground_point(mouse)
    if building.is_active():
        building.aim(camera.ground_point(mouse), sites, zones, crowd)
    hud.refresh_support(support, state.supply, _pending, zones,
            heli_selection)
    hud.refresh_air(air_force, state.supply, _sortie != NO_JET)
    _hud_wait -= delta
    if _hud_wait <= 0.0:
        _hud_wait = HUD_INTERVAL
        hud.refresh(state, zones, squads, crowd, selection, hordes, speed)
        _refresh_build()


func _advance(sim_delta: float) -> void:
    tanks.move(sim_delta)
    support.move(sim_delta)
    air_force.move(crowd, sim_delta)
    _push_corpses(sim_delta)
    var bodies: PackedFloat32Array = []
    for tank in tanks.tanks:
        bodies.append_array(tank.body())
    for heli in support.helis():
        if heli.position.y < Helicopter.GROUND_HEIGHT:
            bodies.append_array(heli.body())
    crowd.set_bodies(bodies)
    crowd.update(sim_delta)
    ruins.advance(crowd, sim_delta)
    _step_time = minf(_step_time + sim_delta,
            Balance.SIM_STEP * MAX_STEPS_PER_FRAME)
    while _step_time >= Balance.SIM_STEP:
        _step_time -= Balance.SIM_STEP
        tanks.fight(crowd, Balance.SIM_STEP)
        support.step(state, crowd, Balance.SIM_STEP)
        air_force.step(crowd, Balance.SIM_STEP)
        crowd.set_vehicles(tanks.bodies())
        _battle.step(state, zones, squads, crowd, Balance.SIM_STEP)
        for vehicle in tanks.take_damage(crowd):
            _lose_vehicle(vehicle)
        ruins.step(crowd, Balance.SIM_STEP)
        transport.step(squads, crowd)
        hordes.step(state, zones, squads, tanks.tanks, crowd,
                Balance.SIM_STEP)
        sites.step(state, squads, tanks.tanks, Balance.SIM_STEP)
        tanks.repair(squads, Scenario.BASE_RECT, Balance.SIM_STEP)
        tanks.rearm(state, sites, Balance.SIM_STEP)
        production.step(state, sites, squads, crowd, Balance.SIM_STEP)
        _shelters.step(state, zones, sites, crowd, Balance.SIM_STEP)
        _look()
        gunfire.add_shots(crowd.get_shot_events())
        blood.add_deaths(crowd.get_death_events())
        corpses.add_deaths(crowd.get_death_events())
        for pile in _mutant_corpses:
            pile.add_deaths(crowd.get_death_events())
        _show_boomers()
        horde.add_shouts(_seen_shouts())

    state.day_time += sim_delta
    if state.day_time >= Balance.DAY_LENGTH:
        state.day_time -= Balance.DAY_LENGTH
        state.day += 1


## 차와 병사가 시체를 밀고, 차 앞뒤에 쌓인 시체 수를 차에 알린다.
func _push_corpses(sim_delta: float) -> void:
    var pushers := tanks.pushers()
    for squad in squads:
        if squad.moving and squad.is_on_foot():
            pushers.append_array([squad.position.x, squad.position.z, 0.0,
                    SOLDIER_BODY.x, SOLDIER_BODY.y, Balance.SOLDIER_SPEED])
    var loads := corpses.push(sim_delta, pushers)
    for pile in _mutant_corpses:
        var more := pile.push(sim_delta, pushers)
        for i in loads.size():
            loads[i] += more[i]
    for i in tanks.tanks.size():
        tanks.tanks[i].corpses_ahead = loads[i * 2]
        tanks.tanks[i].corpses_behind = loads[i * 2 + 1]


## 터진 부머를 그린다. 그 밖의 폭발은 쏜 쪽(전차, 헬기, 포격)이 그린다.
func _show_boomers() -> void:
    var events := crowd.get_blast_events()
    var fields := CrowdSystem.BLAST_EVENT_FIELDS
    for i in range(0, events.size() - fields + 1, fields):
        var at := Vector3(events[i], 0.0, events[i + 1])
        if events[i + 4] < 0.5 or not crowd.is_seen(at):
            continue
        tank_view.blasts.explode_boomer(at)
        sound.play(BattleSound.Kind.BLAST, at)


## 부서진 차가 터진다. 둘레가 함께 다치고 탄 병사는 일부만 빠져나온다.
func _lose_vehicle(vehicle: Tank) -> void:
    var id := tanks.tanks.find(vehicle)
    var lost := transport.bail_out(vehicle, crowd)
    state.soldiers_lost += lost
    if direct.tank == vehicle:
        direct.stop(camera)
        _refresh_hint()
    tank_view.destroy(id)
    tank_selection.forget(id)
    tanks.remove(id)
    crowd.add_strike(vehicle.position, vehicle.position, Tank.WRECK_RADIUS,
            Tank.WRECK_DAMAGE, true, true)
    var text := "%s 파괴." % vehicle.spec.display_name
    if lost > 0:
        text += " 탑승 병력 %d명 전사." % lost
    state.alert(text)


## 병사, 전차, 헬기, 통제 구역이 보는 곳을 다시 계산한다.
func _look() -> void:
    var spotters: PackedVector3Array = []
    for tank in tanks.tanks:
        spotters.append(Vector3(tank.position.x, TANK_SIGHT, tank.position.z))
    for heli in support.helis():
        if heli.phase != Helicopter.Phase.PARKED:
            spotters.append(
                    Vector3(heli.position.x, AIR_SIGHT, heli.position.z))
    for fob in sites.done_of(Structure.Kind.FOB):
        spotters.append(
                Vector3(fob.position.x, FOB_SIGHT, fob.position.z))
    for zone in zones:
        if not zone.controlled:
            continue
        var sight := ZONE_SIGHT
        if zone.id == Scenario.BASE_ZONE:
            sight = BASE_SIGHT
        spotters.append(Vector3(zone.center().x, sight, zone.center().z))
    crowd.update_vision(spotters)
    vision_view.refresh(crowd)
    ops_map.update_density(crowd.get_zombie_density())


func _seen_shouts() -> PackedFloat32Array:
    var events := crowd.get_shout_events()
    var seen: PackedFloat32Array = []
    for i in range(0, events.size() - 1, 2):
        if crowd.is_seen(Vector3(events[i], 0.0, events[i + 1])):
            seen.append(events[i])
            seen.append(events[i + 1])
    return seen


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
    if button != null and direct.is_active():
        direct.press(button.button_index, button.pressed)
        return
    if button != null and button.pressed:
        if building.is_active():
            if button.button_index == MOUSE_BUTTON_LEFT:
                _build_at(camera.ground_point(button.position))
            elif button.button_index == MOUSE_BUTTON_RIGHT:
                _aim_build(BuildOrder.NONE)
        elif _pending != NO_SUPPORT:
            if button.button_index == MOUSE_BUTTON_LEFT:
                _call_support(camera.ground_point(button.position))
            elif button.button_index == MOUSE_BUTTON_RIGHT:
                _aim_support(NO_SUPPORT)
        elif _sortie != NO_JET:
            if button.button_index == MOUSE_BUTTON_LEFT:
                _call_sortie(camera.ground_point(button.position))
            elif button.button_index == MOUSE_BUTTON_RIGHT:
                _cancel_aim()
        elif button.button_index == MOUSE_BUTTON_LEFT:
            _drag_pressed = true
            _drag_start = button.position
        elif button.button_index == MOUSE_BUTTON_RIGHT:
            var point := camera.ground_point(button.position)
            if not _order_board(point):
                _order_move(point)
        return

    var key := event as InputEventKey
    if key == null or not key.pressed or key.echo:
        return
    if SUPPORT_KEYS.has(key.physical_keycode):
        _aim_support(SUPPORT_KEYS[key.physical_keycode])
        return
    if BUILD_KEYS.has(key.physical_keycode):
        _aim_build(BUILD_KEYS[key.physical_keycode])
        return
    if PRODUCE_KEYS.has(key.physical_keycode):
        _produce(PRODUCE_KEYS[key.physical_keycode])
        return
    match key.physical_keycode:
        KEY_G:
            _toggle_pilot()
        KEY_J:
            hud.open_tab(CommandPanel.Tab.AIR)
            _aim_sortie(hud.air_panel().jet_id, hud.air_panel().munition)
        KEY_K:
            hud.open_tab(CommandPanel.Tab.AIR)
            hud.air_panel().next_munition()
            _refresh_hint()
        KEY_L:
            hud.open_tab(CommandPanel.Tab.AIR)
            hud.air_panel().next_jet()
        KEY_B:
            _unload()
        KEY_M:
            AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))
        KEY_TAB:
            _toggle_direct()
        KEY_H:
            hud.toggle_help()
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
            if direct.is_active():
                _toggle_direct()
            elif building.is_active():
                _aim_build(BuildOrder.NONE)
            elif _pending != NO_SUPPORT or _sortie != NO_JET:
                _cancel_aim()
            else:
                selection.clear()
                tank_selection.clear()
                heli_selection.clear()
        KEY_F:
            _order_fire(camera.ground_point(
                    get_viewport().get_mouse_position()))
        KEY_R:
            if not state.outcome.is_empty():
                _leave()


func _finish_drag(release: Vector2) -> void:
    _drag_pressed = false
    hud.hide_selection_box()
    var additive := Input.is_key_pressed(KEY_SHIFT)
    if _drag_start.distance_to(release) <= DRAG_THRESHOLD:
        var point := camera.ground_point(release)
        if heli_selection.pick_nearest(
                release, camera, support.gunships, additive):
            if not additive:
                selection.clear()
                tank_selection.clear()
            return
        if not tank_selection.pick_nearest(point, tanks.tanks, additive):
            selection.pick_nearest(point, squads, crowd, additive)
        elif not additive:
            selection.clear()
        return
    tank_selection.pick_in_rect(
            _drag_rect(release), camera, tanks.tanks, additive)
    heli_selection.pick_in_rect(
            _drag_rect(release), camera, support.gunships, additive)
    selection.pick_in_rect(
            _drag_rect(release), camera, squads, crowd, additive)


func _drag_rect(corner: Vector2) -> Rect2:
    return Rect2(_drag_start, Vector2.ZERO).expand(corner)


func _select_team(team: int) -> void:
    selection.pick_team(team, squads, Input.is_key_pressed(KEY_SHIFT))
    if not selection.is_empty():
        camera.focus_on(squads[selection.ids[-1]].position, 110.0)


## 지원을 고르거나(같은 것을 다시 누르면) 취소한다.
func _aim_support(kind: int) -> void:
    if kind == _pending or not state.outcome.is_empty():
        kind = NO_SUPPORT
    if kind != NO_SUPPORT:
        var reason := support.blocker(kind, state.supply)
        if not reason.is_empty():
            state.notify("%s: %s." % [FireSupport.NAMES[kind], reason])
            kind = NO_SUPPORT
    _pending = kind
    _sortie = NO_JET
    building.cancel()
    _refresh_hint()


func _call_support(point: Vector3) -> void:
    var reason := support.request(
            _pending, point, state.supply, zones, crowd)
    if not reason.is_empty():
        state.notify("%s: %s." % [FireSupport.NAMES[_pending], reason])
        return
    state.notify("%s 요청 접수." % FireSupport.NAMES[_pending])
    _pending = NO_SUPPORT
    _refresh_hint()


## 무엇이든 자리를 고르던 것을 그만둔다.
func _cancel_aim() -> void:
    _pending = NO_SUPPORT
    _sortie = NO_JET
    building.cancel()
    _refresh_hint()


## 전투기의 표적을 고르기 시작하거나(다시 누르면) 취소한다.
func _aim_sortie(jet_id: int, munition: int) -> void:
    var again := _sortie == jet_id
    _cancel_aim()
    if again or not state.outcome.is_empty():
        return
    var reason := air_force.blocker(jet_id, munition, state.supply)
    if not reason.is_empty():
        state.notify("공군: %s." % reason)
        return
    _sortie = jet_id
    _refresh_hint()


func _call_sortie(point: Vector3) -> void:
    var munition := hud.air_panel().munition
    var reason := air_force.request(
            _sortie, munition, point, state.supply)
    if not reason.is_empty():
        state.notify("공군: %s." % reason)
        return
    state.notify("%s 출격. %s." % [
        air_force.jets[_sortie].display_name, Munition.NAMES[munition]])
    _cancel_aim()


func _move_to_zone(zone_id: int) -> void:
    if (selection.is_empty() and tank_selection.is_empty()
            and heli_selection.is_empty()):
        state.notify("보낼 병력이나 차량을 먼저 고른다.")
        return
    _order_move(zones[zone_id].center())


func _shell_zone(zone_id: int) -> void:
    if _pending != FireSupport.Kind.ARTILLERY:
        _aim_support(FireSupport.Kind.ARTILLERY)
    camera.focus_on(zones[zone_id].center(), 180.0)


func _rescue_zone(zone_id: int) -> void:
    _pending = FireSupport.Kind.EVAC
    _call_support(zones[zone_id].pickup())
    _cancel_aim()


## 이긴 지역을 기록하고 작전 지도로 돌아간다.
func _leave() -> void:
    if state.outcome == "win":
        Campaign.capture(squads)
        Campaign.save()
    get_tree().change_scene_to_file(CAMPAIGN_SCENE)


func _toggle_direct() -> void:
    if direct.is_active():
        direct.stop(camera)
    elif tank_selection.is_empty():
        state.notify("직접 조종할 전차를 먼저 고른다.")
    else:
        _cancel_aim()
        direct.start(tanks.tanks[tank_selection.ids[0]], camera)
    _refresh_hint()


## 고른(없으면 첫 번째) 공격 헬기의 조종간을 잡거나 놓는다.
func _toggle_pilot() -> void:
    if direct.heli != null:
        direct.stop(camera)
    elif state.outcome.is_empty():
        var heli := support.gunships[0]
        if not heli_selection.is_empty():
            heli = heli_selection.helis[0]
        var reason := support.take_gunship(heli, state.supply)
        if not reason.is_empty():
            state.notify("공격 헬기: %s." % reason)
            return
        _cancel_aim()
        direct.start_heli(heli, camera)
    _refresh_hint()


## 지을 시설을 고르거나(같은 것을 다시 누르면) 취소한다.
func _aim_build(kind: int) -> void:
    if kind == building.kind or not state.outcome.is_empty():
        kind = BuildOrder.NONE
    if direct.is_active():
        direct.stop(camera)
    _pending = NO_SUPPORT
    _sortie = NO_JET
    building.kind = kind
    _refresh_hint()


func _build_at(point: Vector3) -> void:
    var reason := sites.begin(
            building.kind, point, state.supply, zones, crowd)
    if not reason.is_empty():
        state.notify("%s: %s." % [Structure.NAMES[building.kind], reason])
        return
    building.cancel()
    _refresh_hint()


func _open_site(structure: Structure) -> void:
    state.notify("%s 부지 확보. 건설 인원이 이동한다."
            % Structure.NAMES[structure.kind])
    world.clear_plants(structure.footprint())
    world.register_structure(structure, crowd, _library)
    world.register_structure(
            structure, tanks.nav, _library, TankForce.CLEARANCE)
    structure_view.add(structure)
    sites.clear_vehicles(structure, tanks.tanks)
    building.send_crew(structure, squads, selection, tanks, tank_selection,
            crowd)


func _open_structure(structure: Structure) -> void:
    if structure.kind == Structure.Kind.HELIPAD:
        support.pads.append(structure.position)
        air_view.add_pad(structure.position)
    elif structure.kind == Structure.Kind.FOB:
        state.supply.forward_bases += 1


func _produce(kind: int) -> void:
    if not state.outcome.is_empty():
        return
    var reason := production.blocker(
            kind, state.supply, sites, squads, tanks.tanks.size(),
            support.open_pads())
    if not reason.is_empty():
        state.notify("%s: %s." % [Production.NAMES[kind], reason])
        return
    production.order(kind, state.supply)
    state.notify("%s 시작." % Production.NAMES[kind])


func _add_vehicle(vehicle: Tank) -> void:
    tanks.add(vehicle)
    tank_view.add(vehicle)


func _add_heli(attack: bool) -> void:
    if support.add_heli(attack) != null:
        state.notify("헬기 한 대가 새 착륙장에 도착했다.")


func _refresh_build() -> void:
    var blockers: PackedStringArray = []
    for kind in Production.NAMES.size():
        blockers.append(production.blocker(
                kind, state.supply, sites, squads, tanks.tanks.size(),
                support.open_pads()))
    hud.refresh_build(state.supply, building.kind, blockers)


func _refresh_hint() -> void:
    var text := ""
    if building.is_active():
        text = "%s 자리를 좌클릭 (우클릭: 취소)" % (
                Structure.NAMES[building.kind])
    elif _pending != NO_SUPPORT:
        text = "%s 지점을 좌클릭 (우클릭: 취소)" % FireSupport.NAMES[_pending]
    elif _sortie != NO_JET:
        text = "%s 표적을 좌클릭. K 무장 바꾸기 (우클릭: 취소)" % (
                air_force.jets[_sortie].display_name)
        if not Munition.is_missile(hud.air_panel().munition):
            text += "  폭탄은 아군도 다친다!"
    elif direct.heli != null:
        text = ("공격 헬기 직접 조종: WASD 비행, 마우스 조준, 좌클릭 기관포, "
                + "우클릭 로켓 (G: 복귀)")
    elif direct.is_active():
        text = ("%s 직접 조종: WASD 주행, 마우스 조준, 좌클릭 발사, B 하차 (Tab: 해제)"
                % direct.tank.spec.display_name)
    hud.show_hint(text)


func _select_tank(tank_id: int) -> void:
    tank_selection.toggle(tank_id, Input.is_key_pressed(KEY_SHIFT))
    if tank_selection.has(tank_id):
        camera.focus_on(tanks.tanks[tank_id].position, 60.0)


## 공격 헬기는 고르고, 수송 헬기는 화면만 옮긴다.
func _select_heli(index: int) -> void:
    var heli := support.helis()[index]
    if heli.attack:
        var additive := Input.is_key_pressed(KEY_SHIFT)
        heli_selection.toggle(heli, additive)
        if not additive:
            selection.clear()
            tank_selection.clear()
        if not heli_selection.has(heli):
            return
    camera.focus_on(heli.position)


func _drop_dead_from_selection() -> void:
    for squad in squads:
        var gone := squad.soldiers == 0 or squad.carrier != null
        if gone and selection.has(squad.id):
            selection.ids.erase(squad.id)


func _focus_zone(zone_id: int) -> void:
    hud.open_zone(zone_id)
    camera.focus_on(zones[zone_id].center(), 180.0)


func _order_move(point: Vector3) -> void:
    if not state.outcome.is_empty():
        return
    # 자리마다 자르면 맵 끝에서 겹치므로 대형 중심만 맵 안으로 당긴다.
    var inside := Scenario.AREA.grow(-15.0)
    point.x = clampf(point.x, inside.position.x, inside.end.x)
    point.z = clampf(point.z, inside.position.y, inside.end.y)
    _order_helis(point)
    transport.cancel(selection.ids)
    tanks.order_move(tank_selection.ids, point)
    var targets := selection.formation_targets(point, crowd)
    for squad_id in targets:
        crowd.set_group_target(squad_id, targets[squad_id])


## 고른 공격 헬기를 보낸다. 헬기장을 누르면 돌아와 앉는다.
func _order_helis(point: Vector3) -> void:
    var homeward := false
    for pad in support.pads:
        homeward = homeward or pad.distance_to(point) < PAD_CLICK
    var spots := heli_selection.spots(point)
    for i in spots.size():
        var heli := heli_selection.helis[i]
        if heli.manual:
            continue
        if homeward:
            if not heli.is_ready():
                heli.go_home()
            continue
        var reason := support.order_move(heli, spots[i], state.supply)
        if not reason.is_empty():
            state.notify("공격 헬기: %s." % reason)


## 고른 병사가 있고 누른 곳에 장갑차가 있으면 태운다.
func _order_board(point: Vector3) -> bool:
    if selection.is_empty() or not state.outcome.is_empty():
        return false
    for vehicle in tanks.tanks:
        if vehicle.spec.seats == 0:
            continue
        if vehicle.position.distance_to(point) > TankSelection.CLICK_RADIUS:
            continue
        var sent := transport.order_board(
                selection.ids, vehicle, squads, crowd)
        if sent == 0:
            state.notify("%s에 빈자리가 없다." % vehicle.spec.display_name)
        else:
            state.notify("%d명이 %s에 탄다." % [
                sent, vehicle.spec.display_name])
        return true
    return false


## 고른 장갑차의 병력을 내린다.
func _unload() -> void:
    var count := 0
    for id in tank_selection.ids:
        count += transport.unload(tanks.tanks[id], crowd)
    if count > 0:
        state.notify("%d명이 내렸다." % count)
    else:
        state.notify("병력이 탄 장갑차를 먼저 고른다.")


func _order_fire(point: Vector3) -> void:
    if tank_selection.is_empty() or not state.outcome.is_empty():
        return
    if not tanks.order_fire(tank_selection.ids, point):
        state.notify("주포 사거리(%d~%dm) 밖이거나 포탄이 없다." % [
            int(tanks.tanks[tank_selection.ids[0]].spec.min_range),
            int(Tank.CANNON_MAX_RANGE)])


func _set_speed(value: float) -> void:
    speed = value
