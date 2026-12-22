class_name BattlePanel
extends PanelContainer
## 오른쪽 기지 및 전황: 병력과 전과, 좀비 무리의 경보 상태, 구역 현황.

signal zone_pressed(zone_id: int)

const LOW := Color(1.0, 0.45, 0.35)
const OK := Color(0.85, 0.9, 0.85)
const GOOD := Color(0.55, 0.9, 0.55)
const ALERT := Color(0.95, 0.35, 0.25)

var _forces: Label
var _horde_bar: ProgressBar
var _horde: Label
var _zone_buttons: Array[Button] = []
var _hover: Label


func setup(zones: Array[Zone]) -> void:
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 6)
    add_child(column)

    column.add_child(HudStyle.title("기지 및 전황"))
    _forces = Label.new()
    column.add_child(_forces)

    column.add_child(HSeparator.new())
    column.add_child(HudStyle.title("좀비 무리"))
    _horde = Label.new()
    column.add_child(_horde)
    _horde_bar = ProgressBar.new()
    _horde_bar.max_value = 1.0
    _horde_bar.show_percentage = false
    _horde_bar.custom_minimum_size = Vector2(0, 14)
    _horde_bar.add_theme_stylebox_override("fill", HudStyle.fill(ALERT))
    column.add_child(_horde_bar)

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
    _hover.custom_minimum_size = Vector2(0, 48)
    column.add_child(_hover)


func refresh(
        state: GameState,
        zones: Array[Zone],
        squads: Array[Squad],
        crowd: CrowdSystem,
        hovered: Zone,
) -> void:
    var soldiers := 0
    for squad in squads:
        soldiers += squad.soldiers
    var zombies := 0
    for zone in zones:
        zombies += zone.zombies
    _forces.text = "병력 %d / %d   전사 %d\n처치한 좀비 %d\n남은 좀비 %d" % [
        soldiers, squads.size(), state.soldiers_lost, state.zombies_killed,
        zombies]
    _forces.add_theme_color_override("font_color", OK)
    if soldiers * 2 < squads.size():
        _forces.add_theme_color_override("font_color", LOW)

    var alerted := crowd.get_alerted_zombie_count()
    _horde.text = "경보가 퍼진 좀비 %d / %d" % [alerted, zombies]
    _horde_bar.value = float(alerted) / maxf(1.0, float(zombies))

    for zone in zones:
        var button := _zone_buttons[zone.id]
        button.text = _zone_text(zone)
        var color := LOW
        if zone.controlled:
            color = GOOD
        button.add_theme_color_override("font_color", color)
    _hover.text = _hover_text(hovered)


func _zone_text(zone: Zone) -> String:
    if zone.controlled:
        return "%s  통제" % zone.display_name
    return "%s  좀비 %d" % [zone.display_name, zone.zombies]


func _hover_text(hovered: Zone) -> String:
    if hovered == null:
        return "총소리는 멀리 퍼진다. 좀비는 들은 곳을 서로 알리며 몰려온다."
    var status := "감염 구역"
    if hovered.controlled:
        status = "통제 중"
    return "%s - %s\n좀비 %d" % [
        hovered.display_name, status, hovered.zombies]
