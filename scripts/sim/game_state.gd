class_name GameState
extends RefCounted
## 전투 진행 상황: 시간, 물자, 전과, 승패.

signal message(text: String)
signal alarm(text: String)

var day: int = 1
var day_time: float = 0.0
var supply := Supply.new()
var zombies_killed: int = 0
var soldiers_lost: int = 0
var survivors_saved: int = 0
var survivors_lost: int = 0
var survivors_abandoned: int = 0  # 대피소가 차서 받아 주지 못한 사람
var fallen: PackedVector3Array = []  # 새로 물려 죽은 사람의 위치. HordeForce가 읽고 비운다
var outcome: String = ""
var loss_reason: String = ""
var win_reason: String = ""


func notify(text: String) -> void:
    message.emit("[%d일차] %s" % [day, text])


## 바로 대응해야 하는 소식. 화면 가운데에 크게 뜬다.
func alert(text: String) -> void:
    notify(text)
    alarm.emit(text)
