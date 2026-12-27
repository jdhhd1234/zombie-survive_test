class_name Hud
extends Control
## 화면 배치: 위 물자와 감염 현황, 왼쪽 위 사건 기록, 왼쪽 구역 카드,
## 아래 병력·차량·헬기 상태, 오른쪽 전황과 명령 창, 가운데 경보와 결과 화면.

signal team_pressed(team: int)
signal speed_pressed(speed: float)
signal zone_pressed(zone_id: int)
signal tank_pressed(tank_id: int)
signal support_pressed(kind: int)
signal build_pressed(kind: int)
signal produce_pressed(kind: int)
signal sortie_pressed(jet_id: int, munition: int)
signal move_to_zone_pressed(zone_id: int)
signal shell_zone_pressed(zone_id: int)
signal rescue_pressed(zone_id: int)
signal heli_pressed(index: int)

const MAX_MESSAGES: int = 6
const SIDE_WIDTH: float = 272.0
const MARGIN: float = 8.0
const TOP_HEIGHT: float = 58.0
const DOCK_HEIGHT: float = 152.0
const ALARM_TIME: float = 5.0
const SPEEDS: Array[float] = [0.0, 1.0, 2.0, 4.0]
const SPEED_NAMES: Array[String] = ["정지", "1×", "2×", "4×"]
const SUPPLY_HINTS: Array[String] = [
    "탄약: 소총, 차량과 헬기의 탄을 채운다", "포탄: 포격과 항공 폭탄",
    "연료: 헬기, 전투기, 생산", "자재: 건설과 생산",
]
const SUPPLY_ICONS: Array[HudIcon.Kind] = [
    HudIcon.Kind.BULLET, HudIcon.Kind.SHELL, HudIcon.Kind.FUEL,
    HudIcon.Kind.CRATE,
]
const SUPPLY_COLORS: Array[Color] = [
    Color(0.93, 0.76, 0.4), Color(0.87, 0.52, 0.34), Color(0.5, 0.73, 0.86),
    Color(0.62, 0.8, 0.52),
]
const LOW_SUPPLY: Array[int] = [1500, 6, 15, 0]  # 이보다 적으면 붉게 보인다
const HELP_TEXT: String = (
        "승리: 구역의 좀비를 모두 잡거나, 살아 있는 생존자를 모두 구한다.\n"
        + "(생존자 구조로 이기려면 잃은 사람보다 구한 사람이 많아야 한다)\n\n"
        + "좌클릭/드래그: 선택 (Shift 추가)      우클릭: 이동\n"
        + "WASD, 휠 버튼 드래그: 화면 이동      Q/E: 회전      휠: 확대·축소\n"
        + "Space: 정지      1~3: 속도      M: 소리 끄기      H: 도움말\n\n"
        + "Z 포격   X 공격 헬기   C 공중 강습   V 생존자 구조 (누른 뒤 좌클릭)\n"
        + "5~9: 시설 건설 (누른 뒤 좌클릭)      T/Y/I/O/P: 차량 생산   U: 병력 훈련\n"
        + "N 공격 헬기, 0 수송 헬기 배치: 헬기착륙장 하나에 한 대씩 늘어난다\n"
        + "공격 헬기를 고르고 우클릭: 날아가며 스스로 싸운다 (헬기장 우클릭: 복귀)\n"
        + "J: 고른 전투기 출격 (누른 뒤 좌클릭)   K: 무장 바꾸기   L: 전투기 바꾸기\n"
        + "Tab: 고른 전차 직접 조종 (WASD 주행, 마우스 조준, 좌클릭 발사)\n"
        + "G: 고른 공격 헬기 직접 조종 (WASD 비행, 좌클릭 기관포, 우클릭 로켓)\n"
        + "항공 폭탄은 아군 병사, 차량, 생존자도 다치게 한다. 원 안을 비워라.\n"
        + "F: 전차 주포 지점 사격 (건물도 무너뜨린다)\n"
        + "병사를 고르고 장갑차 우클릭: 탑승      B: 고른 장갑차에서 하차\n\n"
        + "부머는 차량으로 달려와 터진다. 멀리서 쏴 죽여라.\n"
        + "플라이베트는 건물을 넘어 날아오고 소총과 기총에만 맞는다.\n"
        + "페스터는 병사보다 빠르다.\n"
        + "다친 차는 기지에 두거나 공병, 공병차량을 곁에 세워 고친다.\n"
        + "전차, 브래들리, 공격 헬기의 탄은 기지나 FOB에서만 다시 찬다.\n"
        + "앞에 쌓인 시체가 많을수록 차가 급격히 느려진다. 물러나거나 공병차량으로 밀어라.\n"
        + "공병, 포크레인, 공병차량이 부지 곁에 있어야 공사가 나아간다.\n"
        + "좀비를 잡은 병사는 초급, 중급, 상급, 특수병, 정예병으로 오른다.\n"
        + "좀비는 구조를 기다리는 생존자도 문다. 지키거나 빨리 옮겨라.\n"
        + "비워 둔 구역은 습격에 다시 무너지고, 물려 죽은 사람은 좀비로 일어난다.")

