class_name SupportBar
extends PanelContainer
## 아래 가운데 지원 요청 단추: 비용, 재정비 시간, 고른 지원 강조.

signal support_pressed(kind: int)

const KEYS: Array[String] = ["Z", "X", "C", "V"]
const HINTS: Array[String] = [
    "곡사포 9발을 찍은 곳에 퍼붓는다. 4초 뒤 떨어진다.",
    "공격 헬기가 찍은 곳을 돌며 기관포와 로켓을 쏜다.",
    "예비대 8명을 줄로 내린다. 막힌 도로나 옥외 어디든 보낼 수 있다.",
    "통제 구역의 생존자를 30명까지 태운다. 착륙지에 좀비가 있으면 못 내린다.",
]

var _buttons: Array[Button] = []


func setup() -> void:
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation", 8)
    add_child(row)
    for kind in FireSupport.NAMES.size():
        var button := Button.new()
        button.toggle_mode = true
        button.focus_mode = Control.FOCUS_NONE
        button.custom_minimum_size = Vector2(150, 58)
        button.tooltip_text = HINTS[kind]
        button.pressed.connect(support_pressed.emit.bind(kind))
        row.add_child(button)
        _buttons.append(button)


func refresh(support: FireSupport, supply: Supply, pending: int) -> void:
    for kind in _buttons.size():
        var button := _buttons[kind]
        var reason := support.blocker(kind, supply)
        var line := _cost_text(kind)
        if kind == FireSupport.Kind.AIRLIFT:
            line += "  예비 %d" % support.reserve_count()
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
