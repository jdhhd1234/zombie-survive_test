extends SceneTree
## 게임 화면을 지정한 카메라 위치에서 PNG로 저장한다.
##
## godot --path . --script res://tests/scene_shot.gd -- out.png x z distance
## 시작 후 몇 초 시뮬레이션이 돌아 유닛이 움직이는 모습을 담는다.

const WAIT_FRAMES: int = 180

var _frames: int = 0
var _out: String = "user://scene_shot.png"
var _focus := Vector3(0.0, 0.0, 0.0)
var _distance: float = 90.0
var _main: Node = null


func _initialize() -> void:
    var args := OS.get_cmdline_user_args()
    if args.size() >= 1:
        _out = args[0]
    if args.size() >= 4:
        _focus = Vector3(float(args[1]), 0.0, float(args[2]))
        _distance = float(args[3])
    root.size = Vector2i(1600, 900)
    _main = load("res://scenes/main.tscn").instantiate()
    root.add_child(_main)


func _process(_delta: float) -> bool:
    var camera := _main.get_node("Camera") as RtsCamera
    camera.focus = _focus
    camera.distance = _distance
    camera.position = _focus + Vector3(
            0.0, sin(RtsCamera.PITCH), cos(RtsCamera.PITCH)) * _distance
    _frames += 1
    if _frames < WAIT_FRAMES:
        return false
    root.get_texture().get_image().save_png(_out)
    print("saved " + _out)
    return true
