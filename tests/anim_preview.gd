extends SceneTree
## 구운 유닛 애니메이션을 MultiMesh로 그려 PNG로 저장한다.
##
## godot --path . --script res://tests/anim_preview.gd -- infantry out.png 0 8
## 줄마다 동작 자리 하나, 칸마다 다른 프레임이다. 인자는 LOD, 첫 동작 순번.

const COLUMNS: int = 6
const POSES: Array[int] = [
    CrowdSystem.POSE_IDLE, CrowdSystem.POSE_MOVE, CrowdSystem.POSE_FIRE,
    CrowdSystem.POSE_FIRE_MOVE, CrowdSystem.POSE_RELOAD,
    CrowdSystem.POSE_WOUNDED, CrowdSystem.POSE_ATTACK,
    CrowdSystem.POSE_SEARCH, CrowdSystem.POSE_ALERT, CrowdSystem.POSE_DIVE,
    CrowdSystem.POSE_COVER, CrowdSystem.POSE_COVER_FIRE,
    CrowdSystem.POSE_RADIO, CrowdSystem.POSE_LISTEN,
    CrowdSystem.POSE_BANDAGE, CrowdSystem.POSE_WOUNDED_SIT,
]

const ROWS: int = 8

var _frames: int = 0
var _out: String = ""


func _initialize() -> void:
    var args := OS.get_cmdline_user_args()
    var unit_name := "infantry"
    _out = "user://anim_preview.png"
    if args.size() >= 1:
        unit_name = args[0]
    if args.size() >= 2:
        _out = args[1]
    var lod := 0
    if args.size() >= 3:
        lod = int(args[2])
    # 한 장에 ROWS개 동작만 담는다. 넷째 인자는 첫 동작의 순번이다.
    var first := 0
    if args.size() >= 4:
        first = int(args[3])
    var poses := POSES.slice(first, first + ROWS)

    var mesh: Mesh = load("res://assets/models/v2/units/baked/%s_lod%d.res"
            % [unit_name, lod])
    var clips: PackedFloat32Array = mesh.get_meta("clips")

    var multimesh := MultiMesh.new()
    multimesh.transform_format = MultiMesh.TRANSFORM_3D
    multimesh.use_custom_data = true
    multimesh.mesh = mesh
    multimesh.instance_count = COLUMNS * poses.size()
    for row in poses.size():
        var start := clips[poses[row] * CrowdSystem.CLIP_FIELDS]
        var count := clips[poses[row] * CrowdSystem.CLIP_FIELDS + 1]
        for column in COLUMNS:
            var index := row * COLUMNS + column
            var frame := start + floorf(count * column / COLUMNS)
            multimesh.set_instance_transform(index, Transform3D(
                    Basis.IDENTITY,
                    Vector3(column * 1.2, 0.0, -row * 2.2)))
            multimesh.set_instance_custom_data(index,
                    Color(frame, frame, 0.0, 0.0))

    var instance := MultiMeshInstance3D.new()
    instance.multimesh = multimesh
    root.add_child(instance)

    var camera := Camera3D.new()
    camera.look_at_from_position(
            Vector3(3.0, 9.0, 8.0), Vector3(3.0, 0.0, -6.0))
    root.add_child(camera)
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-50, -30, 0)
    root.add_child(light)
    var environment := WorldEnvironment.new()
    environment.environment = Environment.new()
    environment.environment.background_mode = Environment.BG_COLOR
    environment.environment.background_color = Color(0.35, 0.38, 0.33)
    environment.environment.ambient_light_color = Color(0.5, 0.5, 0.5)
    environment.environment.ambient_light_source = (
            Environment.AMBIENT_SOURCE_COLOR)
    root.add_child(environment)
    root.size = Vector2i(960, 640)


func _process(_delta: float) -> bool:
    _frames += 1
    if _frames < 5:
        return false
    root.get_texture().get_image().save_png(_out)
    print("saved " + _out)
    return true
