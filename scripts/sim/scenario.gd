class_name Scenario
extends RefCounted
## 시작 배치: 텍사스주 연방군 기지 1곳과 그 동쪽 도시의 12개 구역.
## 도시와 자연은 CityMap(scripts/map/)이 씨앗 번호로 만든다. 여기서는 구역이
## 될 자리와 용도만 정한다.
##
## 작전 지역을 더 키우려면 AREA, CITY와 native/src/map_area.hpp의 크기를
## 함께 늘린다.

const BASE_ZONE: int = 0
# 유닛과 카메라가 다니는 작전 지역(x, z)
const AREA := Rect2(-65.0, -440.0, 1965.0, 880.0)
# 유닛 표시 노드가 화면에서 잘리지 않게 하는 상자
const VIEW_BOX := AABB(
        Vector3(-300.0, -10.0, -700.0), Vector3(2500.0, 80.0, 1400.0))
const CITY := Rect2(135.0, -428.0, 1755.0, 856.0)
const DEFAULT_SEED: int = 1836
# 구역 자리: 중심, 용도, 한가운데 건물, 씨앗마다 옮겨 보는 거리
const SITES: Array = [
    [Vector2(196, -64), MapGenerator.USE_HOUSES, "", 0.0],
    [Vector2(323, -64), MapGenerator.USE_COMMERCIAL, "", 0.0],
    [Vector2(450, -64), MapGenerator.USE_APARTMENTS,
            "buildings/field_hospital", 0.0],
    [Vector2(196, 64), MapGenerator.USE_HOUSES, "", 0.0],
    [Vector2(323, 64), MapGenerator.USE_INDUSTRY,
            "buildings/power_plant", 0.0],
    [Vector2(450, 64), MapGenerator.USE_INDUSTRY,
            "buildings/water_plant", 0.0],
    [Vector2(430, -335), MapGenerator.USE_HOUSES, "buildings/church", 30.0],
    [Vector2(650, 290), MapGenerator.USE_INDUSTRY,
            "buildings/warehouse", 40.0],
    [Vector2(850, -190), MapGenerator.USE_SCHOOL, "buildings/school", 40.0],
    [Vector2(1080, 190), MapGenerator.USE_COMMERCIAL,
            "buildings/supermarket", 40.0],
    [Vector2(1390, -64), MapGenerator.USE_DOWNTOWN,
            "buildings/skyscraper", 0.0],
    [Vector2(1720, 190), MapGenerator.USE_INDUSTRY,
            "buildings/supply_depot", 40.0],
]
const PICKUP_ROOM: float = 28.0  # 구조 헬기가 내릴 빈터의 한 변
# 구역마다 남북으로 뚫어 두는 전차 길. 구역 중심에서 잰 x 자리와 폭
const TANK_LANE: float = 11.3
const TANK_LANE_WIDTH: float = 9.4
const GATE_ROAD: Array[Vector2] = [Vector2(-45.0, 0.0), Vector2(135.0, 0.0)]
const GATE_ROAD_WIDTH: float = 10.0
const GATE_ROOM := Rect2(55.0, -24.0, 74.0, 48.0)  # 정문 앞 집결지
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


## 씨앗 번호로 도로망과 구역 자리를 정한다. 건물은 fill_map이 세운다.
static func plan_map(map_seed: int) -> CityMap:
    var map := CityMap.new(map_seed, CITY)
    for site: Array in SITES:
        map.add_site(site[0], site[1], site[2], site[3])
    map.plan()
    map.core.add_road(PackedVector2Array(GATE_ROAD),
            MapGenerator.ROAD_COLLECTOR, GATE_ROAD_WIDTH)
    return map


## 구조 지점과 전차 길을 비워 두고 도시와 자연을 채운다.
static func fill_map(
        map: CityMap, zones: Array[Zone], library: AssetLibrary
) -> void:
    map.measure(library)
    map.core.close(zones[BASE_ZONE].rect.grow(12.0))
    map.core.reserve(GATE_ROOM)
    for zone in zones:
        if zone.id == BASE_ZONE:
            continue
        var room := Vector2.ONE * PICKUP_ROOM
        var pickup := Vector2(zone.pickup().x, zone.pickup().z)
        map.core.reserve(Rect2(pickup - room * 0.5, room))
        map.core.reserve(Rect2(zone.center().x + TANK_LANE,
                zone.rect.position.y, TANK_LANE_WIDTH, zone.rect.size.y))
    map.build()


static func create_zones(map: CityMap) -> Array[Zone]:
    var sites := map.core.get_site_rects()
    var zones: Array[Zone] = [
        Zone.new(BASE_ZONE, "포트 브래넌 기지",
                Rect2(-60.0, -60.0, 120.0, 120.0), 0),
        Zone.new(1, "북부 주택가", sites[0], 3500, 40,
                Vector3i(100, 0, 0)),
        Zone.new(2, "상업지구", sites[1], 6500, 60,
                Vector3i(250, 1, 0)),
        Zone.new(3, "병원지구", sites[2], 7500, 80,
                Vector3i(50, 1, 5)),
        Zone.new(4, "남부 주택가", sites[3], 4000, 40,
                Vector3i(100, 0, 0)),
        Zone.new(5, "발전소", sites[4], 5500, 20,
                Vector3i(0, 2, 10)),
        Zone.new(6, "정수장", sites[5], 6500, 30,
                Vector3i(50, 1, 5)),
        Zone.new(7, "교회 마을", sites[6], 3000, 40,
                Vector3i(50, 0, 5)),
        Zone.new(8, "공업단지", sites[7], 5500, 30,
                Vector3i(50, 2, 5)),
        Zone.new(9, "학교지구", sites[8], 6000, 90,
                Vector3i(50, 0, 5)),
        Zone.new(10, "대형 상가", sites[9], 6500, 60,
                Vector3i(100, 1, 0)),
        Zone.new(11, "도심", sites[10], 9000, 80,
                Vector3i(100, 2, 5)),
        Zone.new(12, "물류단지", sites[11], 7500, 30,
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
        squad.experience = Veterancy.EXPERIENCE[Veterancy.REGULAR]
        squads.append(squad)
    return squads


## 정문 밖에 도시(+X)를 보고 선다.
static func create_tanks() -> Array[Tank]:
    var facing := PI * 0.5
    var tanks: Array[Tank] = [
        Tank.new(TankSpec.m1a2(), Vector3(82.0, 0.0, -14.0), facing),
        Tank.new(TankSpec.t90(), Vector3(82.0, 0.0, 14.0), facing),
        Tank.new(TankSpec.excavator(), Vector3(84.0, 0.0, -22.0), facing),
        Tank.new(TankSpec.stryker(), Vector3(94.0, 0.0, -7.0), facing),
        Tank.new(TankSpec.bradley(), Vector3(94.0, 0.0, 7.0), facing),
    ]
    return tanks


static func squad_start(index: int) -> Vector3:
    # 도시(+X)를 향한 횡대. 세로줄로 세우면 한 명씩 따로 도착해 각개격파된다.
    return Vector3(13.0 + (index / 10) * 5.5, 0.0, -27.0 + (index % 10) * 6.0)
