class_name GameState
extends RefCounted
## 전투 진행 상황: 시간, 전과, 승패.

signal message(text: String)

var day: int = 1
var day_time: float = 0.0
var zombies_killed: int = 0
var soldiers_lost: int = 0
var outcome: String = ""


func notify(text: String) -> void:
    message.emit("[%d일차] %s" % [day, text])
