class_name OpsMap
extends Control
## 전장 위에 겹쳐 그리는 작전 지도 표시: 구역, 분대, 전차, 헬기, 관측된 좀비, 습격 방향,
## 지원 조준원. 축소하면 부호가 진해지고, 거리까지 확대하면 옅어져 전장이 드러난다.

const MAP_NEAR: float = 120.0  # 이보다 가까우면 지도 부호를 그리지 않는다
const MAP_FAR: float = 230.0  # 이보다 멀면 부호가 다 보인다
const FRIEND := Color(0.6, 0.82, 0.95)
const CHOSEN := Color(0.98, 0.78, 0.34)
const HOSTILE := Color(1.0, 0.27, 0.2)
const SAFE := Color(0.5, 0.9, 0.6)
const CIVIL := Color(1.0, 0.8, 0.4)
const DIM := Color(0.75, 0.78, 0.8)
const INK := Color(0.055, 0.052, 0.046, 0.88)
const CELL: float = (
        float(CrowdSystem.MAP_SIZE_X) / CrowdSystem.VISION_WIDTH)
const TAG_SIZE := Vector2(72.0, 20.0)
const CIRCLE_POINTS: int = 40

var aim_radius: float = 0.0  # 0보다 크면 aim_point에 조준원을 그린다
var aim_point := Vector3.ZERO
var aim_length: float = 0.0  # 폭탄이 줄지어 떨어질 띠의 길이(동서 방향)

var _main: Node3D
var _camera: RtsCamera
var _font: Font
var _strength: float = 0.0
var _density: PackedVector3Array = []  # 칸 모서리 x, 좀비 수, 모서리 z


## main은 state, zones, squads, crowd, tanks, support, hordes, sites,
## building을 가진 게임 노드다.
func setup(main: Node3D, camera: RtsCamera, font: Font) -> void:
    _main = main
    _camera = camera
    _font = font
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## 전투 단계마다 한 번이면 충분한 좀비 분포를 받아 둔다.
func update_density(density: PackedVector3Array) -> void:
    _density = density


func _process(_delta: float) -> void:
    queue_redraw()


func _draw() -> void:
    if _main == null:
        return
    _strength = clampf(
            inverse_lerp(MAP_NEAR, MAP_FAR, _camera.distance), 0.0, 1.0)
    if _strength > 0.0:
        _draw_horde()
        _draw_soldiers()
    _draw_raids()
    _draw_zones()
    _draw_vehicles()
    _draw_jets()
    for point: Vector3 in _main.support.aim_points:
        _draw_ground_circle(point, 3.0, HOSTILE)
    _draw_structures()
    if _main.building.is_active():
        _draw_site(_main.building)
    if aim_radius > 0.0:
        var half := Vector3(aim_length * 0.5, 0.0, 0.0)
        _draw_ground_circle(aim_point - half, aim_radius, CHOSEN)
        if aim_length > 0.0:
            _draw_ground_circle(aim_point + half, aim_radius, CHOSEN)
        _draw_ground_circle(aim_point, 1.0, CHOSEN)


func _draw_horde() -> void:
    for cell in _density:
        var corner := Vector3(cell.x, 0.0, cell.z)
        if not _visible_on_screen(corner):
            continue
        var quad: PackedVector2Array = [
            _screen(corner), _screen(corner + Vector3(CELL, 0.0, 0.0)),
            _screen(corner + Vector3(CELL, 0.0, CELL)),
            _screen(corner + Vector3(0.0, 0.0, CELL)),
        ]
        var heat := minf(1.0, 0.25 + cell.y / 14.0)
        draw_colored_polygon(quad, Color(HOSTILE, 0.6 * heat * _strength))


