class_name RegionLook
extends RefCounted
## 지역마다 다른 모습: 구역의 실제 지명과 자리, 길가의 건물, 식생, 땅 색.
## 자리는 게임 지도의 (x, z)이고 tools/survey_city.py가 만든 실측 지도에 맞췄다.

# [이름, 종류(ZoneRules.KINDS), x, z, 한가운데 세울 건물]
const SITES: Dictionary = {
    Region.ALPINE: [
        ["웨스트 애비뉴 주택가", &"houses", 242.0, -110.0, ""],
        ["브루스터 카운티 법원", &"hospital", 450.0, -10.0,
                "buildings/office"],
        ["세인트제임스 교회", &"church", 545.0, -308.0, "buildings/church"],
        ["머피가 주택가", &"houses", 455.0, 312.0, ""],
        ["그라나다 극장가", &"downtown", 755.0, 88.0,
                "buildings/brick_block"],
        ["철도변 화물창고", &"depot", 865.0, 312.0,
                "buildings/supply_depot"],
        ["홀랜드대로 상가", &"market", 1122.0, 60.0,
                "buildings/supermarket"],
        ["118번 국도 정비창", &"factory", 1350.0, 325.0,
                "buildings/warehouse"],
        ["동부 모텔촌", &"market", 1428.0, 55.0, "buildings/motel"],
        ["설로스 주립대", &"school", 1730.0, -215.0, "buildings/school"],
    ],
    Region.WACO: [
        ["세인트폴 교회", &"church", 305.0, 32.0, "buildings/church"],
        ["세인트프랜시스 성당", &"church", 375.0, -248.0,
                "buildings/church"],
        ["매클레넌 법원", &"hospital", 485.0, 147.0, "buildings/office"],
        ["오스틴가 도심", &"downtown", 615.0, 272.0, "buildings/skyscraper"],
        ["컨벤션 센터", &"market", 785.0, -58.0, "buildings/supermarket"],
        ["현수교 남단", &"shops", 925.0, -128.0, ""],
        ["닥터페퍼 박물관", &"factory", 885.0, 372.0,
                "buildings/brick_block"],
        ["강북 공원", &"park", 1215.0, -248.0, ""],
        ["리버가 호텔지구", &"shops", 1365.0, 182.0, "buildings/office"],
        ["엘름가", &"market", 1465.0, -358.0, "buildings/supermarket"],
        ["포스터 경기장", &"school", 1555.0, 272.0, ""],
        ["동부 변전소", &"power", 1695.0, -20.0, "buildings/power_plant"],
    ],
    Region.KILLEEN: [
        ["16번가 주택가", &"houses", 195.0, 40.0, ""],
        ["정비소 거리", &"factory", 402.0, -320.0, "buildings/warehouse"],
        ["애비뉴 G 모텔촌", &"market", 402.0, -186.0, "buildings/motel"],
        ["킬린 도심", &"downtown", 527.0, 205.0, "buildings/office"],
        ["한인 침례교회", &"church", 647.0, -224.0, "buildings/church"],
        ["산타페 광장", &"depot", 793.0, 189.0, "buildings/supply_depot"],
        ["놀런 개천 아파트", &"houses", 1060.0, -336.0,
                "buildings/apartment"],
        ["베테랑스대로 상가", &"market", 1093.0, -170.0,
                "buildings/supermarket"],
        ["칼리지가 학교", &"school", 1093.0, 364.0, "buildings/school"],
    ],
    Region.KELLY: [
        ["윈스턴 주택가", &"houses", 265.0, 140.0, ""],
        ["서부 벌판 창고", &"depot", 257.0, -171.0, "buildings/warehouse"],
        ["직업학교", &"school", 454.0, 295.0, "buildings/rowhouse"],
        ["케네디 고등학교", &"school", 715.0, 222.0, ""],
        ["케네디 공원", &"park", 732.0, -138.0, ""],
        ["북부 주택가", &"houses", 805.0, -351.0, ""],
        ["36번가 상가", &"shops", 953.0, 287.0, "buildings/supermarket"],
        ["포트 주택단지", &"houses", 1108.0, -24.0, ""],
        ["빌리 미첼 상가", &"market", 1239.0, -326.0, "buildings/office"],
    ],
}
const SITE_SIZE: float = 112.0

