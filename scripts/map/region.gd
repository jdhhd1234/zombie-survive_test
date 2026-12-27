class_name Region
extends RefCounted
## 점령할 수 있는 텍사스의 한 지역. 데이터만 담는다. 지역마다 작전 도시 하나를
## 만들고, 킬린-템플과 켈리 필드에는 도시 동쪽 끝에 큰 군사 구역(Outpost)이 있다.
## 포트 브래넌 기지는 앨파인에만 있고, 다른 지역에는 원정대가 FOB를 차린다.

const ALPINE: StringName = &"alpine"
const WACO: StringName = &"waco"
const KILLEEN: StringName = &"killeen"
const KELLY: StringName = &"kelly"
const ORDER: Array[StringName] = [ALPINE, WACO, KILLEEN, KELLY]
# 군사 구역이 있는 지역은 도시를 줄여 그 자리를 비운다.
const SHORT_CITY := Rect2(135.0, -428.0, 1265.0, 856.0)
const ALL: Dictionary = {
    ALPINE: {
        "name": "앨파인", "place": "브루스터 카운티", "seed": 6035,
        "at": Vector2(-103.66, 30.36), "base": "포트 브래넌 기지",
        "people": 6035, "zones": 10, "threat": 1,
        "needs": [], "home": true, "hills": true,
        "reward": "작전마다 연료 +60",
        "brief": "서부 사막의 산악 마을. 기지 앞마당부터 되찾는다.",
    },
    WACO: {
        "name": "웨이코", "place": "매클레넌 카운티", "seed": 1836,
        "at": Vector2(-97.15, 31.55), "base": "웨이코 원정 FOB",
        "people": 138486,
        "zones": ZoneRules.COUNT, "threat": 2, "needs": [ALPINE],
        "reward": "작전마다 자재 +80",
        "brief": "브래저스강의 다리와 주간고속도로 35호선을 되찾는다.",
    },
    KILLEEN: {
        "name": "킬린-템플", "place": "벨 카운티", "seed": 254,
        "at": Vector2(-97.72, 31.07), "base": "템플 원정 FOB",
        "people": 235168,  # 킬린 153,095명과 템플 82,073명
        "zones": 9, "threat": 3, "needs": [WACO],
        "outpost": &"fort", "reward": "작전마다 M1A2와 브래들리 1대씩 추가",
        "brief": "무너진 미 육군기지 포트 카바조스를 탈환한다.",
    },
    KELLY: {
        "name": "켈리 필드", "place": "샌안토니오", "seed": 210,
        "at": Vector2(-98.58, 29.38), "base": "샌안토니오 원정 FOB",
        "people": 1434625,  # 샌안토니오
        "zones": 9, "threat": 4, "needs": [KILLEEN],
        "outpost": &"airfield", "reward": "공군 지원: F-16C, F-15E",
        "brief": "공군기지를 완전히 점령하면 공군을 쓸 수 있다.",
    },
}

var id: StringName
var display_name: String
var place: String
var map_seed: int
var at: Vector2  # 경도, 위도
var base_name: String
var population: int  # 2020년 미국 인구조사
var zone_count: int
var threat: int  # 1~5
var needs: Array[StringName] = []  # 먼저 점령해야 하는 지역
var outpost: StringName  # 비어 있으면 군사 구역이 없다
var reward: String
var brief: String
var is_home: bool  # 포트 브래넌 기지가 있는 곳. 아니면 원정대의 FOB에서 시작한다
var has_hills: bool  # 도시를 산이 둘러싼다


func _init(region_id: StringName = ALPINE) -> void:
    var row: Dictionary = ALL[region_id]
    id = region_id
    display_name = row["name"]
    place = row["place"]
    map_seed = row["seed"]
    at = row["at"]
    base_name = row["base"]
    population = row["people"]
    zone_count = row["zones"]
    threat = row["threat"]
    needs.assign(row["needs"])
    outpost = row.get("outpost", &"")
    reward = row["reward"]
    brief = row["brief"]
    is_home = row.get("home", false)
    has_hills = row.get("hills", false)


## 작전을 시작할 때 구역에 있는 좀비 수. 인구가 많을수록 많다.
func zombie_count() -> int:
    var count := sqrt(population) * ZoneRules.ZOMBIES_PER_ROOT
    return mini(ZoneRules.MAX_ZOMBIES,
            roundi(count / ZoneRules.ZOMBIE_ROUNDING)
            * ZoneRules.ZOMBIE_ROUNDING)


func city() -> Rect2:
    if outpost.is_empty():
        return Scenario.CITY
    return SHORT_CITY
