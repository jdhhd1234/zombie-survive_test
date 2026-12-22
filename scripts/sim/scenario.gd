class_name Scenario
extends RefCounted
## 시작 배치: 텍사스주 연방군 기지 1곳과 6개 구역으로 나뉜 도시.

const BASE_ZONE: int = 0
const CITY_X: float = 140.0
const ZONE_SIZE: float = 100.0
const ZONE_GAP: float = 10.0
# 병사 한 명이 무리 하나다. 플레이어는 병사를 한 명씩 고르고 명령한다.
const SQUAD_SIZE: int = 1
const INFANTRY_COUNT: int = 16
const ENGINEER_COUNT: int = 4


static func create_zones() -> Array[Zone]:
    var zones: Array[Zone] = [
        Zone.new(BASE_ZONE, "포트 브래넌 기지",
                Rect2(-60.0, -60.0, 120.0, 120.0), 0),
        Zone.new(1, "북부 주택가", _city_rect(0, 0), 18),
        Zone.new(2, "상업지구", _city_rect(1, 0), 26),
        Zone.new(3, "병원지구", _city_rect(2, 0), 30),
        Zone.new(4, "남부 주택가", _city_rect(0, 1), 22),
        Zone.new(5, "발전소", _city_rect(1, 1), 26),
        Zone.new(6, "정수장", _city_rect(2, 1), 28),
    ]
    return zones


static func create_squads() -> Array[Squad]:
    var squads: Array[Squad] = []
    for i in INFANTRY_COUNT + ENGINEER_COUNT:
        var kind := Balance.KIND_INFANTRY
        var soldier_name := "보병 %d" % (i + 1)
        if i >= INFANTRY_COUNT:
            kind = Balance.KIND_ENGINEER
            soldier_name = "공병 %d" % (i - INFANTRY_COUNT + 1)
        squads.append(Squad.new(i, soldier_name, kind, SQUAD_SIZE))
    return squads


static func squad_start(index: int) -> Vector3:
    # 도시(+X)를 향한 횡대. 세로줄로 세우면 한 명씩 따로 도착해 각개격파된다.
    return Vector3(20.0 + (index / 10) * 6.0, 0.0, -27.0 + (index % 10) * 6.0)


static func _city_rect(column: int, row: int) -> Rect2:
    var step := ZONE_SIZE + ZONE_GAP
    return Rect2(CITY_X + column * step, -105.0 + row * step,
            ZONE_SIZE, ZONE_SIZE)
