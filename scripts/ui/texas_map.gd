class_name TexasMap
extends Control
## 텍사스 작전 지역 지도: 땅, 강, 고속도로, 도시, 점령할 지역의 표식.
## 땅은 셰이더가 만들고, 나머지는 경도와 위도로 적은 자리에 그린다.

signal region_pressed(id: StringName)

const VIEW_CENTER := Vector2(-100.7, 30.62)  # 화면 가운데의 경도, 위도
const VIEW_HEIGHT: float = 7.0  # 화면 세로에 담는 위도
const LONGITUDE_SCALE: float = 0.857  # 위도 31도에서 경도 1도의 길이
const NODE_SIDE: float = 42.0
const BEACON_TIME: float = 2.4
# 텍사스의 윤곽(경도, 위도). 해안은 어림으로 그렸다
const OUTLINE: Array[Vector2] = [
    Vector2(-103.04, 36.5), Vector2(-100.0, 36.5), Vector2(-100.0, 34.56),
    Vector2(-99.2, 34.3), Vector2(-98.1, 34.13), Vector2(-97.2, 33.85),
    Vector2(-96.4, 33.75), Vector2(-95.3, 33.88), Vector2(-94.48, 33.64),
    Vector2(-94.04, 33.55), Vector2(-94.04, 32.0), Vector2(-93.55, 31.2),
    Vector2(-93.7, 30.3), Vector2(-93.85, 29.7), Vector2(-94.7, 29.35),
    Vector2(-95.3, 28.9), Vector2(-96.4, 28.35), Vector2(-97.15, 27.7),
    Vector2(-97.4, 26.9), Vector2(-97.15, 25.96), Vector2(-98.2, 26.06),
    Vector2(-99.1, 26.4), Vector2(-99.5, 27.5), Vector2(-100.3, 28.3),
    Vector2(-100.7, 29.1), Vector2(-101.4, 29.77), Vector2(-102.3, 29.88),
    Vector2(-102.8, 29.3), Vector2(-103.2, 28.98), Vector2(-104.0, 29.3),
    Vector2(-104.6, 29.9), Vector2(-104.9, 30.6), Vector2(-106.0, 31.4),
    Vector2(-106.6, 31.8), Vector2(-106.6, 32.0), Vector2(-103.06, 32.0),
]
# 해안선 동쪽의 바다. 나머지 땅은 이웃 주와 멕시코다
const GULF: Array[Vector2] = [
    Vector2(-90.0, 29.6), Vector2(-91.5, 29.6), Vector2(-92.6, 29.6),
    Vector2(-93.85, 29.7), Vector2(-94.7, 29.35), Vector2(-95.3, 28.9),
    Vector2(-96.4, 28.35), Vector2(-97.15, 27.7), Vector2(-97.4, 26.9),
    Vector2(-97.15, 25.96), Vector2(-97.4, 25.0), Vector2(-97.8, 23.0),
    Vector2(-90.0, 23.0),
]
const RIVERS: Array = [
    [
        Vector2(-99.6, 33.2), Vector2(-98.2, 32.7), Vector2(-97.5, 32.2),
        Vector2(-97.13, 31.56), Vector2(-96.6, 30.9), Vector2(-96.1, 30.0),
        Vector2(-95.4, 28.95),
    ],
    [
        Vector2(-101.0, 32.0), Vector2(-99.9, 31.5), Vector2(-98.4, 30.75),
        Vector2(-97.7, 30.25), Vector2(-96.6, 29.6), Vector2(-95.98, 28.65),
    ],
    [
        Vector2(-99.7, 29.9), Vector2(-98.9, 29.8), Vector2(-98.1, 29.6),
        Vector2(-97.2, 28.8), Vector2(-96.85, 28.45),
    ],
]
const ROADS: Array = [
    [
        Vector2(-97.1, 34.0), Vector2(-96.9, 32.8), Vector2(-97.15, 31.55),
        Vector2(-97.4, 31.08), Vector2(-97.74, 30.27), Vector2(-98.5, 29.42),
        Vector2(-99.5, 27.5),
    ],
    [
        Vector2(-93.7, 30.1), Vector2(-95.37, 29.76), Vector2(-98.5, 29.42),
        Vector2(-100.9, 29.36),
    ],
    [
        Vector2(-96.9, 32.8), Vector2(-96.2, 31.5), Vector2(-95.37, 29.76),
    ],
    [
        Vector2(-106.4, 31.7), Vector2(-104.8, 31.05), Vector2(-102.9, 30.9),
        Vector2(-100.5, 30.5), Vector2(-98.5, 29.42),
    ],
    [
        Vector2(-104.0, 30.3), Vector2(-103.66, 30.36),
        Vector2(-102.4, 30.15), Vector2(-100.9, 29.36),
    ],
]
const CITIES: Dictionary = {
    "댈러스": Vector2(-96.8, 32.78), "오스틴": Vector2(-97.74, 30.27),
    "휴스턴": Vector2(-95.37, 29.76), "샌앤젤로": Vector2(-100.44, 31.46),
    "코퍼스크리스티": Vector2(-97.4, 27.8), "러레이도": Vector2(-99.5, 27.53),
    "엘패소": Vector2(-106.3, 31.76), "미들랜드": Vector2(-102.08, 32.0),
}
const OUTSIDE: float = 0.4  # 텍사스 밖의 땅을 이만큼만 밝힌다
const LAND := Color(0.62, 0.62, 0.6)
const BORDER := Color(0.78, 0.68, 0.44, 0.9)
const RIVER := Color(0.3, 0.45, 0.52, 0.9)
const ROAD := Color(0.75, 0.68, 0.52, 0.4)

