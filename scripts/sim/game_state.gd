class_name GameState
extends RefCounted
## 자원, 사기, 치안, 감염 등 군정부 전체 상태.

signal message(text: String)

var day: int = 1
var day_time: float = 0.0
var ammo: float = Balance.START_AMMO
var fuel: float = Balance.START_FUEL
var food: float = Balance.START_FOOD
var meds: float = Balance.START_MEDS
var morale: float = Balance.START_MORALE
var security: float = Balance.START_SECURITY
var civilians: int = 0
var infected_civilians: int = 0
var losses_today: int = 0
var food_short: bool = false
var power_out: bool = false
var outcome: String = ""
var rng := RandomNumberGenerator.new()


func _init(seed_value: int = 1) -> void:
    rng.seed = seed_value


func notify(text: String) -> void:
    message.emit("[%d일차] %s" % [day, text])


func roll(count: int, chance: float) -> int:
    var hits := 0
    for i in count:
        if rng.randf() < chance:
            hits += 1
    return hits