func _draw_soldiers() -> void:
    var centers: Dictionary = {}
    var counts: Dictionary = {}
    var chosen: Dictionary = {}
    for squad: Squad in _main.squads:
        if squad.soldiers == 0:
            continue
        var color := FRIEND
        if _main.selection.has(squad.id):
            color = CHOSEN
            chosen[squad.team] = true
        var at := _screen(squad.position)
        draw_rect(Rect2(at - Vector2.ONE * 1.5, Vector2.ONE * 3.0),
                Color(color, _strength))
        centers[squad.team] = centers.get(squad.team, Vector2.ZERO) + at
        counts[squad.team] = counts.get(squad.team, 0) + 1
    var placed: Array[Vector2] = []
    for team: int in centers:
        var at: Vector2 = centers[team] / counts[team]
        # 모여 있는 분대의 이름표가 겹치지 않게 아래로 쌓는다.
        for other in placed:
            if absf(other.x - at.x) < TAG_SIZE.x:
                if absf(other.y - at.y) < TAG_SIZE.y:
                    at.y = other.y + TAG_SIZE.y
        placed.append(at)
        var color := FRIEND
        if chosen.has(team):
            color = CHOSEN
        _draw_tag(at, "%d분대 %d" % [team + 1, counts[team]],
                Color(color, _strength), 13)


func _draw_vehicles() -> void:
    for i: int in _main.tanks.tanks.size():
        var tank: Tank = _main.tanks.tanks[i]
        var color := FRIEND
        if _main.tank_selection.has(i):
            color = CHOSEN
        _draw_tag(_screen(tank.position + Vector3.UP * 5.0),
                tank.spec.display_name, color, 13)
    var support: FireSupport = _main.support
    for heli in support.helis():
        var chosen: bool = _main.heli_selection.has(heli)
        if heli.phase == Helicopter.Phase.PARKED and not chosen:
            continue
        var color := SAFE
        if chosen:
            color = CHOSEN
            if (heli.mission == Helicopter.Mission.PATROL
                    and heli.phase == Helicopter.Phase.WORKING):
                _draw_ground_circle(heli.target, 4.0, CHOSEN)
        var text := "공격 헬기"
        if not heli.attack:
            text = "수송 헬기"
            if heli.aboard > 0:
                text += " %d명" % heli.aboard
        _draw_tag(_screen(heli.position + Vector3.UP * 7.0), text, color,
                13)


func _draw_jets() -> void:
    for jet: Jet in _main.air_force.jets:
        if jet.is_flying() and _visible_on_screen(jet.position):
            _draw_tag(_screen(jet.position + Vector3.UP * 8.0),
                    jet.display_name, SAFE, 13)


func _draw_zones() -> void:
    for zone: Zone in _main.zones:
        var center := zone.center()
        if _visible_on_screen(center) and _strength > 0.0:
            var color := HOSTILE
            var detail := "규모 불명"
            if zone.known_zombies >= 0:
                detail = "좀비 %d" % zone.known_zombies
            if zone.controlled:
                color = SAFE
                detail = "통제"
            if zone.controlled and zone.threat > 0:
                color = CIVIL
                detail = "습격 %d" % zone.threat
            if zone.fall > 0.0:
                color = HOSTILE
                detail = "함락 위기 %d%%" % int(zone.fall * 100.0)
            var at := _screen(center)
            _draw_text(at, zone.display_name, Color(color, _strength), 19)
            _draw_text(at + Vector2(0.0, 20.0), detail,
                    Color(color, _strength), 14)
        if zone.controlled and zone.survivors > 0:
            var text := "구조 대기 %d" % zone.survivors
            var spot := zone.pickup()
            if zone.refuge != null:
                text = "피난 중 %d" % zone.survivors
                spot = _main.crowd.get_group_center(
                        Balance.SURVIVOR_GROUP_BASE + zone.id)
            _draw_tag(_screen(spot + Vector3.UP * 4.0), text, CIVIL, 13)


