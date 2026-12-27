class_name CampaignScreen
extends Control
## 게임의 첫 화면. 텍사스 지도에서 점령할 지역을 고르고 작전을 시작한다.

const BATTLE_SCENE: String = "res://scenes/main.tscn"
const PICTURES: String = "res://assets/textures/campaign/"
const CARD_WIDTH: float = 420.0
const PICTURE_HEIGHT: float = 176.0
const LIST_WIDTH: float = 290.0
const MARGIN: float = 14.0
const MAX_THREAT: int = 5
const MAP_CREDIT: String = (
        "지도 자료 © OpenStreetMap contributors (ODbL)"
        + " · 라이선스: THIRD_PARTY_NOTICES.txt")

var _map := TexasMap.new()
var _library := AssetLibrary.new()
var _chosen: Region
var _rows: Dictionary = {}  # 지역 -> Button
var _status: Label
var _picture: TextureRect
var _badge: Label
var _title: Label
var _place: Label
var _values: Array[Label] = []
var _brief: Label
var _reward: Label
var _start: Button


func _ready() -> void:
    Campaign.restore()
    theme = HudStyle.make_theme()
    add_child(_map)
    _map.setup(_library.font)
    _map.region_pressed.connect(_choose)
    _build_top()
    _build_list()
    _build_card()
    _build_credit()
    var first := Region.ALPINE
    for id in Region.ORDER:
        if Campaign.is_open(id) and not Campaign.is_held(id):
            first = id
            break
    _choose(first)


func _unhandled_key_input(event: InputEvent) -> void:
    if event.is_pressed() and event.is_action(&"ui_accept"):
        _begin()


func _choose(id: StringName) -> void:
    _chosen = Region.new(id)
    _map.chosen = id
    for row: StringName in _rows:
        _rows[row].set_pressed_no_signal(row == id)
    _picture.texture = load(PICTURES + id + ".jpg")
    _title.text = _chosen.display_name
    _place.text = "텍사스 · %s · 인구 %d명" % [
        _chosen.place, _chosen.population]
    var zones := _chosen.zone_count
    if not _chosen.outpost.is_empty():
        zones += 1
    _values[0].text = "%d" % zones
    _values[1].text = "%d" % _chosen.zombie_count()
    _values[2].text = "%d" % ZoneRules.TOTAL_SURVIVORS
    _values[3].text = ("◆".repeat(_chosen.threat)
            + "◇".repeat(MAX_THREAT - _chosen.threat))
    _brief.text = _chosen.brief
    _reward.text = "점령 보상: %s" % _chosen.reward
    var open := Campaign.is_open(id)
    _start.disabled = not open
    _start.text = "작전 개시"
    _badge.text = "감염 지역"
    var color := HudStyle.ALARM_COLOR
    if Campaign.is_held(id):
        _badge.text = "점령 완료"
        _start.text = "다시 작전하기"
        color = HudStyle.GOOD_COLOR
    elif not open:
        _badge.text = "진입 불가"
        _start.text = "%s 점령 필요" % Region.new(
                _chosen.needs[0]).display_name
        color = HudStyle.DIM_COLOR
    _badge.add_theme_color_override("font_color", color)


func _begin() -> void:
    if _start.disabled:
        return
    Campaign.region = _chosen
    _start.disabled = true
    _start.text = "이동 중..."
    # 단추 글자가 바뀐 화면을 한 번 그린 뒤에 무거운 장면을 읽는다.
    await get_tree().process_frame
    await get_tree().process_frame
    get_tree().change_scene_to_file(BATTLE_SCENE)


