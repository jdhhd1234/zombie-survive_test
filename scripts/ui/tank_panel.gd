class_name TankPanel
extends PanelContainer
## 아래 차량 목록: 무장과 이동 상태, 탄 병력, 막대는 내구도.

signal tank_pressed(tank_id: int)

const CARD_SIZE := Vector2(122.0, 50.0)
const ROWS: int = 2
const WEAK: float = 0.35  # 내구도가 이보다 낮으면 붉게 보인다

var _grid: GridContainer
var _cards: Array[UnitCard] = []


func setup() -> void:
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 5)
    add_child(column)
    var note := HudStyle.header(column, "차량")
    note.text = "Tab 직접 조종 · B 하차"
    note.tooltip_text = ("F: 고른 전차가 마우스 지점에 주포 사격\n"
            + "병사를 고르고 장갑차를 우클릭하면 탄다. 막대는 내구도다.")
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
    for i in _cards.size():
        _cards[i].visible = i < tanks.size()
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
    elif tank.working:
        drive = "건설 중"
        color = HudStyle.ACCENT
    var note := ""
    if tank.spec.seats > 0:
        note = "%d/%d명" % [tank.passengers.size(), tank.spec.seats]
    var health := tank.health / tank.spec.health
    if health < WEAK:
        color = HudStyle.ALARM_COLOR
    card.show_unit(tank.spec.display_name, note,
            drive + _weapon_text(tank), color, health)


func _weapon_text(tank: Tank) -> String:
    if not tank.spec.has_cannon or not tank.spec.armed:
        return ""
    if tank.reload > 0.0:
        return " · 장전 %.0f초" % ceilf(tank.reload)
    if tank.has_fire_order:
        return " · 조준"
    return " · %s 준비" % tank.spec.cannon_name
