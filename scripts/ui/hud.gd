class_name Hud
extends Control
## 화면 배치: 위 시간과 물자, 왼쪽 병력과 전차, 오른쪽 전황, 아래 지원 단추와 사건 기록,
## 가운데 경보와 결과 화면.

signal team_pressed(team: int)
signal speed_pressed(speed: float)
signal zone_pressed(zone_id: int)
signal tank_pressed(tank_id: int)
signal support_pressed(kind: int)

const MAX_MESSAGES: int = 4
const SIDE_WIDTH: float = 236.0
const MARGIN: float = 10.0
const TOP_HEIGHT: float = 48.0
const ALARM_TIME: float = 5.0
const SPEEDS: Array[float] = [0.0, 1.0, 2.0, 4.0]
const SPEED_NAMES: Array[String] = ["정지", "1배", "2배", "4배"]
const LOW_AMMO: int = 1500
const HELP_TEXT: String = (
        "좌클릭/드래그: 선택 (Shift 추가)      우클릭: 이동\n"
        + "WASD, 휠 버튼 드래그: 화면 이동      Q/E: 회전      휠: 확대·축소\n"
        + "Z 포격   X 공격 헬기   C 공중 강습   V 생존자 구조 (누른 뒤 좌클릭)\n"
        + "Tab: 고른 전차 직접 조종 (WASD 주행, 마우스 조준, 좌클릭 발사)\n"
        + "F: 전차 주포 지점 사격      Space: 정지      1~3: 속도      H: 도움말\n\n"
        + "축소하면 작전 지도, 확대하면 거리의 전투다. 구역을 되찾으면 생존자와 보급을 얻는다.\n"
        + "비워 둔 구역은 습격에 다시 무너지고, 전사자는 좀비로 일어난다.")

var _clock: Label
var _supply: Label
var _speed_buttons: Array[Button] = []
var _troops: TroopPanel
var _tanks: TankPanel
var _battle: BattlePanel
var _support: SupportBar
var _log: Label
var _alarm: Label
var _hint: Label
var _outcome: Label
var _help: PanelContainer
var _selection_box: Panel
var _messages: PackedStringArray = []
var _alarm_left: float = 0.0


func setup(
        squads: Array[Squad], zones: Array[Zone], tanks: Array[Tank]
) -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    theme = HudStyle.make_theme()
    _build_top_bar()

    var left := _make_side(Control.PRESET_TOP_LEFT)
    _troops = TroopPanel.new()
    left.add_child(_troops)
    _troops.setup(squads)
    _troops.team_pressed.connect(team_pressed.emit)
    _tanks = TankPanel.new()
    left.add_child(_tanks)
    _tanks.setup(tanks)
    _tanks.tank_pressed.connect(tank_pressed.emit)

    var right := _make_side(Control.PRESET_TOP_RIGHT)
    _battle = BattlePanel.new()
    right.add_child(_battle)
    _battle.setup(zones)
    _battle.zone_pressed.connect(zone_pressed.emit)

    _support = SupportBar.new()
    add_child(_support)
    _support.setup()
    _support.support_pressed.connect(support_pressed.emit)
    _support.set_anchors_and_offsets_preset(
            Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE,
            int(MARGIN))

    _build_messages()
    _build_help()
    _selection_box = Panel.new()
    _selection_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _selection_box.add_theme_stylebox_override(
            "panel", HudStyle.selection_box())
    _selection_box.visible = false
    add_child(_selection_box)


func show_selection_box(rect: Rect2) -> void:
    _selection_box.position = rect.position
    _selection_box.size = rect.size
    _selection_box.visible = true


func hide_selection_box() -> void:
    _selection_box.visible = false


func toggle_help() -> void:
    _help.visible = not _help.visible


## 지금 하는 조작의 안내. 빈 문자열이면 지운다.
func show_hint(text: String) -> void:
    _hint.text = text


func add_message(text: String) -> void:
    _messages.append(text)
    if _messages.size() > MAX_MESSAGES:
        _messages.remove_at(0)
    _log.text = "\n".join(_messages)


func show_alarm(text: String) -> void:
    _alarm.text = text
    _alarm_left = ALARM_TIME


func _process(delta: float) -> void:
    _alarm_left = maxf(0.0, _alarm_left - delta)
    if _alarm != null:
        _alarm.modulate.a = minf(1.0, _alarm_left)