# 실측한 건물이 없는 길가를 채울 때 쓴다. 없는 용도는 TexasRules.BUILDINGS를 쓴다.
const FRONTAGE: Dictionary = {
    Region.ALPINE: {  # 띄엄띄엄 선 단층집과 낮은 벽돌 상가
        MapGenerator.USE_DOWNTOWN: {
            "buildings/brick_block": 2.0, "buildings/house_b": 1.5,
            "buildings/rowhouse": 1.0, "buildings/shop": 0.5,
        },
        MapGenerator.USE_COMMERCIAL: {
            "buildings/motel": 1.5, "buildings/supermarket": 1.0,
            "buildings/gas_station": 0.5, "buildings/shop": 0.5,
        },
        MapGenerator.USE_APARTMENTS: {
            "buildings/ranch_house": 1.5, "buildings/house_a": 1.0,
        },
        MapGenerator.USE_HOUSES: {
            "buildings/ranch_house": 2.0, "buildings/house_a": 1.0,
        },
    },
    Region.WACO: {  # 벽돌 건물이 이어진 옛 시내
        MapGenerator.USE_DOWNTOWN: {
            "buildings/brick_block": 5.0, "buildings/office": 1.5,
            "buildings/shop": 1.5, "buildings/apartment": 1.0,
        },
        MapGenerator.USE_COMMERCIAL: {
            "buildings/brick_block": 2.0, "buildings/shop": 1.5,
            "buildings/office": 1.0, "buildings/motel": 0.7,
        },
        MapGenerator.USE_HOUSES: {
            "buildings/house_b": 2.0, "buildings/rowhouse": 1.0,
            "buildings/ranch_house": 1.0,
        },
    },
    Region.KILLEEN: {  # 낮은 단층집과 길가 상가
        MapGenerator.USE_DOWNTOWN: {
            "buildings/shop": 3.0, "buildings/brick_block": 1.5,
        },
        MapGenerator.USE_COMMERCIAL: {
            "buildings/shop": 1.5, "buildings/motel": 1.5,
            "buildings/gas_station": 0.35, "buildings/warehouse_b": 1.0,
        },
        MapGenerator.USE_APARTMENTS: {
            "buildings/rowhouse_b": 1.5, "buildings/ranch_house": 1.5,
        },
        MapGenerator.USE_HOUSES: {"buildings/ranch_house": 1.0},
    },
    Region.KELLY: {  # 작은 집이 촘촘한 주택가와 공업 단지
        MapGenerator.USE_HOUSES: {
            "buildings/house_a": 4.0, "buildings/ranch_house": 1.0,
            "buildings/house_b": 0.6,
        },
        MapGenerator.USE_COMMERCIAL: {
            "buildings/supermarket": 1.0, "buildings/warehouse_b": 1.0,
            "buildings/gas_station": 1.0, "buildings/shop": 1.0,
        },
        MapGenerator.USE_INDUSTRY: {
            "buildings/warehouse_b": 2.0, "buildings/supply_depot": 1.0,
        },
    },
}
# 길가를 채우는 정도. 용도별 확률(TexasRules.USES)에 곱한다
const FILL: Dictionary = {
    Region.ALPINE: 0.5, Region.WACO: 0.9, Region.KILLEEN: 0.9,
    Region.KELLY: 1.0,
}
# 실제 건물 자리에 이보다 높은(m) 모델을 세우지 않는다. 없는 지역은 제한이 없다
const TALLEST: Dictionary = {Region.ALPINE: 15.0}
# 풀 대신 맨흙이 드러난 정도
const BARE: Dictionary = {Region.ALPINE: 0.5}
# 블랙랜드 초원의 웨이코는 느릅나무와 참나무, 석회암 언덕의 킬린은 향나무,
# 메마른 남부의 샌안토니오는 메스키트와 선인장이 많다. 치와와 사막의 앨파인은
# 나무가 드물고 덤불과 선인장뿐이다.
const HABITATS: Dictionary = {
    Region.ALPINE: {
        "wild": {"nature/prickly_pear": 0.5, "nature/shrub": 0.3,
                "nature/juniper": 0.12, "nature/mesquite": 0.08},
        "town": {"nature/mesquite": 0.5, "nature/juniper": 0.3,
                "nature/prickly_pear": 0.2},
        "brush": {"nature/prickly_pear": 0.7, "nature/shrub": 0.3},
    },
    Region.WACO: {
        "wild": {"nature/cedar_elm": 0.45, "nature/live_oak": 0.35,
                "nature/mesquite": 0.12, "nature/juniper": 0.08},
        "town": {"nature/live_oak": 0.55, "nature/cedar_elm": 0.45},
        "brush": {"nature/shrub": 0.9, "nature/prickly_pear": 0.1},
    },
    Region.KILLEEN: {
        "wild": {"nature/juniper": 0.62, "nature/live_oak": 0.22,
                "nature/mesquite": 0.08, "props/tree_dead": 0.08},
        "town": {"nature/live_oak": 0.4, "nature/juniper": 0.35,
                "nature/cedar_elm": 0.25},
        "brush": {"nature/shrub": 0.7, "nature/prickly_pear": 0.3},
    },
    Region.KELLY: {
        "wild": {"nature/mesquite": 0.72, "nature/live_oak": 0.12,
                "props/tree_dead": 0.16},
        "town": {"nature/mesquite": 0.5, "nature/live_oak": 0.4,
                "props/tree_dead": 0.1},
        "brush": {"nature/prickly_pear": 0.65, "nature/shrub": 0.35},
    },
}
# 용도마다 바닥이 콘크리트인 정도. TexasRules.USES의 값을 바꾼다
const PAVING: Dictionary = {
    Region.ALPINE: {MapGenerator.USE_COMMERCIAL: 0.45,
            MapGenerator.USE_APARTMENTS: 0.2},
    Region.WACO: {MapGenerator.USE_COMMERCIAL: 0.7},
    Region.KILLEEN: {MapGenerator.USE_COMMERCIAL: 0.55,
            MapGenerator.USE_APARTMENTS: 0.35},
    Region.KELLY: {MapGenerator.USE_COMMERCIAL: 0.8,
            MapGenerator.USE_INDUSTRY: 0.6},
}
# 풀밭의 색: 마른 곳, 무성한 곳
const TINTS: Dictionary = {
    Region.ALPINE: [Color(1.0, 0.8, 0.58), Color(1.0, 0.86, 0.6)],
    Region.WACO: [Color(0.9, 0.97, 0.8), Color(0.66, 0.84, 0.6)],
    Region.KILLEEN: [Color(1.0, 0.95, 0.84), Color(0.8, 0.88, 0.7)],
    Region.KELLY: [Color(1.0, 0.86, 0.62), Color(0.92, 0.88, 0.6)],
}
