class_name Hud
extends Control
## 자원 표시줄, 분대 목록, 사건 기록, 선택 정보, 결과 화면.

signal squad_pressed(squad_id: int)
signal speed_pressed(speed: float)

const MAX_MESSAGES: int = 9
const SPEEDS: Array[float] = [0.0, 1.0, 2.0, 4.0]
const SPEED_NAMES: Array[String] = ["정지", "1배", "2배", "4배"]
const HELP_TEXT: String = (
        "좌클릭: 분대 선택   우클릭: 이동 명령   WASD: 카메라   "
        + "휠: 확대   Space: 정지   1~3: 속도")

var _status: Label
var _squad_buttons: Array[Button] = []
var _speed_buttons: Array[Button] = []
var _log: Label
var _info: Label
var _outcome: Label
var _messages: PackedStringArray = []


func setup(squads: Array[Squad]) -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    _build_top_bar()
    _build_squad_list(squads)
    _log = _build_corner_panel(Control.PRESET_BOTTOM_LEFT, 520)
    _info = _build_corner_panel(Control.PRESET_BOTTOM_RIGHT, 340)
    _build_outcome()


func add_message(text: String) -> void:
    _messages.insert(0, text)
    if _messages.size() > MAX_MESSAGES:
        _messages.resize(MAX_MESSAGES)
    _log.text = "\n".join(_messages)


func refresh(
        state: GameState,
        squads: Array[Squad],
        selected: int,
        hovered: Zone,
        speed: float,
) -> void:
    _status.text = _status_text(state, squads)
    for squad in squads:
        var button := _squad_buttons[squad.id]
        button.text = _squad_text(squad, hovered)
        button.set_pressed_no_signal(squad.id == selected)
        button.disabled = squad.soldiers == 0
    for i in SPEEDS.size():
        _speed_buttons[i].set_pressed_no_signal(SPEEDS[i] == speed)
    _info.text = _info_text(squads, selected, hovered)

    _outcome.visible = not state.outcome.is_empty()
    if state.outcome == "win":
        _outcome.text = "승리\n%d일 만에 도시를 되찾았다.\nR: 다시 시작" % state.day
    elif state.outcome == "lose":
        _outcome.text = "패배\n%d일차에 군정이 무너졌다.\nR: 다시 시작" % state.day


func _status_text(state: GameState, squads: Array[Squad]) -> String:
    var soldiers := 0
    var infected := 0
    for squad in squads:
        soldiers += squad.soldiers
        infected += squad.infected
    var people := soldiers + infected + state.civilians \
            + state.infected_civilians
    var food_days := state.food / maxf(1.0, people * Balance.FOOD_PER_PERSON)
    var hour := int(state.day_time / Balance.DAY_LENGTH * 24.0)
    return ("%d일차 %02d시   탄약 %d   연료 %d   식량 %d (%.1f일분)   "
            + "의약품 %d   병력 %d (감염 %d)   민간인 %d (감염 %d)   "
            + "사기 %d   치안 %d") % [
        state.day, hour, int(state.ammo), int(state.fuel), int(state.food),
        food_days, int(state.meds), soldiers, infected, state.civilians,
        state.infected_civilians, int(state.morale), int(state.security),
    ]


func _squad_text(squad: Squad, _hovered: Zone) -> String:
    var where := "대기"
    if squad.moving:
        where = "이동 중"
    if squad.soldiers == 0:
        where = "전멸"
    var text := "%s (%s) %d명  %s  %s  피로 %d%%  %s" % [
        squad.display_name, squad.kind_name(), squad.soldiers, where,
        _order_text(squad), int(squad.fatigue * 100.0),
        _contact_text(squad)]
    if squad.panicking > 0:
        text += "  무너짐 %d" % squad.panicking
    return text


func _order_text(squad: Squad) -> String:
    return "%s@%s" % [_tactic_text(squad), _phase_text(squad)]


func _tactic_text(squad: Squad) -> String:
    if squad.tactic == CrowdSystem.SQUAD_FIX:
        return "견제"
    if squad.tactic == CrowdSystem.SQUAD_FLANK:
        return "측면"
    if squad.tactic == CrowdSystem.SQUAD_ASSAULT:
        return "돌격"
    if squad.tactic == CrowdSystem.SQUAD_RECOVER:
        return "수습"
    return "전진"


