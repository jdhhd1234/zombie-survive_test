class_name BattlePanel
extends HudPanel
## 오른쪽 전황: 구역 상태(누르면 이동), 전과, 좀비 경보, 다음 습격까지 남은 시간.

signal zone_pressed(zone_id: int)

const LOST := Color(1.0, 0.5, 0.42)
const HELD := HudStyle.GOOD_COLOR
const CRISIS := Color(1.0, 0.8, 0.4)

var _held: Label
var _rows: VBoxContainer
var _forces: Label
var _raid: Label
var _zone_buttons: Array[Button] = []
var _zone_notes: Array[Label] = []


func setup(zones: Array[Zone]) -> void:
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 2)
    add_child(column)
    _held = HudStyle.header(column, "전황")
    _raid = Label.new()
    _raid.add_theme_font_size_override("font_size", 13)
    column.add_child(_raid)
    _forces = HudStyle.small("")
    column.add_child(_forces)
    var fold := HudStyle.command_button(Vector2(0.0, 20.0))
    fold.add_theme_font_size_override("font_size", HudStyle.SMALL)
    fold.text = "구역 목록 접기"
    column.add_child(fold)
    _rows = VBoxContainer.new()
    _rows.add_theme_constant_override("separation", 2)
    column.add_child(_rows)
    fold.pressed.connect(func() -> void:
        _rows.visible = not _rows.visible
        fold.text = "구역 목록 펼치기"
        if _rows.visible:
            fold.text = "구역 목록 접기")
    for zone in zones:
        _add_row(_rows, zone)


func refresh(
        state: GameState,
        zones: Array[Zone],
        crowd: CrowdSystem,
        hordes: HordeForce,
) -> void:
    _forces.text = "사살 %d  전사 %d  추격 %d\n구조 %d  희생 %d  버림받음 %d" % [
        state.zombies_killed, state.soldiers_lost,
        crowd.get_alerted_zombie_count(), state.survivors_saved,
        state.survivors_lost, state.survivors_abandoned]
    var held := 0
    for zone in zones:
        var color := LOST
        match zone.status():
            Zone.Status.HELD:
                color = HELD
                held += 1
            Zone.Status.CRISIS:
                color = CRISIS
                held += 1
        _zone_buttons[zone.id].add_theme_color_override("font_color", color)
        _zone_notes[zone.id].text = _zone_text(zone)
    _held.text = "통제 %d/%d" % [held, zones.size()]
    _raid.text = "다음 습격 %d초" % ceili(hordes.timer)
    _raid.remove_theme_color_override("font_color")
    if hordes.warning != null:
        _raid.text = "습격 임박 %d초: %s" % [
            ceili(hordes.timer), zones[hordes.warning.zone_id].display_name]
        _raid.add_theme_color_override("font_color", LOST)


func _add_row(column: Control, zone: Zone) -> void:
    var button := HudStyle.command_button(Vector2(0.0, 21.0))
    button.alignment = HORIZONTAL_ALIGNMENT_LEFT
    button.text = zone.display_name
    button.add_theme_font_size_override("font_size", HudStyle.SMALL)
    # 줄이 많으므로 단추의 위아래 여백을 없앤다.
    for state: String in ["normal", "hover", "pressed"]:
        var flat := StyleBoxFlat.new()
        flat.bg_color = Color(HudStyle.BUTTON_COLOR, 0.55)
        if state != "normal":
            flat.bg_color = HudStyle.BUTTON_COLOR.lightened(0.12)
        flat.content_margin_left = 6.0
        button.add_theme_stylebox_override(state, flat)
    button.tooltip_text = _income_text(zone)
    button.pressed.connect(zone_pressed.emit.bind(zone.id))
    column.add_child(button)
    _zone_buttons.append(button)
    var note := HudStyle.small("")
    note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    button.add_child(note)
    note.set_anchors_and_offsets_preset(
            Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 0)
    note.offset_right = -6.0
    _zone_notes.append(note)


func _zone_text(zone: Zone) -> String:
    if zone.controlled:
        if zone.threat > 0:
            return "습격 %d" % zone.threat
        if zone.refuge != null:
            return "피난 중 %d" % zone.survivors
        if zone.survivors > 0:
            return "구조 대기 %d" % zone.survivors
        return "통제"
    if zone.known_zombies < 0:
        return "미정찰  생존 %d" % zone.survivors
    return "좀비 %d  생존 %d" % [zone.known_zombies, zone.survivors]


func _income_text(zone: Zone) -> String:
    if zone.income == Vector3i.ZERO:
        return "주 기지. 무너지면 패배한다."
    return "통제하면 %d초마다 소총탄 %d, 포탄 %d, 연료 %d, 자재 %d" % [
        int(Supply.PERIOD), zone.income.x, zone.income.y, zone.income.z,
        Supply.ZONE_MATERIALS]
