class_name SupportBar
extends MarginContainer
## 오른쪽 지원 명령 단추: 비용, 재정비 시간, 고른 지원 강조.

signal support_pressed(kind: int)

const KEYS: Array[String] = ["Z", "X", "C", "V"]
const HINTS: Array[String] = [
    "곡사포 9발을 찍은 곳에 퍼붓는다. 4초 뒤 떨어진다.",
    "공격 헬기가 찍은 곳을 돌며 기관포와 로켓을 쏜다.",
    "예비대 8명을 줄로 내린다. 막힌 도로나 옥외 어디든 보낼 수 있다.",
    "통제 구역의 생존자를 30명까지 태운다. 착륙지에 좀비가 있으면 못 내린다.",
]

var _note: Label
var _buttons: Array[Button] = []


func setup() -> void:
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 5)
    add_child(column)
    _note = HudStyle.header(column, "지원 명령")
    var grid := GridContainer.new()
    grid.columns = 2
    grid.add_theme_constant_override("h_separation", 5)
    grid.add_theme_constant_override("v_separation", 5)
    column.add_child(grid)
    for kind in FireSupport.NAMES.size():
        var button := HudStyle.command_button(Vector2(0.0, 44.0))
        button.toggle_mode = true
        button.tooltip_text = HINTS[kind]
        button.pressed.connect(support_pressed.emit.bind(kind))
        grid.add_child(button)
        _buttons.append(button)


func refresh(support: FireSupport, supply: Supply, pending: int) -> void:
    _note.text = "예비대 %d명" % support.reserve_count()
    for kind in _buttons.size():
        var button := _buttons[kind]
        var reason := support.blocker(kind, supply)
        var line := _cost_text(kind)
        if not reason.is_empty():
            line = reason
        button.text = "[%s] %s\n%s" % [
            KEYS[kind], FireSupport.NAMES[kind], line]
        button.disabled = not reason.is_empty()
        button.set_pressed_no_signal(kind == pending)


func _cost_text(kind: int) -> String:
    if FireSupport.SHELL_COSTS[kind] > 0:
        return "포탄 %d" % FireSupport.SHELL_COSTS[kind]
    return "연료 %d" % FireSupport.FUEL_COSTS[kind]