var chosen: StringName = Region.ALPINE

var _time: float = 0.0
var _font: Font
var _back: ColorRect
var _gulf: Polygon2D
var _texas: Polygon2D
var _overlay := Control.new()
var _buttons: Dictionary = {}  # 지역 -> Button


func setup(font: Font) -> void:
    _font = font
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    _back = ColorRect.new()
    _back.material = _ground(false, OUTSIDE)
    _back.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(_back)
    # 이웃 땅은 같은 땅을 어둡게 그려 뒤에 깔고, 그 위에 바다와 텍사스를 덮는다.
    _gulf = _polygon(_ground(true, 1.0))
    _texas = _polygon(_ground(false, 1.0))
    _overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _overlay.draw.connect(_draw_overlay)
    add_child(_overlay)
    for id in Region.ORDER:
        var button := Button.new()
        button.focus_mode = Control.FOCUS_NONE
        button.flat = true
        button.size = Vector2.ONE * NODE_SIDE
        button.pressed.connect(region_pressed.emit.bind(id))
        add_child(button)
        _buttons[id] = button
    resized.connect(_arrange)
    _arrange()


func _process(delta: float) -> void:
    _time += delta
    _overlay.queue_redraw()


func _ground(sea: bool, light: float) -> ShaderMaterial:
    var material := ShaderMaterial.new()
    material.shader = load("res://assets/shaders/campaign_map.gdshader")
    material.set_shader_parameter("is_sea", sea)
    material.set_shader_parameter("light", light)
    return material


func _polygon(material: ShaderMaterial) -> Polygon2D:
    var shape := Polygon2D.new()
    shape.material = material
    # UV를 쓰려면 텍스처가 있어야 한다.
    shape.texture = ImageTexture.create_from_image(
            Image.create_empty(1, 1, false, Image.FORMAT_L8))
    add_child(shape)
    return shape


func _arrange() -> void:
    _back.size = size
    _overlay.size = size
    _shape(_gulf, GULF)
    _shape(_texas, OUTLINE)
    for id: StringName in _buttons:
        _buttons[id].position = (_place(Region.new(id).at)
                - Vector2.ONE * NODE_SIDE * 0.5)


## UV를 화면 전체에 맞춰 이웃 땅과 무늬가 이어지게 한다.
func _shape(polygon: Polygon2D, border: Array[Vector2]) -> void:
    var corners: PackedVector2Array = []
    var uvs: PackedVector2Array = []
    for point in border:
        corners.append(_place(point))
        uvs.append(corners[-1] / size)
    polygon.polygon = corners
    polygon.uv = uvs