func refresh(
        state: GameState,
        zones: Array[Zone],
        squads: Array[Squad],
        crowd: CrowdSystem,
        selection: UnitSelection,
        hordes: HordeForce,
        speed: float,
) -> void:
    var hour := int(state.day_time / Balance.DAY_LENGTH * 24.0)
    _clock.text = "%d일차  %02d시" % [state.day, hour]
    var supply := state.supply
    var income := supply.income_of(zones)
    _supply.text = "소총탄 %d (+%d)     포탄 %d (+%d)     연료 %d (+%d)" % [
        supply.ammo, income.x, supply.shells, income.y, supply.fuel, income.z]
    _supply.remove_theme_color_override("font_color")
    if supply.ammo < LOW_AMMO:
        _supply.add_theme_color_override("font_color", HudStyle.ALARM_COLOR)
    for i in SPEEDS.size():
        _speed_buttons[i].set_pressed_no_signal(SPEEDS[i] == speed)
    _troops.refresh(squads, crowd, selection)
    _battle.refresh(state, zones, crowd, hordes)

    _outcome.visible = not state.outcome.is_empty()
    var result := "좀비 %d 사살   생존자 %d명 구조, %d명 희생\nR: 다시 시작" % [
        state.zombies_killed, state.survivors_saved, state.survivors_lost]
    if state.outcome == "win":
        _outcome.text = "작전 완료\n%s" % result
    elif state.outcome == "lose":
        _outcome.text = "작전 실패\n%s\n%s" % [state.loss_reason, result]


func refresh_tanks(tanks: Array[Tank], selection: TankSelection) -> void:
    _tanks.refresh(tanks, selection)


func refresh_support(
        support: FireSupport, supply: Supply, pending: int
) -> void:
    _support.refresh(support, supply, pending)


func _build_top_bar() -> void:
    var panel := PanelContainer.new()
    add_child(panel)
    panel.anchor_right = 1.0
    panel.offset_left = MARGIN
    panel.offset_right = -MARGIN
    panel.offset_top = MARGIN
    panel.offset_bottom = TOP_HEIGHT
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 8)
    panel.add_child(row)

    _clock = HudStyle.title("")
    _clock.custom_minimum_size = Vector2(150, 0)
    row.add_child(_clock)
    _supply = Label.new()
    _supply.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _supply.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    row.add_child(_supply)

    for i in SPEEDS.size():
        var button := Button.new()
        button.text = SPEED_NAMES[i]
        button.toggle_mode = true
        button.focus_mode = Control.FOCUS_NONE
        button.custom_minimum_size = Vector2(44, 0)
        button.pressed.connect(speed_pressed.emit.bind(SPEEDS[i]))
        row.add_child(button)
        _speed_buttons.append(button)
    var help := Button.new()
    help.text = "H 도움말"
    help.focus_mode = Control.FOCUS_NONE
    help.pressed.connect(toggle_help)
    row.add_child(help)


func _make_side(corner: Control.LayoutPreset) -> VBoxContainer:
    var column := VBoxContainer.new()
    column.mouse_filter = Control.MOUSE_FILTER_IGNORE
    column.add_theme_constant_override("separation", int(MARGIN))
    add_child(column)
    column.set_anchors_preset(corner)
    column.offset_top = TOP_HEIGHT + MARGIN
    column.offset_left = MARGIN
    column.offset_right = MARGIN + SIDE_WIDTH
    if corner == Control.PRESET_TOP_RIGHT:
        column.offset_left = -MARGIN - SIDE_WIDTH
        column.offset_right = -MARGIN
    return column


func _build_messages() -> void:
    _log = _make_center_label(13, Control.PRESET_BOTTOM_LEFT)
    _log.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
    _log.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
    _log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _log.offset_left = MARGIN
    _log.offset_right = MARGIN + 420.0
    _log.offset_top = -MARGIN - 150.0
    _log.offset_bottom = -MARGIN
    _hint = _make_center_label(16, Control.PRESET_BOTTOM_WIDE)
    _hint.add_theme_color_override("font_color", HudStyle.ACCENT)
    _hint.offset_top = -124.0
    _hint.offset_bottom = -100.0
    _alarm = _make_center_label(24, Control.PRESET_TOP_WIDE)
    _alarm.add_theme_color_override("font_color", HudStyle.ALARM_COLOR)
    _alarm.offset_top = TOP_HEIGHT + 24.0
    _outcome = _make_center_label(36, Control.PRESET_FULL_RECT)
    _outcome.visible = false


func _make_center_label(
        size_px: int, preset: Control.LayoutPreset
) -> Label:
    var label := Label.new()
    label.set_anchors_and_offsets_preset(preset)
    label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    label.add_theme_font_size_override("font_size", size_px)
    label.add_theme_constant_override("outline_size", 6)
    label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
    label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(label)
    return label


func _build_help() -> void:
    _help = PanelContainer.new()
    _help.visible = false
    _help.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_help)
    var label := Label.new()
    label.text = HELP_TEXT
    _help.add_child(label)
    _help.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    _help.grow_horizontal = Control.GROW_DIRECTION_BOTH
    _help.grow_vertical = Control.GROW_DIRECTION_BOTH
