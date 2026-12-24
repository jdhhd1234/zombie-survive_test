class_name BuildPanel
extends PanelContainer
## 오른쪽 건설과 생산 단추: 비용, 막힌 이유, 남은 시간.

signal build_pressed(kind: int)
signal produce_pressed(kind: int)

const BUILD_KEYS: Array[String] = ["5", "6", "7", "8", "9"]
const PRODUCE_KEYS: Array[String] = ["T", "Y", "U", "I", "O"]
const BUILD_HINTS: Array[String] = [
    "헬기가 멀리 있는 기지 대신 가까운 착륙장으로 돌아와 재정비한다.",
    "전차와 포크레인을 생산한다.",
    "전사한 자리를 중급 신병으로 채우고, 곁에서 쉬는 병사를 상급까지 훈련한다.",
    "보급이 늘고, 둘레의 병사가 피로를 풀고, 주변을 멀리 감시한다.",
    "160m 안의 생존자가 걸어와 피난한다. 정원 100명을 넘으면 버림받는다.",
]
const PRODUCE_HINTS: Array[String] = [
    "M1A2와 T-90을 번갈아 만든다.",
    "시설을 빠르게 짓는 건설 장비를 만든다.",
    "전사자의 빈자리를 신병 5명으로 채운다.",
    "병사 12명을 태우는 빠른 장갑차. 무장은 12.7mm 기총뿐이다.",
    "병사 8명을 태우고 25mm 기관포와 TOW 미사일로 싸운다.",
]

var _note: Label
var _builds: Array[Button] = []
var _products: Array[Button] = []


func setup() -> void:
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 5)
    add_child(column)
    _note = HudStyle.header(column, "건설 · 생산")
    var grid := GridContainer.new()
    grid.columns = 2
    grid.add_theme_constant_override("h_separation", 5)
    grid.add_theme_constant_override("v_separation", 5)
    column.add_child(grid)
    for kind in Structure.NAMES.size():
        var button := _add_button(grid, BUILD_HINTS[kind])
        button.toggle_mode = true
        button.pressed.connect(build_pressed.emit.bind(kind))
        _builds.append(button)
    for kind in Production.NAMES.size():
        var button := _add_button(grid, PRODUCE_HINTS[kind])
        button.pressed.connect(produce_pressed.emit.bind(kind))
        _products.append(button)


## blockers: 생산 종류마다 막힌 이유. 비어 있으면 시킬 수 있다.
func refresh(
        supply: Supply, pending: int, blockers: PackedStringArray
) -> void:
    _note.text = "자재 %d" % supply.materials
    for kind in _builds.size():
        var button := _builds[kind]
        button.text = "[%s] %s\n자재 %d" % [
            BUILD_KEYS[kind], Structure.NAMES[kind], Structure.COSTS[kind]]
        button.disabled = supply.materials < Structure.COSTS[kind]
        button.set_pressed_no_signal(kind == pending)
    for kind in _products.size():
        var line := "자재 %d" % Production.MATERIAL_COSTS[kind]
        if Production.FUEL_COSTS[kind] > 0:
            line += " 연료 %d" % Production.FUEL_COSTS[kind]
        if not blockers[kind].is_empty():
            line = blockers[kind]
        _products[kind].text = "[%s] %s\n%s" % [
            PRODUCE_KEYS[kind], Production.NAMES[kind], line]
        _products[kind].disabled = not blockers[kind].is_empty()


func _add_button(parent: Control, hint: String) -> Button:
    var button := HudStyle.command_button(Vector2(0.0, 40.0))
    button.add_theme_font_size_override("font_size", HudStyle.SMALL)
    button.tooltip_text = hint
    parent.add_child(button)
    return button
