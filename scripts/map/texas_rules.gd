class_name TexasRules
extends RefCounted
## 중부 텍사스 도시의 모습을 정하는 수치와 모델 표. 다시 빌드하지 않고 바꾼다.
##
## 도로: OpenStreetMap(© OpenStreetMap contributors, ODbL)의 텍사스주 Killeen
## (북위 31.085~31.135, 서경 97.695~97.765, 37km²)에서 2026-12-24에 잰 통계.
##   교차로의 74%가 삼거리, 길 끝의 18%가 막다른 길
##   주택가 길의 교차로 사이 거리: 25% 84m, 중앙값 104m, 75% 178m
##   주택가 길의 곧은 정도 0.92, 주택 바닥 넓이 약 180~250m²
##   시내 옆을 지나는 동서 방향 철도, 동네를 가로지르는 개울
## 식생: USDA와 Austin시의 2014년 조사(많은 순서는 애시 향나무, 삼나무느릅,
##   라이브 오크. 도시 전체 수관율 30.8%). 종별 비율은 순서만 맞춘 어림값이다.

const SIDEWALK_WIDTH: float = 2.0
const ALLEY: float = 5.8  # 병사가 지나다닐 건물 사이 간격
const CITY_RULES: Dictionary = {
    # 동네길, 간선, 큰길, 철도의 폭
    "road_widths": [10.0, 12.0, 16.0, 12.0],
    "snap": 0.75,  # 이미 난 길에 맞춰 네거리를 만들 확률
    "snap_downtown": 0.9,  # 옛 시내는 바둑판이다
    "cul_de_sac": 0.9,  # 주택 블록을 넓게 남기고 막다른 길을 낼 확률
    "warp": 13.0,  # 길이 휘는 폭
    "alley": ALLEY,
    "downtown_radius": 165.0,
    "midtown_radius": 330.0,
    # 0~1의 잡음이 이 값을 넘는 곳만 그 용도가 된다.
    "industry_over": 0.46,
    "commercial_over": 0.62,
    "rural_over": 0.62,
    "apartments_over": 0.8,
    # 주택 블록 가운데 공원과 학교가 되는 비율
    "park_share": 0.05,
    "school_share": 0.04,
    "creek_trees": 0.55,
    "site_trees": 0.45,  # 싸움터인 구역은 병사가 보이게 나무를 줄인다
    "brush_wild": 0.12,
    "brush_town": 0.03,
}
const USE_KEYS: Array[String] = [
    "block_min", "block_short_max", "block_long_max", "setback",
    "lot_chance", "inner_chance", "tree_rate", "concrete", "lush",
]
# 용도마다 USE_KEYS 순서의 값: 블록 크기 셋, 길에서 건물까지, 길가와 안쪽에
# 건물이 서는 확률, 나무, 콘크리트, 무성한 정도
const USES: Dictionary = {
    MapGenerator.USE_NONE: [180, 320, 420, 20, 0, 0, 1, 0, 0],
    MapGenerator.USE_HOUSES: [50, 82, 178, 6.5, 0.93, 0.75, 0.3, 0, 0.45],
    MapGenerator.USE_APARTMENTS: [70, 135, 170, 5, 0.9, 0.7, 0.2, 0.75, 0.3],
    MapGenerator.USE_COMMERCIAL: [80, 140, 180, 9, 0.85, 0.65, 0.1, 0.9, 0.1],
    MapGenerator.USE_DOWNTOWN: [78, 122, 122, 3, 0.95, 0.85, 0.06, 1, 0],
    MapGenerator.USE_INDUSTRY: [80, 135, 210, 7, 0.85, 0.75, 0.08, 0.85, 0],
    MapGenerator.USE_SCHOOL: [95, 150, 200, 9, 0.7, 0.2, 0.22, 0.35, 0.4],
    MapGenerator.USE_PARK: [80, 150, 200, 14, 0.04, 0, 0.75, 0, 0.7],
    MapGenerator.USE_RURAL: [150, 300, 380, 18, 0.12, 0.004, 0.7, 0, 0.1],
}
# 용도마다 세울 건물과 가중치
const BUILDINGS: Dictionary = {
    MapGenerator.USE_NONE: {"buildings/ranch_house": 1.0},
    MapGenerator.USE_HOUSES: {
        "buildings/ranch_house": 3.0, "buildings/house_a": 2.0,
        "buildings/house_b": 1.0, "props/water_tower": 0.04,
    },
    MapGenerator.USE_APARTMENTS: {
        "buildings/rowhouse": 1.0, "buildings/rowhouse_b": 1.0,
        "buildings/apartment": 1.0, "buildings/apartment_b": 1.0,
        "buildings/brick_block": 1.0, "buildings/shop": 1.0,
        "props/water_tower": 0.04,
    },
    MapGenerator.USE_COMMERCIAL: {
        "buildings/shop": 2.0, "buildings/supermarket": 1.0,
        "buildings/motel": 1.0, "buildings/gas_station": 1.0,
        "buildings/brick_block": 1.0, "buildings/office": 1.0,
        "props/water_tower": 0.04,
    },
    MapGenerator.USE_DOWNTOWN: {
        "buildings/skyscraper": 3.0, "buildings/brick_block": 3.0,
        "buildings/tower": 2.0, "buildings/office": 1.0,
        "buildings/apartment": 1.0,
    },
    MapGenerator.USE_INDUSTRY: {
        "buildings/warehouse": 2.0, "buildings/warehouse_b": 2.0,
        "buildings/supply_depot": 1.0, "props/water_tower": 0.03,
    },
    MapGenerator.USE_SCHOOL: {
        "buildings/rowhouse": 1.0, "buildings/house_a": 1.0,
        "buildings/ranch_house": 1.0,
    },
    MapGenerator.USE_PARK: {"buildings/house_a": 1.0},
    MapGenerator.USE_RURAL: {
        "buildings/ranch_house": 1.0, "buildings/warehouse": 1.0,
        "buildings/house_a": 1.0,
    },
}
# 길까지 진입로를 까는 집
const HOUSES: Array[String] = [
    "buildings/house_a", "buildings/house_b", "buildings/ranch_house",
]
# 구역 한가운데에만 세우는 건물
const LANDMARKS: Array[String] = [
    "buildings/school", "buildings/church", "buildings/power_plant",
    "buildings/water_plant", "buildings/field_hospital",
]
# 자라는 곳마다 심을 식물과 가중치. 서쪽 석회암 언덕에는 향나무와 라이브 오크,
# 동쪽 검은흙 초원에는 메스키트, 개울가에는 삼나무느릅이 많다.
const HABITATS: Dictionary = {
    MapGenerator.HABITAT_WEST: {
        "nature/juniper": 0.47, "nature/live_oak": 0.2,
        "nature/cedar_elm": 0.17, "nature/mesquite": 0.07,
        "props/tree_dead": 0.09,
    },
    MapGenerator.HABITAT_EAST: {
        "nature/mesquite": 0.44, "nature/live_oak": 0.16,
        "nature/cedar_elm": 0.16, "nature/juniper": 0.15,
        "props/tree_dead": 0.09,
    },
    MapGenerator.HABITAT_CREEK: {
        "nature/cedar_elm": 0.56, "nature/live_oak": 0.35,
        "props/tree_dead": 0.09,
    },
    # 마당과 길가에 사람이 심은 나무
    MapGenerator.HABITAT_TOWN: {
        "nature/live_oak": 0.38, "nature/cedar_elm": 0.39,
        "nature/juniper": 0.14, "props/tree_dead": 0.09,
    },
    MapGenerator.HABITAT_BRUSH: {
        "nature/shrub": 0.65, "nature/prickly_pear": 0.35,
    },
    MapGenerator.HABITAT_BRUSH_WET: {"nature/shrub": 1.0},
    MapGenerator.HABITAT_GRASS: {"nature/grass_tuft": 1.0},
}
# 길에 버려진 것과 블록 안의 잔해. 여러 번 적으면 그만큼 자주 나온다.
const WRECKS: Array[String] = [
    "props/wrecked_car", "props/wrecked_car", "props/wrecked_car",
    "props/debris_pile", "vehicles/wrecked_police_car",
    "vehicles/wrecked_bus", "vehicles/military_truck",
]
const LITTER: Array[String] = [
    "props/wrecked_car", "props/wrecked_car", "props/debris_pile",
    "props/crate_stack", "props/barrel_cluster",
]
const STREET_LAMP: String = "props/street_lamp"
const TRAFFIC_LIGHT: String = "props/traffic_light"


static func use_rule(use: int) -> Dictionary:
    var rule: Dictionary = {}
    for i in USE_KEYS.size():
        rule[USE_KEYS[i]] = USES[use][i]
    return rule


## 위의 표에 나오는 모든 모델. 이 순서가 C++에 넘기는 모델 번호다.
static func model_names() -> PackedStringArray:
    var names: Dictionary = {}
    for table: Dictionary in [BUILDINGS, HABITATS]:
        for choices: Dictionary in table.values():
            names.merge(choices)
    for list: Array[String] in [LANDMARKS, WRECKS, LITTER]:
        for model in list:
            names[model] = true
    for model in Outpost.models() + Survey.models():
        names[model] = true
    names[STREET_LAMP] = true
    names[TRAFFIC_LIGHT] = true
    return PackedStringArray(names.keys())
