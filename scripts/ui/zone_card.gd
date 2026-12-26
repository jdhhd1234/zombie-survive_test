class_name ZoneCard
extends HudPanel
## 전황에서 구역을 누르면 뜨는 카드: 상태, 숫자 네 칸, 바로 내릴 수 있는 명령.

signal move_pressed(zone_id: int)
signal shell_pressed(zone_id: int)
signal rescue_pressed(zone_id: int)

const WIDTH: float = 340.0
const STATS: Array[String] = ["좀비", "생존자", "보급", "위협"]
const MAX_THREAT: int = 5
const ZOMBIES_PER_THREAT: int = 300

var zone_id: int = -1

var _badge: Label
var _title: Label
var _note: Label
var _values: Array[Label] = []
var _shell: Button
var _rescue: Button


func setup() -> void:
    custom_minimum_size = Vector2(WIDTH, 0.0)
    visible = false
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 7)
    add_child(column)
    var top := HBoxContainer.new()
    column.add_child(top)
    _badge = HudStyle.small("")
    _badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    top.add_child(_badge)
    var close := Button.new()
    close.text = "×"
    close.focus_mode = Control.FOCUS_NONE
    close.pressed.connect(func() -> void: visible = false)
    top.add_child(close)
    _title = HudStyle.title("")
    _title.add_theme_font_size_override("font_size", 21)
    column.add_child(_title)
    column.add_child(HudStyle.rule())

    var stats := HBoxContainer.new()
    stats.add_theme_constant_override("separation", 4)
    column.add_child(stats)
    for stat in STATS:
        _values.append(HudStyle.stat(stats, stat))
    _note = HudStyle.small("")
    column.add_child(_note)

    var orders := HBoxContainer.new()
    orders.add_theme_constant_override("separation", 5)
    column.add_child(orders)
    _add_order(orders, "부대 이동", move_pressed)
    _shell = _add_order(orders, "포격", shell_pressed)
    _rescue = _add_order(orders, "생존자 구조", rescue_pressed)


func open(id: int) -> void:
    visible = id != zone_id or not visible
    zone_id = id


func refresh(zones: Array[Zone], support: FireSupport, supply: Supply) -> void:
    if not visible:
        return
    var zone := zones[zone_id]
    _title.text = zone.display_name
    _badge.text = "점령 필요"
    _note.text = "좀비를 모두 잡으면 통제 구역이 되어 보급이 들어온다."
    var color := HudStyle.ALARM_COLOR
    if zone.controlled:
        _badge.text = "통제 구역"
        color = HudStyle.GOOD_COLOR
        _note.text = "지키는 병력이 없으면 습격에 다시 무너진다."
    _badge.add_theme_color_override("font_color", color)
    var known := zone.known_zombies
    var level := MAX_THREAT
    _values[0].text = "?"
    if zone.controlled:
        known = zone.threat
    if known >= 0:
        _values[0].text = "%d" % known
        level = clampi(
                ceili(float(known) / ZOMBIES_PER_THREAT), 0, MAX_THREAT)
    _values[1].text = "%d" % zone.survivors
    _values[2].text = "%d·%d·%d" % [
        zone.income.x, zone.income.y, zone.income.z]
    _values[3].text = "◆".repeat(level) + "◇".repeat(MAX_THREAT - level)
    _shell.disabled = not support.blocker(
            FireSupport.Kind.ARTILLERY, supply).is_empty()
    _rescue.disabled = (not zone.controlled or zone.survivors == 0
            or not support.blocker(FireSupport.Kind.EVAC, supply).is_empty())


func _add_order(parent: Control, text: String, order: Signal) -> Button:
    var button := HudStyle.command_button(Vector2(0.0, 34.0))
    button.text = text
    button.pressed.connect(func() -> void: order.emit(zone_id))
    parent.add_child(button)
    return button
