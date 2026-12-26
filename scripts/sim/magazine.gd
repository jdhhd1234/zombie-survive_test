class_name Magazine
extends RefCounted
## 차량과 헬기에 실은 탄. 다 쓰면 못 쏘고, 기지나 FOB에서만 물자의 탄약으로 다시 채운다.

const REFILL_TIME: float = 25.0  # 빈 탄창을 가득 채우는 시간

var capacity: int
var left: int
var price: int  # 한 발을 채울 때 쓰는 물자의 탄약

var _progress: float = 0.0


func _init(size: int, ammo_price: int) -> void:
    capacity = size
    left = size
    price = ammo_price


func is_empty() -> bool:
    return left == 0


func share() -> float:
    if capacity == 0:
        return 1.0
    return float(left) / capacity


func use() -> void:
    left = maxi(0, left - 1)


func refill(supply: Supply, delta: float) -> void:
    if left >= capacity:
        _progress = 0.0
        return
    _progress += capacity / REFILL_TIME * delta
    var rounds := mini(int(_progress), capacity - left)
    _progress -= int(_progress)
    rounds = mini(rounds, supply.ammo / price)
    left += rounds
    supply.use_ammo(rounds * price)
