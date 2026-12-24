class_name TankPanel
extends PanelContainer
## 아래 차량 목록: 전차의 주포 장전과 이동, 포크레인의 작업 상태.

signal tank_pressed(tank_id: int)

const CARD_SIZE := Vector2(122.0, 50.0)
const ROWS: int = 2

var _grid: GridContainer
var _cards: Array[UnitCard] = []


func setup() -> void:
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 5)
    add_child(column)
    var note := HudStyle.header(column, "차량")
    note.text = "Tab 직접 조종"
    note.tooltip_text = "F: 고른 전차가 마우스 지점에 주포 사격"
    _grid = GridContainer.new()
    _grid.add_theme_constant_override("h_separation", 5)
    _grid.add_theme_constant_override("v_separation", 5)
    column.add_child(_grid)


func refresh(tanks: Array[Tank], selection: TankSelection) -> void:
    while _cards.size() < tanks.size():
        var card := UnitCard.new(CARD_SIZE)
        card.pressed.connect(tank_pressed.emit.bind(_cards.size()))
        _grid.add_child(card)
        _cards.append(card)
        _grid.columns = maxi(ROWS, ceili(float(_cards.size()) / ROWS))
    for i in tanks.size():
        _show(_cards[i], tanks[i])
        _cards[i].set_pressed_no_signal(selection.has(i))


func _show(card: UnitCard, tank: Tank) -> void:
    var drive := "정지"
    var color := HudStyle.GOOD_COLOR
    if tank.manual:
        drive = "직접 조종"
        color = HudStyle.ACCENT
    elif tank.is_moving():
        drive = "이동"
        color = HudStyle.MOVE_COLOR
    if tank.spec.builder:
        if tank.working:
            drive = "건설 중"
            color = HudStyle.ACCENT
        card.show_unit(tank.spec.display_name, "", drive, color, 1.0)
        return
    var cannon := "준비"
    if tank.reload > 0.0:
        cannon = "장전 %.1f초" % tank.reload
    elif tank.has_fire_order:
        cannon = "조준"
    card.show_unit(tank.spec.display_name, drive, "주포 %s" % cannon, color,
            1.0 - tank.reload / tank.spec.reload_time)
