class_name TroopPanel
extends PanelContainer
## 아래 병력 현황: 분대마다 카드 한 장. 누르면 분대원을 모두 고른다.

signal team_pressed(team: int)

const COLUMNS: int = 5
const CARD_SIZE := Vector2(122.0, 50.0)

var _note: Label
var _cards: Array[UnitCard] = []


## 분대 하나를 모아 센 값. 데이터만 담는다.
class TeamCount:
    var size: int = 0
    var alive: int = 0
    var waiting: int = 0
    var fighting: int = 0
    var moving: int = 0
    var chosen: int = 0
    var riding: int = 0
    var experience: float = 0.0
    var kind_name: String = ""


func setup(squads: Array[Squad]) -> void:
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 5)
    add_child(column)
    _note = HudStyle.header(column, "병력")
    var grid := GridContainer.new()
    grid.columns = COLUMNS
    grid.add_theme_constant_override("h_separation", 5)
    grid.add_theme_constant_override("v_separation", 5)
    column.add_child(grid)
    for team in squads[-1].team + 1:
        var card := UnitCard.new(CARD_SIZE)
        card.pressed.connect(team_pressed.emit.bind(team))
        grid.add_child(card)
        _cards.append(card)


func refresh(
        squads: Array[Squad], crowd: CrowdSystem, selection: UnitSelection
) -> void:
    var teams: Array[TeamCount] = []
    for team in _cards.size():
        teams.append(TeamCount.new())
    var ranks: Array[int] = [0, 0, 0, 0, 0]
    var total := 0
    var fatigue := 0.0
    for squad in squads:
        var count := teams[squad.team]
        count.kind_name = squad.kind_name()
        count.size += 1
        if not squad.deployed:
            count.waiting += 1
            count.experience += squad.experience
            continue
        if squad.soldiers == 0:
            continue
        total += 1
        ranks[squad.rank()] += 1
        count.alive += 1
        count.experience += squad.experience
        if squad.carrier != null:
            count.riding += 1
        elif _is_fighting(squad, crowd):
            count.fighting += 1
        if squad.moving:
            count.moving += 1
        if selection.has(squad.id):
            count.chosen += 1
            fatigue += squad.fatigue
    for team in teams.size():
        _show(_cards[team], team, teams[team])
    _note.text = _summary(total, ranks)
    if not selection.is_empty():
        _note.text = "%d명 선택 · 피로 %d%% · %s" % [
            selection.ids.size(),
            int(fatigue / selection.ids.size() * 100.0), _note.text]


func _show(card: UnitCard, team: int, count: TeamCount) -> void:
    var state := "대기"
    var color := HudStyle.GOOD_COLOR
    var present := count.alive + count.waiting
    if count.waiting > 0:
        state = "예비대"
        color = HudStyle.DIM_COLOR
    elif count.alive == 0:
        state = "전멸"
        color = HudStyle.ALARM_COLOR
    elif count.fighting > 0:
        state = "교전 %d" % count.fighting
        color = HudStyle.FIGHT_COLOR
    elif count.riding > 0:
        state = "탑승 %d" % count.riding
        color = HudStyle.MOVE_COLOR
    elif count.moving > 0:
        state = "이동"
        color = HudStyle.MOVE_COLOR
    var rank := Veterancy.rank_of(count.experience / maxi(1, present))
    card.show_unit("%d분대 %s" % [team + 1, count.kind_name],
            "%d" % present, "%s · %s" % [Veterancy.NAMES[rank], state],
            color, float(present) / count.size)
    card.disabled = count.alive == 0
    card.set_pressed_no_signal(count.chosen > 0)


func _summary(total: int, ranks: Array[int]) -> String:
    var parts: PackedStringArray = ["생존 %d명" % total]
    for rank in ranks.size():
        if ranks[rank] > 0:
            parts.append("%s %d" % [Veterancy.NAMES[rank], ranks[rank]])
    return "  ".join(parts)


func _is_fighting(squad: Squad, crowd: CrowdSystem) -> bool:
    return (crowd.get_group_state_count(
                    squad.id, CrowdSystem.SOLDIER_FIRE) > 0
            or crowd.get_group_state_count(
                    squad.id, CrowdSystem.SOLDIER_RELOAD) > 0)
