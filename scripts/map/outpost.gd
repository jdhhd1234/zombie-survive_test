class_name Outpost
extends RefCounted
## 도시 동쪽 끝의 큰 군사 구역: 무너진 포트 카바조스와 켈리 필드 비행장.
## 길과 건물 자리는 실측 지도(Survey)에 있다. 비행장은 실제의 0.235배로 줄였다.
## 여기에는 대표 건물, 버려진 장비, 울타리만 적는다. 0도면 정면이 +Z를 본다.

const RECTS: Dictionary = {
    &"fort": Rect2(1440.0, -410.0, 440.0, 820.0),
    &"airfield": Rect2(1440.0, -410.0, 440.0, 820.0),
}
const NAMES: Dictionary = {
    &"fort": "포트 카바조스", &"airfield": "켈리 필드 비행장",
}
# 도시의 좀비와 생존자 가운데 이 구역이 갖는 비율
const ZOMBIE_SHARE: float = 0.2
const SURVIVOR_SHARE: float = 0.12
const INCOME: Dictionary = {
    &"fort": Vector3i(300, 5, 15), &"airfield": Vector3i(200, 3, 30),
}
const FENCE: String = "props/chainlink_fence"
const FENCE_LENGTH: float = 4.0
const GATE_HALF: float = 16.0  # 정문과 길이 지나는 곳에 비워 두는 폭의 절반

# [모델, x, z, 방향]. 지도 좌표다
const FORT: Array = [
    ["buildings/fort_hq", 1599.0, 84.0, 174.0],
    ["vehicles/m1a2", 1700.0, -52.0, 180.0],
    ["vehicles/m1a2", 1712.0, -52.0, 180.0],
    ["vehicles/m1a2", 1724.0, -51.0, 172.0],
    ["vehicles/m1a2", 1748.0, -52.0, 180.0],
    ["vehicles/bradley", 1700.0, -26.0, 0.0],
    ["vehicles/bradley", 1713.0, -26.0, 6.0],
    ["vehicles/military_truck", 1740.0, -24.0, 90.0],
    ["vehicles/military_truck", 1740.0, -16.0, 90.0],
    ["vehicles/military_truck", 1762.0, -22.0, 84.0],
    ["vehicles/patrol_vehicle", 1780.0, -48.0, 30.0],
    ["vehicles/howitzer", 1800.0, -10.0, 90.0],
    ["vehicles/howitzer", 1820.0, -10.0, 90.0],
    ["props/debris_pile", 1640.0, 40.0, 0.0],
    ["props/debris_pile", 1560.0, 30.0, 40.0],
    ["props/debris_pile", 1690.0, 90.0, 0.0],
    ["props/military_tent", 1680.0, 150.0, 90.0],
    ["props/military_tent", 1680.0, 160.0, 90.0],
    ["props/military_tent", 1680.0, 170.0, 90.0],
    ["props/watchtower", 1450.0, -400.0, 0.0],
    ["props/watchtower", 1870.0, -400.0, 0.0],
    ["props/watchtower", 1450.0, 400.0, 0.0],
    ["props/watchtower", 1870.0, 400.0, 0.0],
    ["props/watchtower", 1448.0, 28.0, 0.0],
]
const AIRFIELD: Array = [
    ["buildings/control_tower", 1517.0, 48.0, 90.0],
    ["buildings/hangar", 1518.0, 100.0, 90.0],
    ["buildings/hangar", 1528.0, 138.0, 90.0],
    ["buildings/hangar", 1538.0, 176.0, 90.0],
    ["vehicles/f16", 1561.0, 84.0, 96.0],
    ["vehicles/f16", 1566.0, 102.0, 96.0],
    ["vehicles/f16", 1571.0, 120.0, 90.0],
    ["vehicles/f15e", 1577.0, 144.0, 96.0],
    ["vehicles/f15e", 1584.0, 170.0, 96.0],
    ["vehicles/f16", 1650.0, -120.0, 148.0],
    ["vehicles/military_truck", 1560.0, 200.0, 0.0],
    ["vehicles/patrol_vehicle", 1548.0, 62.0, 20.0],
    ["props/barrel_cluster", 1545.0, 74.0, 0.0],
    ["props/crate_stack", 1552.0, 208.0, 0.0],
    ["props/debris_pile", 1664.0, -96.0, 0.0],
    ["props/watchtower", 1450.0, -400.0, 0.0],
    ["props/watchtower", 1870.0, -400.0, 0.0],
    ["props/watchtower", 1450.0, 400.0, 0.0],
    ["props/watchtower", 1870.0, 400.0, 0.0],
]
# 콘크리트로 덮는 바닥 (중심 x, z, 폭, 깊이)
const PADS: Dictionary = {
    &"fort": [[1755.0, -30.0, 150.0, 80.0], [1599.0, 125.0, 90.0, 40.0]],
    &"airfield": [[1556.0, 130.0, 96.0, 190.0]],
}
const RUNWAY_DASH: float = 20.0
# 실제 사단본부는 훨씬 넓다. 대표 건물 둘레의 실측 자리는 비운다
const HQ_YARD := Rect2(1548.0, 38.0, 104.0, 96.0)


