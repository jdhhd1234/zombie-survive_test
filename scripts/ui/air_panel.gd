class_name AirPanel
extends MarginContainer
## 공군: 전투기 한 대와 무장을 고르고 출격 단추를 누른 뒤 지도에서 표적을 찍는다.

signal sortie_pressed(jet_id: int, munition: int)

const JET_HEIGHT: float = 44.0
const MUNITION_HEIGHT: float = 36.0

var jet_id: int = 0
var munition: int = Munition.Kind.MK82

var _jets: Array[Button] = []
var _munitions: Array[Button] = []
var _detail: Label
var _launch: Button


func setup() -> void:
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 5)
    add_child(column)
    var hangar := HBoxContainer.new()
    hangar.add_theme_constant_override("separation", 5)
    column.add_child(hangar)
    for i in AirForce.new().jets.size():
        var button := HudStyle.command_button(Vector2(0.0, JET_HEIGHT))
        button.toggle_mode = true
        button.add_theme_font_size_override("font_size", HudStyle.SMALL)
        button.pressed.connect(func() -> void: jet_id = i)
        hangar.add_child(button)
        _jets.append(button)
    var rack := GridContainer.new()
    rack.columns = 3
    rack.add_theme_constant_override("h_separation", 5)
    rack.add_theme_constant_override("v_separation", 5)
    column.add_child(rack)
    for kind in Munition.NAMES.size():
        var button := HudStyle.command_button(Vector2(0.0, MUNITION_HEIGHT))
        button.toggle_mode = true
        button.add_theme_font_size_override("font_size", HudStyle.SMALL)
        button.tooltip_text = Munition.DETAILS[kind]
        button.pressed.connect(func() -> void: munition = kind)
        rack.add_child(button)
        _munitions.append(button)
    _detail = HudStyle.small("")
    _detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _detail.custom_minimum_size = Vector2(0.0, 34.0)
    column.add_child(_detail)
    _launch = HudStyle.command_button(Vector2(0.0, 34.0))
    _launch.toggle_mode = true
    _launch.pressed.connect(func() -> void:
        sortie_pressed.emit(jet_id, munition))
    column.add_child(_launch)


func next_munition() -> void:
    munition = (munition + 1) % Munition.NAMES.size()


func next_jet() -> void:
    jet_id = (jet_id + 1) % _jets.size()


func refresh(force: AirForce, supply: Supply, aiming: bool) -> void:
    for i in _jets.size():
        var jet := force.jets[i]
        var state := "대기"
        if jet.is_flying():
            state = "출격 중"
        elif jet.phase == Jet.Phase.REARMING:
            state = "재무장 %d초" % ceili(jet.wait)
        _jets[i].text = "%s\n%s" % [jet.display_name.get_slice(" ", 0), state]
        _jets[i].tooltip_text = "%s · 출격 연료 %d" % [
            jet.display_name, jet.fuel]
        _jets[i].set_pressed_no_signal(i == jet_id)
    for kind in _munitions.size():
        _munitions[kind].text = "%s ×%d" % [
            Munition.NAMES[kind], force.jets[jet_id].loads[kind]]
        _munitions[kind].set_pressed_no_signal(kind == munition)
    _detail.text = Munition.DETAILS[munition]
    var reason := force.blocker(jet_id, munition, supply)
    _launch.disabled = not reason.is_empty()
    _launch.set_pressed_no_signal(aiming)
    _launch.text = "[J] 출격  포탄 %d · 연료 %d" % [
        force.shell_cost(jet_id, munition), force.jets[jet_id].fuel]
    if not reason.is_empty():
        _launch.text = reason
