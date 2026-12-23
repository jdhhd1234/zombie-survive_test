class_name BattlePanel
extends PanelContainer
## 오른쪽 전황: 구역 상태(누르면 이동), 좀비 경보, 다음 습격까지 남은 시간.

signal zone_pressed(zone_id: int)

const LOST := Color(1.0, 0.5, 0.42)
const HELD := Color(0.55, 0.9, 0.6)
const CRISIS := Color(1.0, 0.8, 0.4)

var _forces: Label
var _raid: Label
var _zone_buttons: Array[Button] = []


func setup(zones: Array[Zone]) -> void:
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 4)
    add_child(column)
    column.add_child(HudStyle.title("전황"))
    _forces = Label.new()
    column.add_child(_forces)
    for zone in zones:
        var button := Button.new()
        button.focus_mode = Control.FOCUS_NONE
        button.alignment = HORIZONTAL_ALIGNMENT_LEFT
        button.clip_text = true
        button.tooltip_text = _income_text(zone)
        button.pressed.connect(zone_pressed.emit.bind(zone.id))
        column.add_child(button)
        _zone_buttons.append(button)
    _raid = Label.new()
    column.add_child(_raid)


func refresh(
        state: GameState,
        zones: Array[Zone],
        crowd: CrowdSystem,
        hordes: HordeForce,
) -> void:
    _forces.text = "사살 %d   전사 %d\n구조 %d   희생 %d\n추격 중인 좀비 %d" % [
        state.zombies_killed, state.soldiers_lost, state.survivors_saved,
        state.survivors_lost, crowd.get_alerted_zombie_count()]
    for zone in zones:
        var button := _zone_buttons[zone.id]
        button.text = _zone_text(zone)
        var color := LOST
        match zone.status():
            Zone.Status.HELD:
                color = HELD
            Zone.Status.CRISIS:
                color = CRISIS
        button.add_theme_color_override("font_color", color)
    _raid.text = "다음 습격 %d초" % ceili(hordes.timer)
    _raid.remove_theme_color_override("font_color")
    if hordes.warning != null:
        _raid.text = "습격 임박 %d초: %s" % [
            ceili(hordes.timer), zones[hordes.warning.zone_id].display_name]
        _raid.add_theme_color_override("font_color", LOST)


func _zone_text(zone: Zone) -> String:
    if zone.controlled:
        if zone.threat > 0:
            return "%s  습격 %d" % [zone.display_name, zone.threat]
        if zone.survivors > 0:
            return "%s  구조 대기 %d" % [zone.display_name, zone.survivors]
        return "%s  통제" % zone.display_name
    if zone.known_zombies < 0:
        return "%s  미정찰  생존 %d" % [zone.display_name, zone.survivors]
    return "%s  좀비 %d  생존 %d" % [
        zone.display_name, zone.known_zombies, zone.survivors]


func _income_text(zone: Zone) -> String:
    if zone.income == Vector3i.ZERO:
        return "포트 브래넌. 무너지면 패배한다."
    return "통제하면 %d초마다 소총탄 %d, 포탄 %d, 연료 %d" % [
        int(Supply.PERIOD), zone.income.x, zone.income.y, zone.income.z]
