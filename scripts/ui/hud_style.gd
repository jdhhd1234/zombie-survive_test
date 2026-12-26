class_name HudStyle
extends RefCounted
## HUD 공통 모양: 숯색 창과 금색 강조, 제목 글씨, 납작한 단추, 상태 막대.

const PANEL_COLOR := Color(0.055, 0.052, 0.046, 0.92)
const BORDER_COLOR := Color(0.38, 0.33, 0.22, 0.75)
const BUTTON_COLOR := Color(0.115, 0.108, 0.092, 0.95)
const TITLE_COLOR := Color(0.95, 0.9, 0.78)
const TEXT_COLOR := Color(0.91, 0.89, 0.84)
const DIM_COLOR := Color(0.6, 0.57, 0.5)
const ACCENT := Color(0.93, 0.72, 0.3)
const ALARM_COLOR := Color(1.0, 0.38, 0.3)
const GOOD_COLOR := Color(0.5, 0.88, 0.58)
const MOVE_COLOR := Color(0.5, 0.8, 1.0)
const FIGHT_COLOR := Color(1.0, 0.6, 0.4)
const CORNER: int = 2
const SMALL: int = 12


static func make_theme() -> Theme:
    var theme := Theme.new()
    var panel := _box(PANEL_COLOR, BORDER_COLOR, 9.0)
    theme.set_stylebox("panel", "PanelContainer", panel)
    theme.set_font_size("font_size", "Label", 14)
    theme.set_font_size("font_size", "Button", 13)
    theme.set_font_size("font_size", "TooltipLabel", 13)
    theme.set_color("font_color", "Label", TEXT_COLOR)
    theme.set_color("font_color", "Button", TEXT_COLOR)
    theme.set_color("font_disabled_color", "Button", DIM_COLOR)
    theme.set_stylebox("normal", "Button",
            _box(BUTTON_COLOR, Color(BORDER_COLOR, 0.35), 4.0))
    theme.set_stylebox("disabled", "Button",
            _box(Color(BUTTON_COLOR, 0.45), Color.TRANSPARENT, 4.0))
    theme.set_stylebox("hover", "Button",
            _box(BUTTON_COLOR.lightened(0.09), Color(ACCENT, 0.7), 4.0))
    var pressed := _box(Color(0.27, 0.23, 0.1, 0.95), ACCENT, 4.0)
    theme.set_stylebox("pressed", "Button", pressed)
    theme.set_stylebox("hover_pressed", "Button", pressed)
    theme.set_stylebox("panel", "TooltipPanel",
            _box(Color(PANEL_COLOR, 0.97), BORDER_COLOR, 6.0))
    return theme


## 위 막대의 감염 현황처럼 색을 띤 알약 모양 바탕
static func pill(color: Color) -> StyleBoxFlat:
    var box := _box(Color(color, 0.2), Color(color, 0.75), 4.0)
    box.set_corner_radius_all(14)
    box.content_margin_left = 14.0
    box.content_margin_right = 14.0
    return box


static func icon_box(color: Color) -> StyleBoxFlat:
    return _box(Color(color, 0.16), Color(color, 0.5), 3.0)


## 얇은 가로줄
static func rule() -> ColorRect:
    var line := ColorRect.new()
    line.color = Color(ACCENT, 0.45)
    line.custom_minimum_size = Vector2(0.0, 1.0)
    line.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return line


## 큰 값 아래에 작은 이름을 단 칸. 값 글자를 돌려준다.
static func stat(parent: Control, text: String) -> Label:
    var column := VBoxContainer.new()
    column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    column.add_theme_constant_override("separation", 0)
    parent.add_child(column)
    var value := Label.new()
    value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    value.add_theme_color_override("font_color", ACCENT)
    column.add_child(value)
    var note := small(text)
    note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    column.add_child(note)
    return value


static func selection_box() -> StyleBoxFlat:
    return _box(Color(ACCENT, 0.12), ACCENT, 0.0)


static func title(text: String) -> Label:
    var label := Label.new()
    label.text = text
    label.add_theme_font_size_override("font_size", 15)
    label.add_theme_color_override("font_color", TITLE_COLOR)
    return label


static func small(text: String) -> Label:
    var label := Label.new()
    label.text = text
    label.add_theme_font_size_override("font_size", SMALL)
    label.add_theme_color_override("font_color", DIM_COLOR)
    label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return label


## 제목 왼쪽, 짧은 설명 오른쪽. 설명 글자를 돌려준다.
static func header(parent: Control, text: String) -> Label:
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 10)
    parent.add_child(row)
    row.add_child(title(text))
    var note := small("")
    note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    note.clip_text = true
    row.add_child(note)
    return note


## 0~1을 보여 주는 가는 막대
static func bar(height: float) -> ProgressBar:
    var progress := ProgressBar.new()
    progress.max_value = 1.0
    progress.step = 0.001
    progress.show_percentage = false
    progress.custom_minimum_size = Vector2(0.0, height)
    progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var back := StyleBoxFlat.new()
    back.bg_color = Color(0.0, 0.0, 0.0, 0.5)
    progress.add_theme_stylebox_override("background", back)
    var fill := StyleBoxFlat.new()
    fill.bg_color = Color.WHITE
    progress.add_theme_stylebox_override("fill", fill)
    return progress


static func command_button(size: Vector2) -> Button:
    var button := Button.new()
    button.focus_mode = Control.FOCUS_NONE
    button.custom_minimum_size = size
    button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    button.clip_text = true
    return button


static func _box(fill: Color, border: Color, margin: float) -> StyleBoxFlat:
    var box := StyleBoxFlat.new()
    box.bg_color = fill
    box.border_color = border
    box.set_border_width_all(1)
    box.set_corner_radius_all(CORNER)
    box.set_content_margin_all(margin)
    return box
