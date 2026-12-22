extends SceneTree
## 게임 화면을 지정한 카메라 위치에서 PNG로 저장한다.
##
## godot --path . --script res://tests/scene_shot.gd -- out.png x z distance [yaw] [fight]
## 시작 후 몇 초 시뮬레이션이 돌아 유닛이 움직이는 모습을 담는다.
## fight를 주면 병사 넷을 북부 주택가로 보내 교전 장면(총 VFX)을 담는다.

const WAIT_FRAMES: int = 180
const FIGHT_FRAMES: int = 1100
const FIGHT_SQUADS: int = 4

var _frames: int = 0
var _wait: int = WAIT_FRAMES
var _out: String = "user://scene_shot.png"
var _focus := Vector3(0.0, 0.0, 0.0)
var _distance: float = 90.0
var _yaw: float = 0.0
var _fight: bool = false
var _main: Node = null


func _initialize() -> void:
    var args := OS.get_cmdline_user_args()
    if args.size() >= 1:
        _out = args[0]
    if args.size() >= 4:
        _focus = Vector3(float(args[1]), 0.0, float(args[2]))
        _distance = float(args[3])
    if args.size() >= 5:
        _yaw = deg_to_rad(float(args[4]))
    if args.size() >= 6:
        _fight = args[5] == "fight"
    if _fight:
        _wait = FIGHT_FRAMES
    root.size = Vector2i(1600, 900)
    _main = load("res://scenes/main.tscn").instantiate()
    root.add_child(_main)


func _process(_delta: float) -> bool:
    if _frames == 1 and _fight:
        _start_fight()
    var camera := _main.get_node("Camera") as RtsCamera
    camera.snap_to(_focus, _distance, _yaw)
    _frames += 1
    if _frames < _wait:
        return false
    # 교전 장면은 총구 화염이 보이는 순간을 담는다(최대 5초 더 기다린다).
    var gunfire := _main.get_node("Gunfire") as GunfireView
    if _fight and gunfire.flash_count() < 2 and _frames < _wait + 300:
        return false
    root.get_texture().get_image().save_png(_out)
    print("saved " + _out)
    return true


func _start_fight() -> void:
    _main.speed = 4.0
    var target: Vector3 = _main.zones[1].center() + Vector3(-45, 0, 0)
    for i in FIGHT_SQUADS:
        _main.crowd.set_group_target(i, target + Vector3(0, 0, i * 3.0))
