class_name Scenario
extends RefCounted
## 시작 배치: 텍사스주 연방군 기지 1곳과 6개 구역으로 나뉜 도시.

const BASE_ZONE: int = 0
const CITY_X: float = 140.0
const ZONE_SIZE: float = 100.0
const ZONE_GAP: float = 10.0
const SQUAD_SIZE: int = 40

const SQUAD_NAMES: Array[String] = [
    "알파", "브라보", "찰리", "델타", "에코", "폭스트롯", "골프", "호텔",
    "공병 1", "공병 2",
]


static func create_zones() -> Array[Zone]:
    var zones: Array[Zone] = [
        Zone.new(BASE_ZONE, "포트 브래넌 기지",
                Rect2(-60.0, -60.0, 120.0, 120.0), 0, 0),
        Zone.new(1, "북부 주택가", _city_rect(0, 0), 180, 220, "",
                {"food": 800.0}, {"food": 3000.0, "meds": 40.0}),
        Zone.new(2, "상업지구", _city_rect(1, 0), 350, 180, "",
                {"ammo": 2500.0, "food": 1200.0},
                {"food": 6000.0, "ammo": 3000.0, "fuel": 600.0}),
        Zone.new(3, "병원지구", _city_rect(2, 0), 450, 340, "hospital",
                {"meds": 200.0}, {"meds": 400.0, "food": 1000.0}),
        Zone.new(4, "남부 주택가", _city_rect(0, 1), 220, 260, "",
                {"food": 600.0, "meds": 50.0},
                {"food": 3500.0, "meds": 40.0}),
        Zone.new(5, "발전소", _city_rect(1, 1), 280, 40, "power",
                {"fuel": 1200.0}, {"fuel": 2500.0}),
        Zone.new(6, "정수장", _city_rect(2, 1), 300, 60, "water",
                {"fuel": 400.0}, {"fuel": 800.0, "food": 500.0}),
    ]
    return zones


static func create_squads() -> Array[Squad]:
    var squads: Array[Squad] = []
    for i in SQUAD_NAMES.size():
        var kind := Balance.KIND_INFANTRY
        if i >= 8:
            kind = Balance.KIND_ENGINEER
        squads.append(Squad.new(i, SQUAD_NAMES[i], kind, SQUAD_SIZE))
    return squads


static func squad_start(index: int) -> Vector3:
    return Vector3(-40.0 + (index % 5) * 20.0, 0.0, 22.0 + (index / 5) * 20.0)


static func civilian_camp(zone_id: int) -> Vector3:
    return Vector3(-12.0 + (zone_id % 3) * 12.0, 0.0,
            -8.0 + (zone_id / 3) * 12.0)


static func _city_rect(column: int, row: int) -> Rect2:
    var step := ZONE_SIZE + ZONE_GAP
    return Rect2(CITY_X + column * step, -105.0 + row * step,
            ZONE_SIZE, ZONE_SIZE)