func _phase_text(squad: Squad) -> String:
    if squad.phase == CrowdSystem.PHASE_ADVANCE:
        return "진출"
    if squad.phase == CrowdSystem.PHASE_TAKE:
        return "장악"
    if squad.phase == CrowdSystem.PHASE_CLEAR:
        return "소탕"
    if squad.phase == CrowdSystem.PHASE_HOLD:
        return "확보"
    return "도착"


func _contact_text(squad: Squad) -> String:
    return "접촉 %d" % squad.contacts


func _info_text(squads: Array[Squad], selected: int, hovered: Zone) -> String:
    var lines: PackedStringArray = []
    if selected >= 0:
        var squad := squads[selected]
        lines.append("선택: %s %s분대" % [squad.display_name, squad.kind_name()])
        lines.append("병력 %d명, 치료 중 %d명, 피로 %d%%" % [
            squad.soldiers, squad.infected, int(squad.fatigue * 100.0)])
        lines.append("작전 %s, 명령 단계 %s, %s, 무너짐 %d명" % [
            _tactic_text(squad), _phase_text(squad), _contact_text(squad),
            squad.panicking])
        lines.append("병사가 본 좀비는 무전으로 분대에 보고된다.")
        lines.append("분대는 보고로 견제, 측면, 돌격, 수습을 정한다.")
        lines.append("구역 안을 찍으면 확보 명령: 진출, 장악, 소탕, 확보.")
        if squad.kind == Balance.KIND_ENGINEER:
            lines.append("탈환한 구역의 시설을 복구할 수 있다.")
        lines.append("")
    if hovered != null:
        lines.append(hovered.display_name)
        var status := "감염 구역"
        if hovered.controlled:
            status = "통제 중"
        lines.append("상태: %s" % status)
        lines.append("좀비 %d, 생존자 %d" % [
            hovered.zombies, hovered.civilians])
        if not hovered.facility.is_empty():
            lines.append("%s 복구 %d%%" % [
                hovered.facility_name(), int(hovered.repair * 100.0)])
        if hovered.supply_left() > 0.0:
            lines.append("수색 가능 물자 %d (탈환 후 보병 배치)"
                    % int(hovered.supply_left()))
    if lines.is_empty():
        lines.append(HELP_TEXT.replace("   ", "\n"))
    return "\n".join(lines)


func _build_top_bar() -> void:
    var panel := PanelContainer.new()
    panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
    add_child(panel)
    var row := HBoxContainer.new()
    panel.add_child(row)

    _status = Label.new()
    _status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _status.clip_text = true
    row.add_child(_status)

    for i in SPEEDS.size():
        var button := Button.new()
        button.text = SPEED_NAMES[i]
        button.toggle_mode = true
        button.focus_mode = Control.FOCUS_NONE
        button.pressed.connect(speed_pressed.emit.bind(SPEEDS[i]))
        row.add_child(button)
        _speed_buttons.append(button)


func _build_squad_list(squads: Array[Squad]) -> void:
    var panel := PanelContainer.new()
    panel.position = Vector2(8, 48)
    add_child(panel)
    var column := VBoxContainer.new()
    panel.add_child(column)
    var title := Label.new()
    title.text = "분대"
    column.add_child(title)
    for squad in squads:
        var button := Button.new()
        button.toggle_mode = true
        button.focus_mode = Control.FOCUS_NONE
        button.alignment = HORIZONTAL_ALIGNMENT_LEFT
        button.custom_minimum_size = Vector2(420, 0)
        button.pressed.connect(squad_pressed.emit.bind(squad.id))
        column.add_child(button)
        _squad_buttons.append(button)


func _build_corner_panel(preset: Control.LayoutPreset, width: float) -> Label:
    var panel := PanelContainer.new()
    panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(panel)
    var label := Label.new()
    label.custom_minimum_size = Vector2(width, 0)
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    panel.add_child(label)
    panel.set_anchors_and_offsets_preset(
            preset, Control.PRESET_MODE_MINSIZE, 8)
    # 글이 늘면 화면 안쪽(위)으로 커지게 한다.
    panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
    if preset == Control.PRESET_BOTTOM_RIGHT:
        panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
    return label


func _build_outcome() -> void:
    _outcome = Label.new()
    _outcome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _outcome.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    _outcome.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    _outcome.add_theme_font_size_override("font_size", 48)
    _outcome.add_theme_constant_override("outline_size", 12)
    _outcome.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _outcome.visible = false
    add_child(_outcome)