func _place(point: Vector2) -> Vector2:
    var scale_px := size.y / VIEW_HEIGHT
    return size * 0.5 + Vector2(
            (point.x - VIEW_CENTER.x) * LONGITUDE_SCALE,
            VIEW_CENTER.y - point.y) * scale_px


func _path(points: Array) -> PackedVector2Array:
    var placed: PackedVector2Array = []
    for point: Vector2 in points:
        placed.append(_place(point))
    return placed


func _draw_overlay() -> void:
    for river: Array in RIVERS:
        _overlay.draw_polyline(_path(river), RIVER, 2.5, true)
    for road: Array in ROADS:
        _overlay.draw_polyline(_path(road), ROAD, 2.0, true)
    var border := _path(OUTLINE)
    border.append(border[0])
    _overlay.draw_polyline(border, Color(0.0, 0.0, 0.0, 0.5), 6.0, true)
    _overlay.draw_polyline(border, BORDER, 2.0, true)
    for city: String in CITIES:
        var at := _place(CITIES[city])
        _overlay.draw_circle(at, 3.0, LAND)
        _text(at + Vector2(0.0, 18.0), city, LAND, 13)
    for id in Region.ORDER:
        for need in Region.new(id).needs:
            _draw_advance(Region.new(need).at, Region.new(id).at,
                    Campaign.is_open(id))
    for id in Region.ORDER:
        _draw_region(Region.new(id))


## 먼저 점령할 지역에서 다음 지역으로 이어지는 점선
func _draw_advance(from: Vector2, to: Vector2, open: bool) -> void:
    var color := Color(HudStyle.DIM_COLOR, 0.8)
    if open:
        color = HudStyle.ACCENT
    _overlay.draw_dashed_line(_place(from), _place(to), color, 3.0, 9.0)


func _draw_region(region: Region) -> void:
    var at := _place(region.at)
    var color := HudStyle.ALARM_COLOR
    var note := "감염 지역"
    if Campaign.is_held(region.id):
        color = HudStyle.GOOD_COLOR
        note = "점령 완료"
    elif not Campaign.is_open(region.id):
        color = HudStyle.DIM_COLOR
        note = "진입 불가"
    else:
        var share := fmod(_time, BEACON_TIME) / BEACON_TIME
        _overlay.draw_arc(at, NODE_SIDE * (0.6 + share * 0.9), 0.0, TAU, 40,
                Color(color, 1.0 - share), 2.0, true)
    var box := Rect2(at - Vector2.ONE * NODE_SIDE * 0.5,
            Vector2.ONE * NODE_SIDE)
    _overlay.draw_rect(box, HudStyle.PANEL_COLOR)
    _overlay.draw_rect(box, color, false, 2.0)
    if region.id == chosen:
        _overlay.draw_rect(box.grow(6.0), HudStyle.ACCENT, false, 2.0)
    _overlay.draw_colored_polygon([
        at + Vector2(-6.0, -11.0), at + Vector2(12.0, -4.0),
        at + Vector2(-6.0, 3.0),
    ], color)
    _overlay.draw_line(at + Vector2(-7.0, -12.0), at + Vector2(-7.0, 13.0),
            color, 2.0)
    # 웨이코와 킬린-템플은 가까워서 이름을 바깥쪽으로 벌린다.
    var side := 1.0
    if region.id == Region.KILLEEN or region.id == Region.WACO:
        side = -1.0
    var gap := Vector2((NODE_SIDE * 0.5 + 58.0) * side, 0.0)
    _text(at + gap, region.display_name, HudStyle.TITLE_COLOR, 17)
    _text(at + gap + Vector2(0.0, 17.0), note, color, 12)


func _text(at: Vector2, text: String, color: Color, size_px: int) -> void:
    var width := _font.get_string_size(
            text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
    var start := at - Vector2(width * 0.5, 0.0)
    _overlay.draw_string_outline(_font, start, text,
            HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 6, Color(0, 0, 0, 0.8))
    _overlay.draw_string(_font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1,
            size_px, color)
