class_name UnitCard
extends Button
## 아래 상태창의 카드 한 장: 이름, 오른쪽 짧은 정보, 상태, 막대.

var _name: Label
var _note: Label
var _state: Label
var _bar: ProgressBar


func _init(size_px: Vector2) -> void:
    toggle_mode = true
    focus_mode = Control.FOCUS_NONE
    custom_minimum_size = size_px
    var column := VBoxContainer.new()
    column.mouse_filter = Control.MOUSE_FILTER_IGNORE
    column.add_theme_constant_override("separation", 1)
    add_child(column)
    column.set_anchors_and_offsets_preset(
            Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
    var row := HBoxContainer.new()
    row.mouse_filter = Control.MOUSE_FILTER_IGNORE
    column.add_child(row)
    _name = HudStyle.small("")
    _name.add_theme_font_size_override("font_size", 13)
    _name.add_theme_color_override("font_color", HudStyle.TEXT_COLOR)
    _name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    _name.clip_text = true
    row.add_child(_name)
    _note = HudStyle.small("")
    row.add_child(_note)
    _state = HudStyle.small("")
    _state.size_flags_vertical = Control.SIZE_EXPAND_FILL
    _state.clip_text = true
    column.add_child(_state)
    _bar = HudStyle.bar(3.0)
    column.add_child(_bar)


func show_unit(
        unit_name: String, note: String, state: String, color: Color,
        ratio: float
) -> void:
    _name.text = unit_name
    _note.text = note
    _state.text = state
    _state.add_theme_color_override("font_color", color)
    _bar.value = ratio
    _bar.modulate = color
