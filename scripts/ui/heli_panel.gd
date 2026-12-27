class_name HeliPanel
extends HudPanel
## 아래 헬기 상태. 공격 헬기 카드는 고르고, 수송 헬기 카드는 화면을 옮긴다.

signal heli_pressed(index: int)  # FireSupport.helis()의 순서

const CARD_SIZE := Vector2(158.0, 50.0)
const ROWS: int = 2

var _grid := GridContainer.new()
var _cards: Array[UnitCard] = []


func setup() -> void:
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 5)
    add_child(column)
    HudStyle.header(column, "헬기").text = "우클릭 이동 · G 조종"
    _grid.add_theme_constant_override("h_separation", 5)
    _grid.add_theme_constant_override("v_separation", 5)
    column.add_child(_grid)


func refresh(support: FireSupport, selection: HeliSelection) -> void:
    var helis := support.helis()
    while _cards.size() < helis.size():
        var card := UnitCard.new(CARD_SIZE)
        card.pressed.connect(heli_pressed.emit.bind(_cards.size()))
        _grid.add_child(card)
        _cards.append(card)
        _grid.columns = maxi(1, ceili(float(_cards.size()) / ROWS))
    for i in helis.size():
        _show(_cards[i], helis[i])
        _cards[i].set_pressed_no_signal(selection.has(helis[i]))


func _show(card: UnitCard, heli: Helicopter) -> void:
    var unit_name := "수송 헬기"
    var full := FireSupport.COOLDOWNS[FireSupport.Kind.AIRLIFT]
    card.tooltip_text = "누르면 이 헬기를 본다."
    if heli.attack:
        unit_name = "공격 헬기"
        full = FireSupport.COOLDOWNS[FireSupport.Kind.GUNSHIP]
        card.tooltip_text = (
                "고른 뒤 땅을 우클릭하면 날아가며 스스로 싸운다. 헬기장을 "
                + "우클릭하면 돌아온다.\n출격할 때 연료 %d, 비행 중 2초마다 "
                + "1을 쓴다.") % FireSupport.FUEL_COSTS[
                        FireSupport.Kind.GUNSHIP]
    var state := "대기"
    var color := HudStyle.GOOD_COLOR
    var ratio := 1.0
    match heli.phase:
        Helicopter.Phase.OUTBOUND:
            state = "출격"
            color = HudStyle.MOVE_COLOR
        Helicopter.Phase.WORKING:
            state = "작전 중"
            color = HudStyle.FIGHT_COLOR
        Helicopter.Phase.RETURNING:
            state = "복귀"
            color = HudStyle.MOVE_COLOR
        Helicopter.Phase.PARKED:
            if heli.rest > 0.0:
                state = "재정비 %d초" % ceili(heli.rest)
                color = HudStyle.DIM_COLOR
                ratio = clampf(1.0 - heli.rest / full, 0.0, 1.0)
    if heli.manual:
        state = "직접 조종"
        color = HudStyle.ACCENT
    var note := ""
    if heli.aboard > 0:
        note = "%d명 탑승" % heli.aboard
    elif heli.attack:
        note = "%d · 로켓 %d" % [heli.gun_belt.left, heli.rockets.left]
    card.show_unit(unit_name, note, state, color, ratio)
