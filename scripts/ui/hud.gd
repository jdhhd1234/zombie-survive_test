class_name Hud
extends Control
## 화면 배치: 위 시간 막대, 왼쪽 병력 관리, 오른쪽 기지 및 전황,
## 아래 가운데 사건 기록, 결과 화면.

signal squad_pressed(squad_id: int)
signal speed_pressed(speed: float)
signal zone_pressed(zone_id: int)

const MAX_MESSAGES: int = 5
const SIDE_WIDTH: float = 260.0
const MARGIN: float = 8.0
const TOP_HEIGHT: float = 44.0
const LOG_HEIGHT: float = 120.0
const SPEEDS: Array[float] = [0.0, 1.0, 2.0, 4.0]
const SPEED_NAMES: Array[String] = ["정지", "1배", "2배", "4배"]
const HELP_TEXT: String = (
        "좌클릭/드래그 선택(Shift 추가)  우클릭 이동  WASD/휠버튼 드래그 이동  "
        + "Q/E 회전  휠 확대  Space 정지  1~3 속도")

var _clock: Label
var _speed_buttons: Array[Button] = []
var _troops: TroopPanel
var _battle: BattlePanel
var _log: Label
var _outcome: Label
var _selection_box: Panel
var _messages: PackedStringArray = []


func setup(squads: Array[Squad], zones: Array[Zone]) -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    theme = HudStyle.make_theme()
    _build_top_bar()

    _troops = TroopPanel.new()
    add_child(_troops)
    _troops.setup(squads)
    _place_side(_troops, false)
    _troops.squad_pressed.connect(squad_pressed.emit)

    _battle = BattlePanel.new()
    add_child(_battle)
    _battle.setup(zones)
    _place_side(_battle, true)
    _battle.zone_pressed.connect(zone_pressed.emit)

    _build_log()
    _build_outcome()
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


func add_message(text: String) -> void:
    _messages.insert(0, text)
    if _messages.size() > MAX_MESSAGES:
        _messages.resize(MAX_MESSAGES)
    _log.text = "\n".join(_messages)


func refresh(
        state: GameState,
        zones: Array[Zone],
        squads: Array[Squad],
        crowd: CrowdSystem,
        selection: UnitSelection,
        hovered: Zone,
        speed: float,
) -> void:
    var hour := int(state.day_time / Balance.DAY_LENGTH * 24.0)
    _clock.text = "%d일차  %02d시" % [state.day, hour]
    for i in SPEEDS.size():
        _speed_buttons[i].set_pressed_no_signal(SPEEDS[i] == speed)
    _troops.refresh(squads, crowd, selection)
    _battle.refresh(state, zones, squads, crowd, hovered)

    _outcome.visible = not state.outcome.is_empty()
    if state.outcome == "win":
        _outcome.text = "승리\n%d일 만에 좀비 %d마리를 소탕했다.\nR: 다시 시작" % [
            state.day, state.zombies_killed]
    elif state.outcome == "lose":
        _outcome.text = "패배\n%d일차에 병력이 전멸했다.\nR: 다시 시작" % state.day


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

    _clock = Label.new()
    _clock.add_theme_font_size_override("font_size", 18)
    _clock.add_theme_color_override("font_color", HudStyle.TITLE_COLOR)
    _clock.custom_minimum_size = Vector2(140, 0)
    row.add_child(_clock)

    var help := Label.new()
    help.text = HELP_TEXT
    help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    help.clip_text = true
    help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    help.modulate = Color(1, 1, 1, 0.7)
    row.add_child(help)

    for i in SPEEDS.size():
        var button := Button.new()
        button.text = SPEED_NAMES[i]
        button.toggle_mode = true
        button.focus_mode = Control.FOCUS_NONE
        button.pressed.connect(speed_pressed.emit.bind(SPEEDS[i]))
        row.add_child(button)
        _speed_buttons.append(button)


func _place_side(panel: Control, right_side: bool) -> void:
    panel.anchor_top = 0.0
    panel.anchor_bottom = 1.0
    panel.offset_top = TOP_HEIGHT + MARGIN
    panel.offset_bottom = -MARGIN
    if right_side:
        panel.anchor_left = 1.0
        panel.anchor_right = 1.0
        panel.offset_left = -MARGIN - SIDE_WIDTH
        panel.offset_right = -MARGIN
    else:
        panel.anchor_left = 0.0
        panel.anchor_right = 0.0
        panel.offset_left = MARGIN
        panel.offset_right = MARGIN + SIDE_WIDTH


func _build_log() -> void:
    var panel := PanelContainer.new()
    panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    # 배경만 옅게 해서 뒤의 전장이 비쳐 보이게 한다.
    panel.self_modulate = Color(1, 1, 1, 0.55)
    add_child(panel)
    panel.anchor_left = 0.0
    panel.anchor_right = 1.0
    panel.anchor_top = 1.0
    panel.anchor_bottom = 1.0
    panel.offset_left = SIDE_WIDTH + MARGIN * 2.0
    panel.offset_right = -SIDE_WIDTH - MARGIN * 2.0
    panel.offset_top = -MARGIN - LOG_HEIGHT
    panel.offset_bottom = -MARGIN
    # 글이 넘치면 패널이 잘라낸다. Label.clip_text는 줄바꿈과 함께 쓰면 높이가 0이 된다.
    panel.clip_contents = true
    _log = Label.new()
    _log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _log.vertical_alignment = VERTICAL_ALIGNMENT_TOP
    _log.size_flags_vertical = Control.SIZE_FILL
    _log.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _log.add_theme_font_size_override("font_size", 14)
    panel.add_child(_log)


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
