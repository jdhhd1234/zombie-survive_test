class_name HudStyle
extends RefCounted
## HUD 공통 모양: 반투명 패널, 제목 글씨, 막대 색.

const PANEL_COLOR := Color(0.07, 0.09, 0.08, 0.82)
const BORDER_COLOR := Color(0.45, 0.52, 0.38, 0.9)
const TITLE_COLOR := Color(0.95, 0.85, 0.5)

static var _fills: Dictionary = {}


static func make_theme() -> Theme:
    var theme := Theme.new()
    var panel := StyleBoxFlat.new()
    panel.bg_color = PANEL_COLOR
    panel.border_color = BORDER_COLOR
    panel.set_border_width_all(1)
    panel.set_corner_radius_all(4)
    panel.set_content_margin_all(10)
    theme.set_stylebox("panel", "PanelContainer", panel)
    theme.set_font_size("font_size", "Label", 15)
    theme.set_font_size("font_size", "Button", 15)
    return theme


static func selection_box() -> StyleBoxFlat:
    var box := StyleBoxFlat.new()
    box.bg_color = Color(0.55, 0.85, 0.45, 0.15)
    box.border_color = Color(0.65, 0.95, 0.5, 0.9)
    box.set_border_width_all(1)
    return box


static func title(text: String) -> Label:
    var label := Label.new()
    label.text = text
    label.add_theme_font_size_override("font_size", 18)
    label.add_theme_color_override("font_color", TITLE_COLOR)
    return label


static func fill(color: Color) -> StyleBoxFlat:
    if not _fills.has(color):
        var box := StyleBoxFlat.new()
        box.bg_color = color
        box.set_corner_radius_all(3)
        _fills[color] = box
    return _fills[color]
