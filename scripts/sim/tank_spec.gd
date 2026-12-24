class_name TankSpec
extends RefCounted
## 전차와 포크레인의 기종별 수치. 데이터만 담는다. 거리는 미터, 시간은 초, 각도는 라디안.

var display_name: String
var model: String  # assets/models/v2 아래 이름
var cannon_name: String
var roof_gun_name: String
# 모델에서 잰 차체 바닥 크기. shift는 모델 원점에서 차체 중심까지(앞이 +)
var hull_width: float
var hull_length: float
var hull_shift: float
var speed: float
var turn_rate: float
var turret_rate: float
var reload_time: float
var blast_radius: float
var blast_damage: float
var armed: bool = true
var builder: bool = false  # 시설을 짓는다


static func m1a2() -> TankSpec:
    var spec := TankSpec.new()
    spec.display_name = "M1A2"
    spec.model = "vehicles/m1a2"
    spec.cannon_name = "120mm"
    spec.roof_gun_name = "M2 12.7mm"
    spec.hull_width = 3.8
    spec.hull_length = 7.7
    spec.hull_shift = -0.8
    spec.speed = 12.0
    spec.turn_rate = deg_to_rad(50.0)
    spec.turret_rate = deg_to_rad(42.0)
    spec.reload_time = 6.0
    spec.blast_radius = 8.0
    spec.blast_damage = 400.0
    return spec


## 실제 T-90의 주포는 125mm이고 자동장전이라 장전이 일정하다.
static func t90() -> TankSpec:
    var spec := TankSpec.new()
    spec.display_name = "T-90"
    spec.model = "vehicles/t90"
    spec.cannon_name = "125mm"
    spec.roof_gun_name = "NSVT 12.7mm"
    spec.hull_width = 3.6
    spec.hull_length = 6.9
    spec.hull_shift = -0.3
    spec.speed = 11.0
    spec.turn_rate = deg_to_rad(45.0)
    spec.turret_rate = deg_to_rad(30.0)
    spec.reload_time = 7.0
    spec.blast_radius = 9.0
    spec.blast_damage = 420.0
    return spec


## 건설 장비. 무기는 없고 전차처럼 몰 수 있다.
static func excavator() -> TankSpec:
    var spec := TankSpec.new()
    spec.display_name = "포크레인"
    spec.model = "vehicles/excavator"
    spec.hull_width = 3.2
    spec.hull_length = 4.6
    spec.hull_shift = 0.0
    spec.speed = 8.0
    spec.turn_rate = deg_to_rad(55.0)
    spec.turret_rate = deg_to_rad(45.0)
    spec.armed = false
    spec.builder = true
    return spec
