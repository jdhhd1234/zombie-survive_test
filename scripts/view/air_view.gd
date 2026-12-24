class_name AirView
extends Node3D
## 지원 전력을 그린다: 헬기와 로터, 강습 줄, 곡사포 화염, 포탄 폭발.

const MODELS: Array[String] = [
    "vehicles/attack_heli", "vehicles/transport_heli",
]
const ROTOR_RATE: float = 26.0
const SPIN_UP: float = 0.5  # 로터가 다 돌기까지 초당 비율
const TILT: float = 0.22
const HOWITZER_MUZZLE := Vector3(4.0, 4.0, 0.0)
const PAD_COLOR := Color(0.2, 0.21, 0.22)
const PAD_MARK := Color(0.85, 0.75, 0.35)

var _rigs: Array[Rig] = []
var _gunfire: GunfireView
var _blasts := BlastView.new()
var _next_gun: int = 0


## 헬기 한 대의 노드. 데이터만 담는다.
class Rig:
    var root: Node3D
    var rotor: Node3D
    var tail: Node3D
    var rope: MeshInstance3D
    var spin: float = 0.0
    var tilt: float = 0.0


func _ready() -> void:
    add_child(_blasts)


func setup(support: FireSupport, gunfire: GunfireView) -> void:
    _gunfire = gunfire
    for model in MODELS:
        _rigs.append(_make_rig(model))
    for heli: Helicopter in [support.gunship, support.transport]:
        add_pad(heli.pad)


func refresh(support: FireSupport, delta: float) -> void:
    _pose(support.gunship, _rigs[0], delta)
    _pose(support.transport, _rigs[1], delta)
    for shot in support.gunship.shots:
        _show_shot(support.gunship, shot)
    support.gunship.shots.clear()
    for i in support.fired:
        var gun := Scenario.HOWITZERS[_next_gun % Scenario.HOWITZERS.size()]
        _next_gun += 1
        _blasts.muzzle(gun + HOWITZER_MUZZLE,
                Vector3(0.75, 0.65, 0.0).normalized())
        _gunfire.sound.play(BattleSound.Kind.CANNON, gun)
    support.fired = 0
    for point in support.blasts:
        _blasts.explode(point)
        _gunfire.sound.play(BattleSound.Kind.BLAST, point)
    support.blasts.clear()


func _pose(heli: Helicopter, rig: Rig, delta: float) -> void:
    var goal := 1.0
    if heli.phase == Helicopter.Phase.PARKED:
        goal = 0.0
    rig.spin = move_toward(rig.spin, goal, SPIN_UP * delta)
    rig.rotor.rotate_y(ROTOR_RATE * rig.spin * delta)
    rig.tail.rotate_x(ROTOR_RATE * 1.7 * rig.spin * delta)
    # 빨리 날수록 기수를 숙인다. 옆으로 도는 공격 비행에서는 숙이지 않는다.
    var lean := 0.0
    if heli.manual or heli.phase != Helicopter.Phase.WORKING:
        lean = TILT * heli.speed / Helicopter.SPEED
    rig.tilt = lerpf(rig.tilt, lean, 1.0 - exp(-3.0 * delta))
    rig.root.transform = Transform3D(
            Basis(Vector3.UP, heli.heading) * Basis(Vector3.RIGHT, rig.tilt),
            heli.position)
    rig.rope.visible = (heli.phase == Helicopter.Phase.WORKING
            and heli.mission == Helicopter.Mission.AIRLIFT)


func _show_shot(heli: Helicopter, shot: TankShot) -> void:
    if shot.kind == TankShot.Kind.BLAST:
        _blasts.explode(shot.at)
        _gunfire.sound.play(BattleSound.Kind.BLAST, shot.at)
    else:
        _gunfire.sound.play(BattleSound.Kind.MACHINE_GUN, heli.position)
    var ahead := Vector3(sin(heli.heading), 0.0, cos(heli.heading))
    var start := heli.position + ahead * 6.0 + Vector3.UP
    _gunfire.add_tracer(start, shot.at + Vector3.UP * 0.5, shot.hit)


func _make_rig(model: String) -> Rig:
    var rig := Rig.new()
    var scene: PackedScene = load(AssetLibrary.V2_ROOT + model + ".glb")
    rig.root = scene.instantiate()
    add_child(rig.root)
    rig.rotor = rig.root.find_child("Rotor")
    rig.tail = rig.root.find_child("TailRotor")
    var rope := CylinderMesh.new()
    rope.top_radius = 0.05
    rope.bottom_radius = 0.05
    rope.height = Helicopter.ROPE_HEIGHT
    rope.radial_segments = 4
    rope.material = _flat(Color(0.1, 0.1, 0.08))
    rig.rope = MeshInstance3D.new()
    rig.rope.mesh = rope
    rig.rope.position = Vector3(1.6, -Helicopter.ROPE_HEIGHT * 0.5, 0.0)
    rig.root.add_child(rig.rope)
    return rig


func add_pad(at: Vector3) -> void:
    var pad := CylinderMesh.new()
    pad.top_radius = 9.5
    pad.bottom_radius = 9.5
    pad.height = 0.1
    pad.radial_segments = 8
    pad.material = _flat(PAD_COLOR)
    _add_mesh(pad, at + Vector3.UP * 0.06)
    for part: Array in [
        [Vector3(-2.0, 0.0, 0.0), Vector3(0.8, 0.02, 6.0)],
        [Vector3(2.0, 0.0, 0.0), Vector3(0.8, 0.02, 6.0)],
        [Vector3.ZERO, Vector3(4.0, 0.02, 0.8)],
    ]:
        var bar := BoxMesh.new()
        bar.size = part[1]
        bar.material = _flat(PAD_MARK)
        _add_mesh(bar, at + part[0] + Vector3.UP * 0.13)


func _add_mesh(mesh: Mesh, at: Vector3) -> void:
    var instance := MeshInstance3D.new()
    instance.mesh = mesh
    instance.position = at
    add_child(instance)


func _flat(color: Color) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    return material