func _build_top() -> void:
    var panel := HudPanel.new()
    add_child(panel)
    panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
    panel.offset_left = MARGIN
    panel.offset_right = -MARGIN
    panel.offset_top = MARGIN
    panel.offset_bottom = MARGIN + 50.0
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 12)
    panel.add_child(row)
    row.add_child(HudIcon.new(HudIcon.Kind.SHIELD, 22.0, HudStyle.ACCENT))
    var title := HudStyle.title("ZUnion · 텍사스 수복 작전")
    title.add_theme_font_size_override("font_size", 19)
    title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    row.add_child(title)
    _status = Label.new()
    _status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    _status.text = "점령 %d/%d" % [Campaign.held.size(), Region.ORDER.size()]
    if Campaign.is_complete():
        _status.text = "모든 지역을 되찾았다"
    row.add_child(_status)
    row.add_child(HudIcon.new(HudIcon.Kind.JET, 20.0, HudStyle.ACCENT))
    var air := Label.new()
    air.text = "공군 없음"
    if Campaign.has_air_force():
        air.text = "공군 사용 가능"
    row.add_child(air)


func _build_list() -> void:
    var panel := HudPanel.new()
    add_child(panel)
    panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
    panel.offset_left = -MARGIN - LIST_WIDTH
    panel.offset_right = -MARGIN
    panel.offset_top = MARGIN + 62.0
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 6)
    panel.add_child(column)
    HudStyle.header(column, "작전 지역")
    for id in Region.ORDER:
        var region := Region.new(id)
        var button := HudStyle.command_button(Vector2(0.0, 40.0))
        button.toggle_mode = true
        button.alignment = HORIZONTAL_ALIGNMENT_LEFT
        var state := "감염"
        if Campaign.is_held(id):
            state = "점령"
        elif not Campaign.is_open(id):
            state = "진입 불가"
        button.text = "  %s   %s" % [region.display_name, state]
        button.pressed.connect(_choose.bind(id))
        column.add_child(button)
        _rows[id] = button
    var reset := HudStyle.command_button(Vector2(0.0, 28.0))
    reset.add_theme_font_size_override("font_size", HudStyle.SMALL)
    reset.text = "처음부터 다시 (두 번 누르기)"
    reset.toggle_mode = true
    # 첫 번째에는 눌린 채로 두고, 다시 누르면 기록을 지운다.
    reset.toggled.connect(func(pressed: bool) -> void:
        if pressed:
            return
        Campaign.reset()
        Campaign.save()
        get_tree().reload_current_scene())
    column.add_child(reset)


## 실측 지도의 출처. ODbL 라이선스가 요구하는 표기다.
func _build_credit() -> void:
    var credit := HudStyle.small(MAP_CREDIT)
    add_child(credit)
    credit.set_anchors_and_offsets_preset(
            Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE,
            int(MARGIN))


func _build_card() -> void:
    var panel := HudPanel.new()
    add_child(panel)
    panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
    panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
    panel.offset_left = MARGIN
    panel.offset_right = MARGIN + CARD_WIDTH
    panel.offset_top = -MARGIN
    panel.offset_bottom = -MARGIN
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 8)
    panel.add_child(column)
    _picture = TextureRect.new()
    _picture.custom_minimum_size = Vector2(0.0, PICTURE_HEIGHT)
    _picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    _picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
    column.add_child(_picture)
    _badge = HudStyle.small("")
    column.add_child(_badge)
    _title = HudStyle.title("")
    _title.add_theme_font_size_override("font_size", 27)
    column.add_child(_title)
    _place = HudStyle.small("")
    column.add_child(_place)
    column.add_child(HudStyle.rule())
    var stats := HBoxContainer.new()
    column.add_child(stats)
    for stat: String in ["구역", "좀비", "생존자", "위협"]:
        _values.append(HudStyle.stat(stats, stat))
    column.add_child(HudStyle.rule())
    _brief = Label.new()
    _brief.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    column.add_child(_brief)
    _reward = Label.new()
    _reward.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _reward.add_theme_color_override("font_color", HudStyle.ACCENT)
    column.add_child(_reward)
    _start = HudStyle.command_button(Vector2(0.0, 46.0))
    _start.add_theme_font_size_override("font_size", 17)
    _start.pressed.connect(_begin)
    column.add_child(_start)