var _clock: Label
var _chips: Array[ResourceChip] = []
var _infection: Label
var _region: Label
var _card: ZoneCard
var _speed_buttons: Array[Button] = []
var _troops: TroopPanel
var _tanks: TankPanel
var _helis: HeliPanel
var _battle: BattlePanel
var _command: CommandPanel
var _log: Label
var _alarm: Label
var _hint: Label
var _outcome: Label
var _help: PanelContainer
var _selection_box: Panel
var _messages: PackedStringArray = []
var _alarm_left: float = 0.0


func setup(
        squads: Array[Squad], zones: Array[Zone], region: Region
) -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    theme = HudStyle.make_theme()
    _build_top_bar(region)
    _build_dock(squads)
    _build_side(zones)
    _build_messages()
    _build_card()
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


func open_zone(zone_id: int) -> void:
    _card.open(zone_id)


func air_panel() -> AirPanel:
    return _command.air


func open_tab(tab: CommandPanel.Tab) -> void:
    _command.open(tab)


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
    _clock.text = "%d일차\n%02d:00" % [state.day, hour]
    var left := 0
    var waiting := 0
    for zone in zones:
        left += zone.zombies
        waiting += zone.survivors
    _infection.text = "남은 감염 %d    남은 생존자 %d    구조 %d" % [
        left, waiting, state.survivors_saved]
    _refresh_supply(state.supply, zones)
    for i in SPEEDS.size():
        _speed_buttons[i].set_pressed_no_signal(SPEEDS[i] == speed)
    _troops.refresh(squads, crowd, selection)
    _battle.refresh(state, zones, crowd, hordes)

    _outcome.visible = not state.outcome.is_empty()
    var result := ("좀비 %d 사살\n생존자 %d명 구조, %d명 희생, %d명 버림받음\n"
            + "R: 작전 지도로") % [
        state.zombies_killed, state.survivors_saved, state.survivors_lost,
        state.survivors_abandoned]
    if state.outcome == "win":
        _outcome.text = "%s 점령\n%s\n%s" % [
            _region.text, state.win_reason, result]
    elif state.outcome == "lose":
        _outcome.text = "작전 실패\n%s\n%s" % [state.loss_reason, result]


func refresh_tanks(tanks: Array[Tank], selection: TankSelection) -> void:
    _tanks.refresh(tanks, selection)


func refresh_support(
        support: FireSupport, supply: Supply, pending: int,
        zones: Array[Zone], selection: HeliSelection
) -> void:
    _command.support.refresh(support, supply, pending)
    _card.refresh(zones, support, supply)
    _helis.refresh(support, selection)


func refresh_air(force: AirForce, supply: Supply, aiming: bool) -> void:
    _command.air.refresh(force, supply, aiming)


## blockers: 생산 종류마다 막힌 이유
func refresh_build(
        supply: Supply, pending: int, blockers: PackedStringArray
) -> void:
    _command.build.refresh(supply, pending, blockers)


func _refresh_supply(supply: Supply, zones: Array[Zone]) -> void:
    var income := supply.income_of(zones)
    var amounts: Array[int] = [
        supply.ammo, supply.shells, supply.fuel, supply.materials,
    ]
    var gains: Array[int] = [
        income.x, income.y, income.z, supply.material_income(zones),
    ]
    for i in amounts.size():
        _chips[i].show_amount(amounts[i], "+%d / %d초" % [
            gains[i], int(Supply.PERIOD)], amounts[i] < LOW_SUPPLY[i])