## 바닥을 깔고 대표 건물과 장비를 놓는다. 실측한 건물을 세우기 전에 부른다.
static func build(map: CityMap, kind: StringName) -> void:
    for pad: Array in PADS[kind]:
        map.core.paint_concrete(Vector2(pad[0], pad[1]),
                Vector2(pad[2], pad[3]), 0.0)
    var parts := FORT
    if kind == &"airfield":
        parts = AIRFIELD
        for runway in map.survey.runways:
            _mark_runway(map, runway)
    for part: Array in parts:
        if not map.core.try_place(map.names.find(part[0]),
                Vector2(part[1], part[2]), deg_to_rad(part[3]), 0.5,
                MapGenerator.TAKEN_SOLID):
            push_warning("%s does not fit the outpost" % part[0])
    if kind == &"fort":
        map.core.reserve(HQ_YARD)
    _fence(map, RECTS[kind])


## 건물을 다 세운 뒤: 비행장과 포장한 바닥에는 나무와 풀이 자라지 않게 한다.
static func keep_clear(map: CityMap, kind: StringName) -> void:
    if kind == &"airfield":
        map.core.reserve((RECTS[kind] as Rect2).grow(-6.0))
    for pad: Array in PADS[kind]:
        var size := Vector2(pad[2], pad[3])
        map.core.reserve(Rect2(Vector2(pad[0], pad[1]) - size * 0.5, size))


static func models() -> Array[String]:
    var names: Array[String] = [FENCE]
    for part: Array in FORT + AIRFIELD:
        if not part[0] in names:
            names.append(part[0])
    return names


## 사방을 철망으로 두르고, 정문과 길이 지나는 자리는 비운다.
static func _fence(map: CityMap, rect: Rect2) -> void:
    var corners: Array[Vector2] = [
        rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
        Vector2(rect.position.x, rect.end.y),
    ]
    for i in corners.size():
        var from := corners[i]
        var ahead := corners[(i + 1) % corners.size()] - from
        var steps := int(ahead.length() / FENCE_LENGTH)
        var yaw := PI * 0.5 * (i % 2)
        for step in steps:
            var at := from + ahead * (step + 0.5) / steps
            var open := (map.core.flags_at(at) & MapGenerator.TAKEN_ROAD) != 0
            if at.x < rect.position.x + 1.0 and absf(at.y) < GATE_HALF:
                open = true
            if not open:
                map.core.add_model(map.names.find(FENCE), at, yaw)


## 활주로 중심선과 양 끝의 줄무늬
static func _mark_runway(map: CityMap, runway: PackedVector2Array) -> void:
    var spots: Array = map.marks[StreetDresser.Mark.WHITE]
    for spot in StreetDresser.walk(runway, 24.0, RUNWAY_DASH):
        spots.append(_stripe(Vector2(spot.x, spot.y), spot.z, 3.0, 4.0))
    for tip: int in [0, runway.size() - 1]:
        var inner := runway[absi(tip - 1)]
        var ahead := (inner - runway[tip]).normalized()
        for i in 7:
            var across := ahead.orthogonal() * (i - 3) * 3.6
            spots.append(_stripe(runway[tip] + ahead * 10.0 + across,
                    atan2(ahead.x, ahead.y), 7.0, 4.5))


static func _stripe(
        at: Vector2, yaw: float, wide: float, long: float
) -> Transform3D:
    var basis := (Basis(Vector3.UP, yaw)
            * Basis.from_scale(Vector3(wide, 1.0, long)))
    return Transform3D(basis, Vector3(at.x, 0.05, at.y))
