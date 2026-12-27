class_name AirView
extends Node3D
## 지원 전력을 그린다: 헬기와 로터, 강습 줄, 곡사포 화염, 포탄 폭발.

const ATTACK_MODEL: String = "vehicles/attack_heli"
const TRANSPORT_MODEL: String = "vehicles/transport_heli"
const ROCKET_SIZE := Vector3(0.22, 0.22, 1.8)
const ROCKET_COLOR := Color(1.0, 0.75, 0.4)
const TRAIL_STEP: float = 0.035
const BURST_STEP: int = 3  # 기관포탄 몇 발마다 작은 폭발을 그릴지
const ROTOR_RATE: float = 26.0
const SPIN_UP: float = 0.5  # 로터가 다 돌기까지 초당 비율
const TILT: float = 0.22
const HOWITZER_MUZZLE := Vector3(4.0, 4.0, 0.0)
const PAD_COLOR := Color(0.2, 0.21, 0.22)
const PAD_MARK := Color(0.85, 0.75, 0.35)

var _rigs: Dictionary = {}  # Helicopter -> Rig
var _rockets: Dictionary = {}  # Helicopter.Missile -> 노드
var _trail: float = 0.0
var _rounds: int = 0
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
    for pad in support.pads:
        add_pad(pad)


func refresh(support: FireSupport, delta: float) -> void:
    var flying: Dictionary = {}
    _trail -= delta
    for heli in support.helis():
        if not _rigs.has(heli):
            var model := TRANSPORT_MODEL
            if heli.attack:
                model = ATTACK_MODEL
            _rigs[heli] = _make_rig(model)
        _pose(heli, _rigs[heli], delta)
        for shot in heli.shots:
            _show_shot(heli, shot)
        heli.shots.clear()
        for missile in heli.missiles:
            flying[missile] = true
            _show_rocket(missile)
    if _trail <= 0.0:
        _trail = TRAIL_STEP
    for missile: Helicopter.Missile in _rockets.keys():
        if not flying.has(missile):
            _rockets[missile].queue_free()
            _rockets.erase(missile)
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
    if (heli.manual or heli.phase != Helicopter.Phase.WORKING
            or heli.mission == Helicopter.Mission.PATROL):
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
        return
    _gunfire.sound.play(BattleSound.Kind.AUTOCANNON, heli.position)
    _rounds += 1
    if _rounds % BURST_STEP == 0:
        _blasts.explode_small(shot.at)
    var ahead := Vector3(sin(heli.heading), 0.0, cos(heli.heading))
    var start := heli.position + ahead * 6.0 + Vector3.UP
    _gunfire.add_tracer(start, shot.at + Vector3.UP * 0.5, shot.hit)


## 날아가는 로켓 한 발과 연기 꼬리
func _show_rocket(missile: Helicopter.Missile) -> void:
    if not _rockets.has(missile):
        var box := BoxMesh.new()
        box.size = ROCKET_SIZE
        var glow := _flat(ROCKET_COLOR)
        glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        box.material = glow
        _rockets[missile] = _add_mesh(box, missile.from)
        _rockets[missile].look_at_from_position(
                missile.from, missile.to, Vector3(0.0, 1.0, 0.01))
        _gunfire.sound.play(BattleSound.Kind.CANNON, missile.from)
    var share := clampf(missile.time / missile.span, 0.0, 1.0)
    var at := missile.from.lerp(missile.to, share)
    _rockets[missile].position = at
    if _trail <= 0.0:
        _blasts.smoke_dot(at)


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


func _add_mesh(mesh: Mesh, at: Vector3) -> MeshInstance3D:
    var instance := MeshInstance3D.new()
    instance.mesh = mesh
    instance.position = at
    add_child(instance)
    return instance


func _flat(color: Color) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    return material
