class_name BuildPanel
extends MarginContainer
## 오른쪽 건설과 생산 단추: 비용, 막힌 이유, 남은 시간.

signal build_pressed(kind: int)
signal produce_pressed(kind: int)

const BUILD_KEYS: Array[String] = ["5", "6", "7", "8", "9"]
const PRODUCE_KEYS: Array[String] = [
    "T", "Y", "U", "I", "O", "P", "N", "0",
]
const BUILD_HINTS: Array[String] = [
    "공격 헬기나 수송 헬기를 한 대 더 둘 수 있고, 가까운 헬기가 돌아와 쉰다.",
    "전차와 장갑차, 공병 장비를 생산한다.",
    "전사한 자리를 중급 신병으로 채우고, 곁에서 쉬는 병사를 상급까지 훈련한다.",
    "보급이 늘고, 병사가 쉬고, 차량과 헬기가 탄약을 채운다. 주변을 멀리 감시한다.",
    "160m 안의 생존자가 걸어와 피난한다. 정원 100명을 넘으면 버림받는다.",
]
const PRODUCE_HINTS: Array[String] = [
    "M1A2를 만든다. 120mm 포탄 40발을 싣는다.",
    "시설을 빠르게 짓는 건설 장비를 만든다.",
    "전사자의 빈자리를 신병 5명으로 채운다.",
    "병사 12명을 태우는 빠른 장갑차. 무장은 12.7mm 기총뿐이다.",
    "병사 8명을 태우고 25mm 고폭탄을 열 발씩 이어 쏜다.",
    "짓고, 곁의 차를 고치고, 도저날로 시체 더미를 민다.",
    "빈 헬기착륙장에 공격 헬기 한 대를 더한다.",
    "빈 헬기착륙장에 수송 헬기 한 대를 더한다. 구조와 강습을 함께 할 수 있다.",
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
