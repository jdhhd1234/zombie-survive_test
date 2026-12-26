class_name ResourceChip
extends HBoxContainer
## 위쪽 막대의 물자 한 칸: 그림, 가진 양, 그 아래 들어오는 양.

const ICON_SIDE: float = 17.0
const VALUE_WIDTH: float = 58.0

var _value: Label
var _income: Label


func _init(icon: HudIcon.Kind, tint: Color, hint: String) -> void:
    tooltip_text = hint
    mouse_filter = Control.MOUSE_FILTER_STOP
    add_theme_constant_override("separation", 6)
    var box := PanelContainer.new()
    box.mouse_filter = Control.MOUSE_FILTER_IGNORE
    box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    box.add_theme_stylebox_override("panel", HudStyle.icon_box(tint))
    box.add_child(HudIcon.new(icon, ICON_SIDE, tint))
    add_child(box)
    var column := VBoxContainer.new()
    column.mouse_filter = Control.MOUSE_FILTER_IGNORE
    column.custom_minimum_size = Vector2(VALUE_WIDTH, 0.0)
    column.alignment = BoxContainer.ALIGNMENT_CENTER
    column.add_theme_constant_override("separation", -4)
    add_child(column)
    _value = Label.new()
    _value.add_theme_font_size_override("font_size", 15)
    column.add_child(_value)
    _income = HudStyle.small("")
    _income.add_theme_font_size_override("font_size", 11)
    _income.add_theme_color_override("font_color", HudStyle.GOOD_COLOR)
    column.add_child(_income)


func show_amount(amount: int, income: String, low: bool) -> void:
    _value.text = "%d" % amount
    _income.text = income
    var color := HudStyle.TEXT_COLOR
    if low:
        color = HudStyle.ALARM_COLOR
    _value.add_theme_color_override("font_color", color)
