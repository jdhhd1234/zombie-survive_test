class_name Scenario
extends RefCounted
## 시작 배치: 텍사스주 연방군 기지 1곳과 16 x 8 블록의 도시, 그 안의 12개 구역.
##
## 작전 지역을 더 키우려면 BLOCKS에 글자를 더하고 AREA와
## native/src/map_area.hpp의 크기를 함께 늘린다.

const BASE_ZONE: int = 0
# 유닛과 카메라가 다니는 작전 지역(x, z)
const AREA := Rect2(-65.0, -440.0, 1965.0, 880.0)
# 유닛 표시 노드가 화면에서 잘리지 않게 하는 상자
const VIEW_BOX := AABB(
        Vector3(-300.0, -10.0, -700.0), Vector3(2500.0, 80.0, 1400.0))
const CITY_CORNER := Vector2(140.0, -435.0)
const ZONE_SIZE: float = 100.0
const BLOCK_STEP: float = 110.0  # 블록 한 변과 10m 도로
const COLUMNS: int = 16
const ROWS: int = 8
# 블록 용도. R 주택, W 연립과 아파트, C 상가, D 도심, I 공장과 창고, S 학교,
# P 공원, F 들판. 윗줄이 북쪽, 왼쪽이 기지 쪽이다.
const BLOCKS: Array[String] = [
    "FFRRRRPRRWRRRFFF",
    "FRRRRRRWWRPRRRRF",
    "RRRPRWSWWDDWWRRR",
    "RCCWWCWDDDDDDWCR",
    "RIICWCWDDPDDDCCR",
    "RRIIWWRWCWWWIIIR",
    "FRRIIIRRRWRRIIIF",
    "FFRRIIPRRRRRRIFF",
]
# 구역이 아닌 거리에 흩어져 있는 좀비 떼
const STRAY_CHANCE: float = 0.6
const STRAY_MIN: int = 4
const STRAY_MAX: int = 9
# 병사 한 명이 무리 하나다. 플레이어는 병사를 한 명씩 고르고 명령한다.
const SQUAD_SIZE: int = 1
const INFANTRY_COUNT: int = 50
const ENGINEER_COUNT: int = 30
const TEAM_SIZE: int = 10
# 수송 헬기로만 투입하는 예비대
const RESERVE_COUNT: int = 16
const RESERVE_TEAM_SIZE: int = 8
const GUNSHIP_PAD := Vector3(-16.0, 0.0, -12.0)
const TRANSPORT_PAD := Vector3(-16.0, 0.0, 12.0)
const HOWITZERS: Array[Vector3] = [
    Vector3(-20.0, 0.0, 47.0), Vector3(0.0, 0.0, 47.0),
    Vector3(20.0, 0.0, 47.0),
]


static func create_zones() -> Array[Zone]:
    var zones: Array[Zone] = [
        Zone.new(BASE_ZONE, "포트 브래넌 기지",
                Rect2(-60.0, -60.0, 120.0, 120.0), 0),
        Zone.new(1, "북부 주택가", city_rect(0, 3), 350, 40,
                Vector3i(100, 0, 0)),
        Zone.new(2, "상업지구", city_rect(1, 3), 650, 60,
                Vector3i(250, 1, 0)),
        Zone.new(3, "병원지구", city_rect(2, 3), 750, 80,
                Vector3i(50, 1, 5)),
        Zone.new(4, "남부 주택가", city_rect(0, 4), 400, 40,
                Vector3i(100, 0, 0)),
        Zone.new(5, "발전소", city_rect(1, 4), 550, 20,
                Vector3i(0, 2, 10)),
        Zone.new(6, "정수장", city_rect(2, 4), 650, 30,
                Vector3i(50, 1, 5)),
        Zone.new(7, "교회 마을", city_rect(2, 0), 300, 40,
                Vector3i(50, 0, 5)),
        Zone.new(8, "공업단지", city_rect(4, 6), 550, 30,
                Vector3i(50, 2, 5)),
        Zone.new(9, "학교지구", city_rect(6, 2), 600, 90,
                Vector3i(50, 0, 5)),
        Zone.new(10, "대형 상가", city_rect(8, 5), 650, 60,
                Vector3i(100, 1, 0)),
        Zone.new(11, "도심", city_rect(11, 3), 900, 80,
                Vector3i(100, 2, 5)),
        Zone.new(12, "물류단지", city_rect(14, 5), 750, 30,
                Vector3i(100, 2, 10)),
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
        var squad := Squad.new(i, soldier_name, kind, SQUAD_SIZE)
        squad.team = i / TEAM_SIZE
        squad.position = squad_start(i)
        squads.append(squad)
    var regular := squads.size()
    for i in RESERVE_COUNT:
        var squad := Squad.new(regular + i, "강습 %d" % (i + 1),
                Balance.KIND_INFANTRY, 0)
        squad.team = regular / TEAM_SIZE + i / RESERVE_TEAM_SIZE
        squad.deployed = false
        squads.append(squad)
    return squads


## 정문 밖에 도시(+X)를 보고 선다.
static func create_tanks() -> Array[Tank]:
    var facing := PI * 0.5
    var tanks: Array[Tank] = [
        Tank.new(TankSpec.m1a2(), Vector3(82.0, 0.0, -14.0), facing),
        Tank.new(TankSpec.t90(), Vector3(82.0, 0.0, 14.0), facing),
    ]
    return tanks


static func squad_start(index: int) -> Vector3:
    # 도시(+X)를 향한 횡대. 세로줄로 세우면 한 명씩 따로 도착해 각개격파된다.
    return Vector3(13.0 + (index / 10) * 5.5, 0.0, -27.0 + (index % 10) * 6.0)


static func city_rect(column: int, row: int) -> Rect2:
    return Rect2(CITY_CORNER + Vector2(column, row) * BLOCK_STEP,
            Vector2.ONE * ZONE_SIZE)


static func block(column: int, row: int) -> String:
    return BLOCKS[row][column]


## 블록 왼쪽 위의 교차로. 도로는 블록 경계를 따라 바둑판으로 난다.
static func crossing(column: int, row: int) -> Vector2:
    var half_road := Vector2.ONE * (BLOCK_STEP - ZONE_SIZE) * 0.5
    return CITY_CORNER + Vector2(column, row) * BLOCK_STEP - half_road


## 바깥 도로까지 포함한 시가지
static func city_area() -> Rect2:
    var first := crossing(0, 0)
    return Rect2(first, crossing(COLUMNS, ROWS) - first)


## 떠돌이 좀비 떼: 자리(x, z)와 y에 담은 마릿수. 기지 앞 첫 도로는 비운다.
static func create_strays(zones: Array[Zone]) -> PackedVector3Array:
    var strays: PackedVector3Array = []
    var rng := RandomNumberGenerator.new()
    rng.seed = 1965
    for row in ROWS:
        for column in range(1, COLUMNS):
            var at := crossing(column, row) + Vector2(0.0, BLOCK_STEP * 0.5)
            var near_zone := false
            for zone in zones:
                near_zone = near_zone or zone.rect.grow(12.0).has_point(at)
            if near_zone or rng.randf() > STRAY_CHANCE:
                continue
            strays.append(Vector3(
                    at.x, rng.randi_range(STRAY_MIN, STRAY_MAX), at.y))
    return strays
