class_name Scenario
extends RefCounted
## 시작 배치: 텍사스주 연방군 기지 1곳과 그 동쪽 도시.
## 도시와 자연은 CityMap이, 작전 구역의 자리, 종류, 이름, 좀비 수는 ZonePlanner가
## 씨앗 번호로 만든다(scripts/map/). 구역의 수와 좀비 총수는 ZoneRules에 있다.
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
const BASE_RECT := Rect2(-60.0, -60.0, 120.0, 120.0)
# 작전 지역 밖으로도 도시가 이어진다. 이 폭까지는 소품을 놓고 건물을 제 모양으로
# 그리며, 더 먼 건물은 상자로 그린다.
const BACKDROP_NEAR: float = 170.0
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
# 원정대의 야영지. 포트 브래넌 기지 대신 완공된 FOB 하나와 이 소품이 놓인다
const CAMP_FOB := Vector3(-43.0, 0.0, 0.0)
# [모델, x, z, 방향]
const CAMP: Array = [
    ["props/military_tent", 8.0, -44.0, 90.0],
    ["props/military_tent", 18.0, -44.0, 90.0],
    ["props/military_tent", 28.0, -44.0, 90.0],
    ["props/military_tent", 38.0, -44.0, 90.0],
    ["vehicles/military_truck", -8.0, -44.0, 90.0],
    ["vehicles/military_truck", -20.0, -44.0, 84.0],
    ["vehicles/patrol_vehicle", 50.0, -40.0, 60.0],
    ["props/crate_stack", -34.0, -26.0, 0.0],
    ["props/crate_stack", -28.0, -30.0, 30.0],
    ["props/barrel_cluster", -36.0, -32.0, 0.0],
    ["props/crate_stack", 32.0, 45.0, 0.0],
    ["props/sandbags", 58.0, -30.0, 90.0],
    ["props/sandbags", 58.0, -22.0, 90.0],
    ["props/sandbags", 58.0, 22.0, 90.0],
    ["props/sandbags", 58.0, 30.0, 90.0],
]


## region을 주면 그 지역의 실측 지도를 쓰고, 없으면 씨앗 번호로 도로망과 구역을
## 만든다. 건물은 fill_map이 세운다.
static func plan_map(map_seed: int, region: Region = null) -> CityMap:
    var map: CityMap = null
    if region != null:
        map = CityMap.new(map_seed, region.city())
        map.region = region
        map.follow_survey()
    else:
        map = ZonePlanner.plan_city(map_seed, CITY)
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
    var zones: Array[Zone] = [
        Zone.new(BASE_ZONE, map.region.base_name, BASE_RECT, 0),
    ]
    var zombies := map.region.zombie_count()
    var survivors := ZoneRules.TOTAL_SURVIVORS
    var outpost := map.region.outpost
    if outpost.is_empty() or map.survey == null:
        zones.append_array(ZonePlanner.create_zones(map, zombies, survivors))
        return zones
    # 군사 구역이 먼저 제 몫을 떼고 나머지를 도시 구역이 나눈다.
    var garrison := int(zombies * Outpost.ZOMBIE_SHARE)
    var hiding := int(survivors * Outpost.SURVIVOR_SHARE)
    zones.append_array(ZonePlanner.create_zones(
            map, zombies - garrison, survivors - hiding))
    zones.append(Zone.new(zones.size(), Outpost.NAMES[outpost],
            Outpost.RECTS[outpost], garrison, hiding,
            Outpost.INCOME[outpost]))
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
        Tank.new(TankSpec.excavator(), Vector3(84.0, 0.0, -22.0), facing),
        Tank.new(TankSpec.engineer_vehicle(), Vector3(80.0, 0.0, 14.0),
                facing),
        Tank.new(TankSpec.stryker(), Vector3(94.0, 0.0, -7.0), facing),
        Tank.new(TankSpec.bradley(), Vector3(94.0, 0.0, 7.0), facing),
    ]
    return tanks


static func squad_start(index: int) -> Vector3:
    # 도시(+X)를 향한 횡대. 세로줄로 세우면 한 명씩 따로 도착해 각개격파된다.
    return Vector3(13.0 + (index / 10) * 5.5, 0.0, -27.0 + (index % 10) * 6.0)
