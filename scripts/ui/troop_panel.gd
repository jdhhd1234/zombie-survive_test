class_name TroopPanel
extends PanelContainer
## 왼쪽 병력 관리: 전체 현황, 병사 목록, 선택한 병사 정보.

signal squad_pressed(squad_id: int)

const ENGAGED := Color(1.0, 0.55, 0.35)
const MOVING := Color(0.6, 0.85, 1.0)
const IDLE := Color(0.85, 0.88, 0.85)
const DEAD := Color(0.5, 0.5, 0.5)

var _summary: Label
var _rows: Array[Button] = []
var _detail: Label


func setup(squads: Array[Squad]) -> void:
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 6)
    add_child(column)

    column.add_child(HudStyle.title("병력 관리"))
    _summary = Label.new()
    column.add_child(_summary)
    column.add_child(HSeparator.new())

    var scroll := ScrollContainer.new()
    scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    column.add_child(scroll)
    var list := VBoxContainer.new()
    list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    scroll.add_child(list)
    for squad in squads:
        var button := Button.new()
        button.toggle_mode = true
        button.focus_mode = Control.FOCUS_NONE
        button.alignment = HORIZONTAL_ALIGNMENT_LEFT
        button.clip_text = true
        button.pressed.connect(squad_pressed.emit.bind(squad.id))
        list.add_child(button)
        _rows.append(button)

    column.add_child(HSeparator.new())
    column.add_child(HudStyle.title("선택한 병사"))
    _detail = Label.new()
    _detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    _detail.custom_minimum_size = Vector2(0, 96)
    column.add_child(_detail)


func refresh(
        squads: Array[Squad], crowd: CrowdSystem, selection: UnitSelection
) -> void:
    var alive := 0
    var engaged := 0
    var infantry := 0
    var engineers := 0
    for squad in squads:
        var state := _state_name(squad, crowd)
        var row := _rows[squad.id]
        row.text = "%s   %s   피로 %d%%" % [
            squad.display_name, state, int(squad.fatigue * 100.0)]
        row.set_pressed_no_signal(selection.has(squad.id))
        row.disabled = squad.soldiers == 0
        row.add_theme_color_override("font_color", _state_color(state))
        if squad.soldiers == 0:
            continue
        alive += 1
        if state == "교전" or state == "재장전":
            engaged += 1
        if squad.kind == Balance.KIND_ENGINEER:
            engineers += 1
        else:
            infantry += 1
    _summary.text = "생존 %d / %d   교전 중 %d\n보병 %d   공병 %d" % [
        alive, squads.size(), engaged, infantry, engineers]
    _detail.text = _detail_text(squads, crowd, selection)


func _detail_text(
        squads: Array[Squad], crowd: CrowdSystem, selection: UnitSelection
) -> String:
    if selection.is_empty():
        return ("지도에서 클릭하거나 드래그해 병사를 고르세요.\n"
                + "Shift: 추가 선택   우클릭: 이동 명령")
    if selection.ids.size() > 1:
        return _group_text(squads, crowd, selection)
    var squad := squads[selection.ids[0]]
    var lines: PackedStringArray = [
        "%s (%s)" % [squad.display_name, squad.kind_name()],
        "상태: %s" % _state_name(squad, crowd),
        "피로 %d%%   치료 중 %d명" % [
            int(squad.fatigue * 100.0), squad.infected],
    ]
    if squad.kind == Balance.KIND_ENGINEER:
        lines.append("탈환한 구역의 시설을 복구할 수 있다.")
    else:
        lines.append("통제 구역에서 물자를 수색한다.")
    return "\n".join(lines)


func _group_text(
        squads: Array[Squad], crowd: CrowdSystem, selection: UnitSelection
) -> String:
    var infantry := 0
    var engineers := 0
    var engaged := 0
    var fatigue := 0.0
    for squad_id in selection.ids:
        var squad := squads[squad_id]
        if squad.kind == Balance.KIND_ENGINEER:
            engineers += 1
        else:
            infantry += 1
        var state := _state_name(squad, crowd)
        if state == "교전" or state == "재장전":
            engaged += 1
        fatigue += squad.fatigue
    var count := selection.ids.size()
    return "%d명 선택 (보병 %d, 공병 %d)\n교전 중 %d명\n평균 피로 %d%%\n%s" % [
        count, infantry, engineers, engaged,
        int(fatigue / count * 100.0), "우클릭하면 대형을 지어 이동한다."]


func _state_name(squad: Squad, crowd: CrowdSystem) -> String:
    if squad.soldiers == 0:
        return "전멸"
    if crowd.get_group_state_count(squad.id, CrowdSystem.SOLDIER_RELOAD) > 0:
        return "재장전"
    if crowd.get_group_state_count(squad.id, CrowdSystem.SOLDIER_FIRE) > 0:
        return "교전"
    if squad.moving:
        return "이동 중"
    return "대기"


func _state_color(state: String) -> Color:
    match state:
        "교전", "재장전":
            return ENGAGED
        "이동 중":
            return MOVING
        "전멸":
            return DEAD
    return IDLE