func _draw_structures() -> void:
    for structure: Structure in _main.sites.structures:
        var text := Structure.NAMES[structure.kind]
        var color := FRIEND
        if not structure.is_done():
            text += " %d%%" % int(structure.progress * 100.0)
            color = CHOSEN
        elif structure.kind == Structure.Kind.SHELTER:
            text += " %d/%d" % [
                structure.occupants, Structure.SHELTER_CAPACITY]
        _draw_tag(_screen(structure.position + Vector3.UP * 9.0), text,
                color, 13)


## 지을 자리의 테두리. 지을 수 없으면 붉게 그리고 이유를 적는다.
func _draw_site(order: BuildOrder) -> void:
    var plot := Structure.footprint_at(order.kind, order.at)
    var color := SAFE
    var text := Structure.NAMES[order.kind]
    if not order.problem.is_empty():
        color = HOSTILE
        text = order.problem
    var corners: PackedVector2Array = []
    for corner: Vector2 in [
        plot.position, Vector2(plot.end.x, plot.position.y), plot.end,
        Vector2(plot.position.x, plot.end.y), plot.position,
    ]:
        corners.append(_screen(Vector3(corner.x, 0.0, corner.y)))
    draw_polyline(corners, color, 3.0)
    # 정면(출입구) 쪽을 굵게 표시한다.
    draw_line(corners[2], corners[3], color, 7.0)
    _draw_tag(_screen(order.at), text, color, 14)


func _draw_raids() -> void:
    var warning: Raid = _main.hordes.warning
    if warning != null:
        var blink := 0.45 + 0.55 * absf(sin(Time.get_ticks_msec() * 0.005))
        _draw_arrow(warning, Color(HOSTILE, blink))
    for raid: Raid in _main.hordes.raids:
        _draw_arrow(raid, Color(HOSTILE, 0.35 * _strength))


func _draw_arrow(raid: Raid, color: Color) -> void:
    var from := raid.origin
    var to: Vector3 = _main.zones[raid.zone_id].center()
    from = from.lerp(to, 0.15)
    to = from.lerp(to, 0.7)
    if _camera.is_position_behind(from) or _camera.is_position_behind(to):
        return
    var start := _screen(from)
    var end := _screen(to)
    var ahead := (end - start).normalized()
    var side := ahead.orthogonal()
    draw_line(start, end - ahead * 14.0, color, 5.0)
    draw_colored_polygon([
        end, end - ahead * 20.0 + side * 12.0,
        end - ahead * 20.0 - side * 12.0,
    ], color)


func _draw_ground_circle(
        center: Vector3, radius: float, color: Color
) -> void:
    var points: PackedVector2Array = []
    for i in CIRCLE_POINTS + 1:
        var angle := TAU * i / CIRCLE_POINTS
        var at := center + Vector3(sin(angle), 0.0, cos(angle)) * radius
        if _camera.is_position_behind(at):
            return
        points.append(_screen(at))
    draw_polyline(points, color, 2.0)


func _draw_tag(at: Vector2, text: String, color: Color, size_px: int) -> void:
    var width := _font.get_string_size(
            text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
    var box := Rect2(at.x - width * 0.5 - 5.0, at.y - size_px - 2.0,
            width + 10.0, size_px + 6.0)
    draw_rect(box, Color(INK, INK.a * color.a))
    draw_rect(Rect2(box.position, Vector2(3.0, box.size.y)), color)
    draw_string(_font, Vector2(box.position.x + 6.0, at.y), text,
            HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)


func _draw_text(at: Vector2, text: String, color: Color, size_px: int) -> void:
    var width := _font.get_string_size(
            text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
    var start := at - Vector2(width * 0.5, 0.0)
    draw_string_outline(_font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1,
            size_px, 6, Color(INK, color.a))
    draw_string(_font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1,
            size_px, color)


func _screen(point: Vector3) -> Vector2:
    if _camera.is_position_behind(point):
        return Vector2(-9999.0, -9999.0)
    return _camera.unproject_position(point)


func _visible_on_screen(point: Vector3) -> bool:
    if _camera.is_position_behind(point):
        return false
    return get_rect().grow(80.0).has_point(_camera.unproject_position(point))
