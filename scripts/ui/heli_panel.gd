class_name HeliPanel
extends HudPanel
## 아래 헬기 상태: 공격 헬기(누르면 직접 조종)와 수송 헬기(누르면 화면 이동).

signal pilot_pressed
signal transport_pressed

const CARD_SIZE := Vector2(158.0, 50.0)

var _gunship: UnitCard
var _transport: UnitCard


func setup() -> void:
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 5)
    add_child(column)
    HudStyle.header(column, "헬기").text = "G 직접 조종"
    _gunship = UnitCard.new(CARD_SIZE)
    _gunship.tooltip_text = (
            "공격 헬기를 직접 조종한다. 출격할 때 연료 %d, 비행 중 2초마다 1을 쓴다."
            % FireSupport.FUEL_COSTS[FireSupport.Kind.GUNSHIP])
    _gunship.pressed.connect(pilot_pressed.emit)
    column.add_child(_gunship)
    _transport = UnitCard.new(CARD_SIZE)
    _transport.pressed.connect(transport_pressed.emit)
    column.add_child(_transport)


func refresh(support: FireSupport) -> void:
    _show(_gunship, "공격 헬기", support.gunship,
            support.cooldowns[FireSupport.Kind.GUNSHIP],
            FireSupport.COOLDOWNS[FireSupport.Kind.GUNSHIP])
    var wait := maxf(support.cooldowns[FireSupport.Kind.AIRLIFT],
            support.cooldowns[FireSupport.Kind.EVAC])
    _show(_transport, "수송 헬기", support.transport, wait,
            FireSupport.COOLDOWNS[FireSupport.Kind.AIRLIFT])


func _show(
        card: UnitCard, unit_name: String, heli: Helicopter, wait: float,
        full: float
) -> void:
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
            if wait > 0.0:
                state = "재정비 %d초" % ceili(wait)
                color = HudStyle.DIM_COLOR
                ratio = 1.0 - wait / full
    if heli.manual:
        state = "직접 조종"
        color = HudStyle.ACCENT
    var note := ""
    if heli.aboard > 0:
        note = "%d명 탑승" % heli.aboard
    elif card == _gunship:
        note = "%d · 로켓 %d" % [heli.gun_belt.left, heli.rockets.left]
    card.show_unit(unit_name, note, state, color, ratio)
    card.set_pressed_no_signal(heli.manual)
