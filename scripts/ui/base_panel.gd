class_name BasePanel
extends PanelContainer
## 오른쪽 기지 및 자원 관리: 보급품, 사기와 치안, 인구, 시설, 구역 현황.

signal zone_pressed(zone_id: int)

const LOW := Color(1.0, 0.45, 0.35)
const OK := Color(0.85, 0.9, 0.85)
const GOOD := Color(0.55, 0.9, 0.55)
const FACILITIES: Array[String] = ["power", "water", "hospital"]

var _resources: Label
var _morale: ProgressBar
var _security: ProgressBar
var _people: Label
var _facilities: Label
var _zone_buttons: Array[Button] = []
var _hover: Label


func setup(zones: Array[Zone]) -> void:
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 6)
    add_child(column)

    column.add_child(HudStyle.title("기지 및 자원"))
    _resources = Label.new()
    column.add_child(_resources)
    _morale = _add_bar(column, "사기")
    _security = _add_bar(column, "치안")
    _people = Label.new()
    column.add_child(_people)

    column.add_child(HSeparator.new())
    column.add_child(HudStyle.title("시설"))
    _facilities = Label.new()
    column.add_child(_facilities)

    column.add_child(HSeparator.new())
    column.add_child(HudStyle.title("구역 (누르면 이동)"))
    var scroll := ScrollContainer.new()
    scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    column.add_child(scroll)
    var list := VBoxContainer.new()
    list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    scroll.add_child(list)
    for zone in zones:
        var button := Button.new()
        button.focus_mode = Control.FOCUS_NONE
        button.alignment = HORIZONTAL_ALIGNMENT_LEFT
        button.clip_text = true
        button.pressed.connect(zone_pressed.emit.bind(zone.id))
        list.add_child(button)
        _zone_buttons.append(button)

    column.add_child(HSeparator.new())
    _hover = Label.new()
    _hover.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _hover.custom_minimum_size = Vector2(0, 80)
    column.add_child(_hover)


func refresh(
        state: GameState,
        zones: Array[Zone],
        squads: Array[Squad],
        hovered: Zone,
) -> void:
    var soldiers := 0
    var infected := 0
    for squad in squads:
        soldiers += squad.soldiers
        infected += squad.infected
    var people := soldiers + infected + state.civilians \
            + state.infected_civilians
    var food_days := state.food / maxf(1.0, people * Balance.FOOD_PER_PERSON)

    _resources.text = ("탄약   %d\n연료   %d\n식량   %d  (%.1f일분)\n"
            + "의약품 %d") % [
        int(state.ammo), int(state.fuel), int(state.food), food_days,
        int(state.meds)]
    _resources.add_theme_color_override("font_color", OK)
    if food_days < 3.0 or state.ammo < 500.0:
        _resources.add_theme_color_override("font_color", LOW)
    _set_bar(_morale, state.morale, Balance.DESERTION_MORALE)
    _set_bar(_security, state.security, Balance.RIOT_SECURITY)
    _people.text = "병력 %d (감염 %d)\n민간인 %d (감염 %d)" % [
        soldiers, infected, state.civilians, state.infected_civilians]

    _facilities.text = _facility_text(state, zones)
    for zone in zones:
        var button := _zone_buttons[zone.id]
        button.text = _zone_text(zone)
        var color := LOW
        if zone.controlled:
            color = GOOD
        button.add_theme_color_override("font_color", color)
    _hover.text = _hover_text(hovered)


func _facility_text(state: GameState, zones: Array[Zone]) -> String:
    var lines: PackedStringArray = []
    for facility in FACILITIES:
        for zone in zones:
            if zone.facility != facility:
                continue
            var status := "정지 (복구 %d%%)" % int(zone.repair * 100.0)
            if zone.restored:
                status = "가동"
            elif not zone.controlled:
                status = "감염 구역"
            lines.append("%s: %s" % [zone.facility_name(), status])
    if state.power_out:
        lines.append("정전 중: 연료 부족")
    if state.food_short:
        lines.append("식량 부족!")
    return "\n".join(lines)


func _zone_text(zone: Zone) -> String:
    if zone.controlled:
        return "%s  통제" % zone.display_name
    return "%s  좀비 %d" % [zone.display_name, zone.zombies]


func _hover_text(hovered: Zone) -> String:
    if hovered == null:
        return "커서를 구역 위에 올리면 정보가 보입니다."
    var status := "감염 구역"
    if hovered.controlled:
        status = "통제 중"
    var lines: PackedStringArray = [
        "%s - %s" % [hovered.display_name, status],
        "좀비 %d, 생존자 %d" % [hovered.zombies, hovered.civilians],
    ]
    if not hovered.facility.is_empty():
        lines.append("%s 복구 %d%%" % [
            hovered.facility_name(), int(hovered.repair * 100.0)])
    if hovered.supply_left() > 0.0:
        lines.append("수색 가능 물자 %d (탈환 후 보병 배치)"
                % int(hovered.supply_left()))
    return "\n".join(lines)


func _add_bar(parent: Control, caption: String) -> ProgressBar:
    var row := HBoxContainer.new()
    parent.add_child(row)
    var label := Label.new()
    label.text = caption
    label.custom_minimum_size = Vector2(44, 0)
    row.add_child(label)
    var bar := ProgressBar.new()
    bar.max_value = 100.0
    bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    bar.custom_minimum_size = Vector2(0, 20)
    row.add_child(bar)
    return bar


func _set_bar(bar: ProgressBar, value: float, danger: float) -> void:
    bar.value = value
    var color := GOOD
    if value <= danger:
        color = LOW
    bar.add_theme_stylebox_override("fill", HudStyle.fill(color))
