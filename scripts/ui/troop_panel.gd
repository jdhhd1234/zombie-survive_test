class_name TroopPanel
extends PanelContainer
## 왼쪽 병력 현황: 분대마다 한 줄. 누르면 분대원을 모두 고른다.

signal team_pressed(team: int)

const ENGAGED := Color(1.0, 0.6, 0.4)
const MOVING := Color(0.55, 0.82, 1.0)
const IDLE := Color(0.82, 0.86, 0.88)
const GONE := Color(0.45, 0.48, 0.5)

var _summary: Label
var _rows: Array[Button] = []
var _detail: Label


func setup(squads: Array[Squad]) -> void:
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 4)
    add_child(column)
    column.add_child(HudStyle.title("병력"))
    _summary = Label.new()
    column.add_child(_summary)
    for team in squads[-1].team + 1:
        var button := Button.new()
        button.toggle_mode = true
        button.focus_mode = Control.FOCUS_NONE
        button.alignment = HORIZONTAL_ALIGNMENT_LEFT
        button.clip_text = true
        button.pressed.connect(team_pressed.emit.bind(team))
        column.add_child(button)
        _rows.append(button)
    _detail = Label.new()
    _detail.add_theme_font_size_override("font_size", 13)
    column.add_child(_detail)


func refresh(
        squads: Array[Squad], crowd: CrowdSystem, selection: UnitSelection
) -> void:
    var teams := _rows.size()
    var alive: PackedInt32Array = []
    var fighting: PackedInt32Array = []
    var moving: PackedInt32Array = []
    var waiting: PackedInt32Array = []
    var chosen: PackedInt32Array = []
    var kinds: PackedStringArray = []
    alive.resize(teams)
    fighting.resize(teams)
    moving.resize(teams)
    waiting.resize(teams)
    chosen.resize(teams)
    kinds.resize(teams)
    var total := 0
    var fatigue := 0.0
    for squad in squads:
        kinds[squad.team] = squad.kind_name()
        if not squad.deployed:
            waiting[squad.team] += 1
            continue
        if squad.soldiers == 0:
            continue
        total += 1
        alive[squad.team] += 1
        if _is_fighting(squad, crowd):
            fighting[squad.team] += 1
        if squad.moving:
            moving[squad.team] += 1
        if selection.has(squad.id):
            chosen[squad.team] += 1
            fatigue += squad.fatigue
    _summary.text = "생존 %d명" % total
    for team in teams:
        var state := "대기"
        var color := IDLE
        if waiting[team] > 0:
            state = "예비"
            color = GONE
        elif alive[team] == 0:
            state = "전멸"
            color = GONE
        elif fighting[team] > 0:
            state = "교전 %d" % fighting[team]
            color = ENGAGED
        elif moving[team] > 0:
            state = "이동"
            color = MOVING
        var row := _rows[team]
        row.text = "%d분대 %s %d  %s" % [
            team + 1, kinds[team], alive[team] + waiting[team], state]
        row.disabled = alive[team] == 0
        row.set_pressed_no_signal(chosen[team] > 0)
        row.add_theme_color_override("font_color", color)
        row.add_theme_color_override("font_pressed_color", color)
    _detail.text = "클릭/드래그로 고르고 우클릭으로 이동"
    if not selection.is_empty():
        _detail.text = "%d명 선택  평균 피로 %d%%" % [
            selection.ids.size(),
            int(fatigue / selection.ids.size() * 100.0)]


func _is_fighting(squad: Squad, crowd: CrowdSystem) -> bool:
    return (crowd.get_group_state_count(
                    squad.id, CrowdSystem.SOLDIER_FIRE) > 0
            or crowd.get_group_state_count(
                    squad.id, CrowdSystem.SOLDIER_RELOAD) > 0)
