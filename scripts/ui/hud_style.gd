class_name HudStyle
extends RefCounted
## HUD 공통 모양: 어두운 청색 패널, 제목 글씨, 납작한 단추.

const PANEL_COLOR := Color(0.04, 0.06, 0.08, 0.78)
const BORDER_COLOR := Color(0.32, 0.44, 0.52, 0.7)
const TITLE_COLOR := Color(0.62, 0.8, 0.9)
const ACCENT := Color(1.0, 0.82, 0.35)
const ALARM_COLOR := Color(1.0, 0.38, 0.3)


static func make_theme() -> Theme:
    var theme := Theme.new()
    theme.set_stylebox("panel", "PanelContainer",
            _box(PANEL_COLOR, BORDER_COLOR, 9.0))
    theme.set_font_size("font_size", "Label", 14)
    theme.set_font_size("font_size", "Button", 14)
    var idle := Color(0.12, 0.16, 0.2, 0.85)
    theme.set_stylebox("normal", "Button", _box(idle, Color.TRANSPARENT, 4.0))
    theme.set_stylebox("disabled", "Button",
            _box(Color(idle, 0.4), Color.TRANSPARENT, 4.0))
    theme.set_stylebox("hover", "Button",
            _box(idle.lightened(0.12), BORDER_COLOR, 4.0))
    theme.set_stylebox("pressed", "Button",
            _box(Color(0.3, 0.26, 0.12, 0.9), ACCENT, 4.0))
    return theme


static func selection_box() -> StyleBoxFlat:
    return _box(Color(ACCENT, 0.12), ACCENT, 0.0)


static func title(text: String) -> Label:
    var label := Label.new()
    label.text = text
    label.add_theme_font_size_override("font_size", 16)
    label.add_theme_color_override("font_color", TITLE_COLOR)
    return label


static func _box(fill: Color, border: Color, margin: float) -> StyleBoxFlat:
    var box := StyleBoxFlat.new()
    box.bg_color = fill
    box.border_color = border
    box.set_border_width_all(1)
    box.set_content_margin_all(margin)
    return box
