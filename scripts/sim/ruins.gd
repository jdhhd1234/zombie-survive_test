class_name Ruins
extends RefCounted
## 폭발이 건물과 세워 둔 차를 부수는 규칙. 포탄, 로켓, 포격, 부머, 차량 폭발이
## 모두 CrowdSystem.get_blast_events로 들어온다.
## 건물은 기둥, 보, 슬래브, 벽체마다 내구도 변수가 있고(C++ RuinSystem), 0이 되면
## 떨어진다. 받침을 잃은 부재도 따라 떨어지고, 무게를 넘겨받은 기둥은 피로가
## 쌓여 뒤늦게 무너진다.

signal opened(site: int)  # 건물이 처음 맞아 부재로 나뉘었다
signal collapsed(site: int)  # 절반 넘게 무너졌다
signal car_exploded(site: int)

const HIT_HEIGHT: float = 2.2  # 폭발이 벽을 때리는 높이
# 벽체 하나를 한 번에 부수는 피해. 높은 건물일수록 튼튼하다
const TOUGHNESS: float = 230.0
const TOUGHNESS_PER_METER: float = 9.0
const DEBRIS_DAMAGE: float = 300.0  # 무너지는 건물 둘레의 좀비가 깔린다

const BOX_FIELDS: int = 6  # RuinSystem.get_ground_boxes의 상자 하나

const CAR_HEALTH: float = 130.0
const CAR_RADIUS: float = 6.5
const CAR_DAMAGE: float = 280.0
const FUSE := Vector2(0.15, 0.6)  # 맞고 터지기까지. 늘어선 차가 차례로 터진다
const CARS: Array[String] = [
    "props/wrecked_car", "vehicles/wrecked_police_car",
    "vehicles/wrecked_bus", "vehicles/military_truck",
    "vehicles/patrol_vehicle",
]

var core := RuinSystem.new()
var sites: Array[PropSite] = []

var _library: AssetLibrary
var _models: Dictionary = {}  # 모델 이름 -> RuinSystem의 모델 번호
var _burning: Array[int] = []  # 곧 터질 차
var _rng := RandomNumberGenerator.new()


static func is_breakable(model: String) -> bool:
    return model.begins_with("buildings/") or model in CARS


func setup(props: Array[PropSite], library: AssetLibrary) -> void:
    _rng.seed = 5
    _library = library
    sites = props
    for site in sites:
        site.is_car = site.model in CARS
        site.health = CAR_HEALTH
        var bounds := library.model_mesh(site.model).get_aabb()
        core.add_site(site.placement, bounds,
                TOUGHNESS + TOUGHNESS_PER_METER * bounds.size.y)


func model_id(model: String) -> int:
    if not _models.has(model):
        var surfaces: Array = []
        var mesh := _library.model_mesh(model)
        for surface in mesh.get_surface_count():
            surfaces.append(mesh.surface_get_arrays(surface))
        _models[model] = core.add_model(surfaces)
    return _models[model]


## 전투 단계마다: 이번 단계의 폭발을 받고, 불붙은 차를 터뜨린다.
func step(crowd: CrowdSystem, delta: float) -> void:
    var events := crowd.get_blast_events()
    var fields := CrowdSystem.BLAST_EVENT_FIELDS
    for i in range(0, events.size() - fields + 1, fields):
        blast(Vector3(events[i], 0.0, events[i + 1]), events[i + 2],
                events[i + 3])
    for i in range(_burning.size() - 1, -1, -1):
        var site := sites[_burning[i]]
        site.fuse -= delta
        if site.fuse > 0.0:
            continue
        var at := _center(site)
        # 다음 전투 단계에서 둘레의 유닛, 차량, 건물, 다른 차를 때린다.
        crowd.add_strike(at, at, CAR_RADIUS, CAR_DAMAGE, true, true)
        core.remove_site(_burning[i])
        car_exploded.emit(_burning[i])
        _burning.remove_at(i)


## 매 프레임: 피로를 쌓고 잔해를 떨어뜨린다. 잔해가 멎으면 길을 다시 그린다.
func advance(crowd: CrowdSystem, delta: float) -> void:
    core.step(delta)
    for id in core.take_collapsed():
        var site := sites[id]
        var size := _library.model_mesh(site.model).get_aabb().size
        var at := _center(site)
        crowd.add_strike(at, at, maxf(size.x, size.z) * 0.6, DEBRIS_DAMAGE,
                false)
        collapsed.emit(id)
    for id in core.take_ground_changed():
        _update_obstacles(id)


## 건물 전체를 막던 상자를 남은 1층 벽과 기둥, 높은 잔해로 바꾼다.
func _update_obstacles(id: int) -> void:
    var site := sites[id]
    var margins: Dictionary = {}  # CrowdSystem -> 부풀린 폭
    for obstacle: Array in site.obstacles:
        margins[obstacle[0]] = obstacle[2]
        obstacle[0].remove_obstacle(obstacle[1])
    site.obstacles.clear()
    var boxes := core.get_ground_boxes(id)
    for map: CrowdSystem in margins:
        var margin: float = margins[map]
        var grow := Vector2.ONE * margin * 2.0
        for i in range(0, boxes.size(), BOX_FIELDS):
            var at := Vector3(boxes[i], 0.0, boxes[i + 1])
            var size := Vector2(boxes[i + 2], boxes[i + 3]) + grow
            site.obstacles.append([map, map.add_obstacle(
                    at, size, boxes[i + 4], false, boxes[i + 5]),
                    margin])


func blast(at: Vector3, radius: float, damage: float) -> void:
    for id in core.find_sites(at, radius):
        var site := sites[id]
        if site.is_car:
            _hit_car(id, damage)
            continue
        if not core.has_body(id):
            core.attach_body(id, model_id(site.model))
            opened.emit(id)
        core.hit_site(id, at + Vector3.UP * HIT_HEIGHT, radius, damage)


func _hit_car(id: int, damage: float) -> void:
    var site := sites[id]
    site.health -= damage
    if site.health <= 0.0 and site.fuse < 0.0:
        site.fuse = _rng.randf_range(FUSE.x, FUSE.y)
        _burning.append(id)


func _center(site: PropSite) -> Vector3:
    return site.center(_library.model_mesh(site.model).get_aabb())
