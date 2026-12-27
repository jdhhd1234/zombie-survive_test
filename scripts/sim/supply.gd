class_name Supply
extends RefCounted
## 작전 물자: 소총탄, 포탄, 연료, 자재. 모두 유한하고 통제 구역이 있어야 다시 찬다.

const PERIOD: float = 20.0  # 보급이 들어오는 간격(초)
const BASE_INCOME := Vector3i(300, 1, 5)
const FOB_INCOME := Vector3i(100, 1, 3)  # FOB 하나마다
# 건설과 생산에 쓰는 자재
const BASE_MATERIALS: int = 10
const ZONE_MATERIALS: int = 10  # 통제 구역 하나마다

var ammo: int = 15000
var shells: int = 1000
var fuel: int = 1000
var materials: int = 160
var forward_bases: int = 0  # 완공한 FOB 수

var _timer: float = 0.0


func step(zones: Array[Zone], delta: float) -> void:
    _timer += delta
    if _timer < PERIOD:
        return
    _timer -= PERIOD
    var income := income_of(zones)
    ammo += income.x
    shells += income.y
    fuel += income.z
    materials += material_income(zones)


## 한 번에 들어오는 양 (소총탄, 포탄, 연료)
func income_of(zones: Array[Zone]) -> Vector3i:
    var income := BASE_INCOME + FOB_INCOME * forward_bases
    for zone in zones:
        if zone.controlled:
            income += zone.income
    return income


func material_income(zones: Array[Zone]) -> int:
    var income := BASE_MATERIALS
    for zone in zones:
        if zone.controlled and zone.id != Scenario.BASE_ZONE:
            income += ZONE_MATERIALS
    return income


func can_pay(shell_cost: int, fuel_cost: int) -> bool:
    return shells >= shell_cost and fuel >= fuel_cost


func pay(shell_cost: int, fuel_cost: int) -> void:
    shells -= shell_cost
    fuel -= fuel_cost


func use_ammo(rounds: int) -> void:
    ammo = maxi(0, ammo - rounds)