func _build_top_bar(region: Region) -> void:
    var panel := HudPanel.new()
    add_child(panel)
    panel.anchor_right = 1.0
    panel.offset_left = MARGIN
    panel.offset_right = -MARGIN
    panel.offset_top = MARGIN
    panel.offset_bottom = TOP_HEIGHT
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 12)
    panel.add_child(row)

    row.add_child(HudIcon.new(HudIcon.Kind.FLAG, 20.0, HudStyle.ACCENT))
    _region = HudStyle.title(region.display_name)
    _region.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    _region.custom_minimum_size = Vector2(92.0, 0.0)
    row.add_child(_region)
    for i in SUPPLY_ICONS.size():
        var chip := ResourceChip.new(
                SUPPLY_ICONS[i], SUPPLY_COLORS[i], SUPPLY_HINTS[i])
        row.add_child(chip)
        _chips.append(chip)

    var middle := CenterContainer.new()
    middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
    row.add_child(middle)
    var pill := PanelContainer.new()
    pill.add_theme_stylebox_override(
            "panel", HudStyle.pill(HudStyle.ALARM_COLOR))
    middle.add_child(pill)
    var status := HBoxContainer.new()
    status.add_theme_constant_override("separation", 8)
    pill.add_child(status)
    status.add_child(HudIcon.new(
            HudIcon.Kind.INFECTION, 17.0, HudStyle.ALARM_COLOR))
    _infection = Label.new()
    status.add_child(_infection)

    row.add_child(HudIcon.new(HudIcon.Kind.CLOCK, 17.0, HudStyle.ACCENT))
    _clock = HudStyle.small("")
    _clock.add_theme_color_override("font_color", HudStyle.TEXT_COLOR)
    _clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    _clock.custom_minimum_size = Vector2(52.0, 0.0)
    _clock.add_theme_constant_override("line_spacing", -2)
    row.add_child(_clock)
    var speeds := HBoxContainer.new()
    speeds.add_theme_constant_override("separation", 4)
    row.add_child(speeds)
    for i in SPEEDS.size():
        var button := Button.new()
        button.text = SPEED_NAMES[i]
        button.toggle_mode = true
        button.focus_mode = Control.FOCUS_NONE
        button.custom_minimum_size = Vector2(36, 0)
        button.pressed.connect(speed_pressed.emit.bind(SPEEDS[i]))
        speeds.add_child(button)
        _speed_buttons.append(button)
    var help := Button.new()
    help.text = "H 도움말"
    help.focus_mode = Control.FOCUS_NONE
    help.pressed.connect(toggle_help)
    speeds.add_child(help)


## 아래 상태창: 병력, 차량, 헬기
func _build_dock(squads: Array[Squad]) -> void:
    var dock := HBoxContainer.new()
    dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
    dock.add_theme_constant_override("separation", int(MARGIN))
    add_child(dock)
    _troops = TroopPanel.new()
    dock.add_child(_troops)
    _troops.setup(squads)
    _troops.team_pressed.connect(team_pressed.emit)
    _tanks = TankPanel.new()
    dock.add_child(_tanks)
    _tanks.setup()
    _tanks.tank_pressed.connect(tank_pressed.emit)
    _helis = HeliPanel.new()
    dock.add_child(_helis)
    _helis.setup()
    _helis.heli_pressed.connect(heli_pressed.emit)
    dock.set_anchors_and_offsets_preset(
            Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE,
            int(MARGIN))
    dock.grow_vertical = Control.GROW_DIRECTION_BEGIN


## 오른쪽: 전황, 명령 창(지원, 공군, 건설)
func _build_side(zones: Array[Zone]) -> void:
    var side := VBoxContainer.new()
    side.mouse_filter = Control.MOUSE_FILTER_IGNORE
    side.add_theme_constant_override("separation", int(MARGIN))
    add_child(side)
    side.set_anchors_preset(Control.PRESET_TOP_RIGHT)
    side.offset_top = TOP_HEIGHT + MARGIN
    side.offset_left = -MARGIN - SIDE_WIDTH
    side.offset_right = -MARGIN
    _battle = BattlePanel.new()
    side.add_child(_battle)
    _battle.setup(zones)
    _battle.zone_pressed.connect(zone_pressed.emit)
    _command = CommandPanel.new()
    side.add_child(_command)
    _command.setup()
    _command.support.support_pressed.connect(support_pressed.emit)
    _command.air.sortie_pressed.connect(sortie_pressed.emit)
    _command.build.build_pressed.connect(build_pressed.emit)
    _command.build.produce_pressed.connect(produce_pressed.emit)


## 왼쪽 아래, 상태창 바로 위에 뜨는 구역 카드
func _build_card() -> void:
    _card = ZoneCard.new()
    add_child(_card)
    _card.setup()
    _card.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
    _card.grow_vertical = Control.GROW_DIRECTION_BEGIN
    _card.offset_left = MARGIN
    _card.offset_bottom = -DOCK_HEIGHT - MARGIN * 1.5
    _card.offset_top = _card.offset_bottom
    _card.move_pressed.connect(move_to_zone_pressed.emit)
    _card.shell_pressed.connect(shell_zone_pressed.emit)
    _card.rescue_pressed.connect(rescue_pressed.emit)


func _build_messages() -> void:
    _log = _make_center_label(13, Control.PRESET_TOP_LEFT)
    _log.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
    _log.vertical_alignment = VERTICAL_ALIGNMENT_TOP
    _log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _log.offset_left = MARGIN
    _log.offset_right = MARGIN + 420.0
    _log.offset_top = TOP_HEIGHT + MARGIN
    _hint = _make_center_label(16, Control.PRESET_BOTTOM_WIDE)
    _hint.add_theme_color_override("font_color", HudStyle.ACCENT)
    _hint.offset_top = -DOCK_HEIGHT - 36.0
    _hint.offset_bottom = -DOCK_HEIGHT - 12.0
    _hint.offset_right = -SIDE_WIDTH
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
