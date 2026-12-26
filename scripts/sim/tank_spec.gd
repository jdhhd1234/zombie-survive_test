class_name TankSpec
extends RefCounted
## 전차, 장갑차, 공병 장비의 기종별 수치. 데이터만 담는다. 거리는 미터, 시간은 초, 각도는 라디안.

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
var health: float = 1600.0
var bite_share: float = 0.012  # 좀비가 두드린 피해 가운데 장갑을 뚫는 비율
var seats: int = 0  # 태울 수 있는 병사
var has_cannon: bool = true  # false면 옥상 기총만 있다
# 실을 수 있는 탄. 다 쓰면 기지나 FOB에서 채운다(Magazine)
var cannon_rounds: int = 0
var cannon_price: int = 1  # 한 발에 드는 물자의 탄약
var belt: int = 0  # 기관총탄
# 한 번에 이어 쏘는 발 수와 그 사이 간격. clip이 1이면 한 발마다 장전한다
var clip: int = 1
var clip_interval: float = 0.0
var min_range: float = 15.0
var cluster: int = 4  # 스스로 주포를 쏠 만큼 뭉친 좀비 수
# 앞에 쌓인 시체가 이만큼이면 거의 움직이지 못한다
var corpse_limit: int = 24
var repair_rate: float = 0.0  # 곁의 차를 고치는 초당 내구도
var rear_arm: bool = false  # 굴착팔이 뒤에 달려 있다
var wheel_radius: float = 0.36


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
    spec.cannon_rounds = 40
    spec.cannon_price = 40
    spec.belt = 2400
    spec.corpse_limit = 26
    return spec


## 보병을 태우는 8륜 장갑차. 길이 6.95m, 폭 2.72m, 무장은 원격 조종 12.7mm 기총뿐이다.
static func stryker() -> TankSpec:
    var spec := TankSpec.new()
    spec.display_name = "스트라이커"
    spec.model = "vehicles/stryker"
    spec.roof_gun_name = "M2 12.7mm"
    spec.hull_width = 2.9
    spec.hull_length = 6.9
    spec.hull_shift = 0.0
    spec.speed = 17.0
    spec.turn_rate = deg_to_rad(60.0)
    spec.turret_rate = deg_to_rad(60.0)
    spec.reload_time = 1.0
    spec.blast_radius = 1.0
    spec.has_cannon = false
    spec.belt = 2000
    spec.corpse_limit = 12
    spec.health = 650.0
    spec.bite_share = 0.03
    spec.seats = 12
    spec.wheel_radius = 0.53
    return spec


## 25mm 고폭탄을 이어 쏘는 보병전투차. 길이 6.55m, 폭 3.28m.
## 한 발은 M1A2의 포탄보다 훨씬 약하지만 열 발씩 쏜다.
static func bradley() -> TankSpec:
    var spec := TankSpec.new()
    spec.display_name = "브래들리"
    spec.model = "vehicles/bradley"
    spec.cannon_name = "25mm"
    spec.roof_gun_name = "M240 7.62mm"
    spec.hull_width = 3.1
    spec.hull_length = 6.4
    spec.hull_shift = -0.1
    spec.speed = 14.0
    spec.turn_rate = deg_to_rad(55.0)
    spec.turret_rate = deg_to_rad(60.0)
    spec.reload_time = 3.5
    spec.blast_radius = 3.0
    spec.blast_damage = 110.0
    spec.cannon_rounds = 300
    spec.cannon_price = 6
    spec.belt = 2200
    spec.clip = 10
    spec.clip_interval = 0.25
    spec.min_range = 7.0
    spec.cluster = 1
    spec.corpse_limit = 17
    spec.health = 1000.0
    spec.bite_share = 0.02
    spec.seats = 8
    spec.wheel_radius = 0.31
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
    spec.health = 700.0
    spec.bite_share = 0.03
    spec.builder = true
    return spec


## 앞에 도저날, 뒤에 굴착팔이 달린 전투공병차량. 짓고, 고치고, 시체 더미를 민다.
static func engineer_vehicle() -> TankSpec:
    var spec := TankSpec.new()
    spec.display_name = "공병차량"
    spec.model = "vehicles/engineer_vehicle"
    spec.hull_width = 3.2
    spec.hull_length = 7.1
    spec.hull_shift = 1.2
    spec.speed = 11.0
    spec.turn_rate = deg_to_rad(50.0)
    spec.turret_rate = deg_to_rad(40.0)
    spec.armed = false
    spec.health = 1200.0
    spec.bite_share = 0.015
    spec.builder = true
    spec.repair_rate = 16.0
    spec.rear_arm = true
    spec.corpse_limit = 70
    return spec
