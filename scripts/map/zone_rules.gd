class_name ZoneRules
extends RefCounted
## 작전 구역을 생성하는 수치와 구역 종류표. 자리, 이름, 좀비와 생존자 수는
## ZonePlanner가 이 규칙과 씨앗 번호로 정한다. 바꿔도 다시 빌드하지 않는다.

# 구역의 수. 무리 번호(Balance.SURVIVOR_GROUP_BASE)가 겹치므로 29개까지다.
const COUNT: int = 12
# 도시 전체의 좀비 수는 인구(Region)의 제곱근에 비례한다. 작전 지역은 도심 한 조각이라
# 인구에 그대로 비례시키면 큰 도시가 모두 상한에 걸린다.
const ZOMBIES_PER_ROOT: float = 42.0
const MAX_ZOMBIES: int = 50000  # 컴퓨터가 감당하는 상한
const ZOMBIE_ROUNDING: int = 100
# 도시 전체의 수. 구역의 넓이, 종류, 기지에서의 거리에 따라 나눈다.
const TOTAL_SURVIVORS: int = 600
# 기지에서 가장 가까운 곳과 먼 곳의 좀비 밀도 배율. 멀수록 어렵다.
const NEAR_DENSITY: float = 0.6
const FAR_DENSITY: float = 1.4
const INCOME_SPREAD: float = 0.25  # 보급 소총탄이 구역마다 달라지는 폭

# 자리 정하기(m). 길 생성기는 구역 중심에서 50m 안에 길을 내지 않는다.
const EDGE_ROOM: float = 66.0  # 도시 끝에서
const MAIN_ROAD_ROOM: float = 62.0  # 도시를 가로지르는 큰길(z = 0)에서
const RAIL_ROOM: float = 62.0
const APART: float = 132.0  # 두 구역은 가로나 세로로 이만큼 떨어진다
const RAIL_RANGE := Vector2(135.0, 285.0)  # 큰길에서 철도까지
const GATE_REACH: float = 60.0  # 첫 구역은 도시 입구에서 이 안에 있다
const CANDIDATES: int = 14  # 자리마다 견주어 볼 후보 수. 많을수록 고르게 퍼진다
const DOWNTOWN_SPAN := Vector2(0.35, 0.85)  # 도심이 놓일 도시 가로 위치
const DOWNTOWN_FROM_RAIL: float = 190.0
const WHIM: float = 0.22  # 종류를 자리에 맞출 때 섞는 우연

# 구역 종류. near는 도심에서 먼 정도(0 도심 ~ 1 도시 끝), rail은 철도를 좋아하는
# 정도, zombies와 survivors는 넓이당 비중, income은 (소총탄, 포탄, 연료)다.
const KINDS: Dictionary = {
    &"downtown": {
        "name": "도심", "use": MapGenerator.USE_DOWNTOWN,
        "landmark": "buildings/skyscraper", "near": 0.0, "rail": 0.0,
        "zombies": 1.5, "survivors": 1.6, "income": Vector3i(100, 2, 5),
    },
    &"hospital": {
        "name": "병원지구", "use": MapGenerator.USE_APARTMENTS,
        "landmark": "buildings/field_hospital", "near": 0.35, "rail": 0.0,
        "zombies": 1.25, "survivors": 1.6, "income": Vector3i(50, 1, 5),
    },
    &"power": {
        "name": "발전소", "use": MapGenerator.USE_INDUSTRY,
        "landmark": "buildings/power_plant", "near": 0.6, "rail": 0.6,
        "zombies": 0.9, "survivors": 0.4, "income": Vector3i(0, 2, 10),
    },
    &"water": {
        "name": "정수장", "use": MapGenerator.USE_INDUSTRY,
        "landmark": "buildings/water_plant", "near": 0.7, "rail": 0.0,
        "zombies": 1.0, "survivors": 0.6, "income": Vector3i(50, 1, 5),
    },
    &"school": {
        "name": "학교지구", "use": MapGenerator.USE_SCHOOL,
        "landmark": "buildings/school", "near": 0.5, "rail": 0.0,
        "zombies": 1.0, "survivors": 1.8, "income": Vector3i(50, 0, 5),
    },
    &"houses": {
        "name": "주택가", "use": MapGenerator.USE_HOUSES,
        "landmark": "", "near": 0.75, "rail": 0.0,
        "zombies": 0.7, "survivors": 0.9, "income": Vector3i(100, 0, 0),
    },
    &"church": {
        "name": "교회 마을", "use": MapGenerator.USE_HOUSES,
        "landmark": "buildings/church", "near": 0.9, "rail": 0.0,
        "zombies": 0.6, "survivors": 0.9, "income": Vector3i(50, 0, 5),
    },
    &"park": {
        "name": "공원", "use": MapGenerator.USE_PARK,
        "landmark": "", "near": 0.6, "rail": 0.0,
        "zombies": 0.6, "survivors": 0.4, "income": Vector3i(50, 0, 5),
    },
    &"shops": {
        "name": "상업지구", "use": MapGenerator.USE_COMMERCIAL,
        "landmark": "", "near": 0.25, "rail": 0.0,
        "zombies": 1.15, "survivors": 1.2, "income": Vector3i(200, 1, 0),
    },
    &"market": {
        "name": "대형 상가", "use": MapGenerator.USE_COMMERCIAL,
        "landmark": "buildings/supermarket", "near": 0.4, "rail": 0.0,
        "zombies": 1.1, "survivors": 1.2, "income": Vector3i(100, 1, 0),
    },
    &"factory": {
        "name": "공업단지", "use": MapGenerator.USE_INDUSTRY,
        "landmark": "buildings/warehouse", "near": 0.65, "rail": 0.8,
        "zombies": 0.9, "survivors": 0.6, "income": Vector3i(50, 2, 5),
    },
    &"depot": {
        "name": "물류단지", "use": MapGenerator.USE_INDUSTRY,
        "landmark": "buildings/supply_depot", "near": 0.8, "rail": 0.8,
        "zombies": 1.1, "survivors": 0.6, "income": Vector3i(100, 2, 10),
    },
}
# 도시마다 하나씩 꼭 있는 종류. 도심은 따로 먼저 정한다.
const ESSENTIAL: Array[StringName] = [
    &"hospital", &"power", &"water", &"school",
]
# 남은 자리를 채울 종류와 가중치
const FILLERS: Dictionary = {
    &"houses": 3.0, &"shops": 1.5, &"church": 1.0, &"market": 1.5,
    &"factory": 1.5, &"depot": 1.5,
}
const GATE_KIND: StringName = &"houses"  # 기지에서 가장 가까운 첫 구역
# 여럿일 수 있는 종류는 도시 한가운데에서 본 방향을 이름 앞에 붙인다(동쪽부터 시계 방향).
const DIRECTIONS: Array[String] = [
    "동부", "남동부", "남부", "남서부", "서부", "북서부", "북부", "북동부",
]
