class_name TankView
extends Node3D
## 전차를 그린다: 차체, 포탑, 포신 반동, 바퀴, 선택 표시.
## 전차가 남긴 사격 사건(Tank.shots)을 총구 위치에서 나가는 효과로 바꾼다.

const RECOIL_LENGTH: float = 0.45
const LIGHT_RECOIL: float = 0.35  # 기관포는 주포보다 이만큼만 물러난다
const RECOIL_RETURN: float = 1.4  # 포신이 제자리로 돌아가는 속도(m/s)
const ROCK_ANGLE: float = deg_to_rad(1.6)
const ROCK_TIME: float = 0.5
const WRECK_TIME: float = 45.0  # 부서진 차가 타다가 치워지기까지
const WRECK_SINK: float = 3.0
const RING_COLOR := Color(1.0, 0.85, 0.2)
const ORDER_COLOR := Color(1.0, 0.25, 0.15)

var blasts := BlastView.new()

var _rigs: Array[Rig] = []
var _gunfire: GunfireView


## 전차 한 대의 움직이는 노드. 데이터만 담는다.
class Rig:
    var root: Node3D
    var turret: Node3D
    var gun: Node3D
    var roof_gun: Node3D
    var muzzle: Node3D
    var coax: Node3D
    var roof_muzzle: Node3D
    var left_wheels: Array[Node3D] = []
    var right_wheels: Array[Node3D] = []
    var gun_rest: Vector3
    var recoil: float = 0.0
    var rock: float = 0.0
    var ring: MeshInstance3D
    var order_ring: MeshInstance3D


func _ready() -> void:
    add_child(blasts)


func setup(tanks: Array[Tank], gunfire: GunfireView) -> void:
    _gunfire = gunfire
    for tank in tanks:
        add(tank)


func add(tank: Tank) -> void:
    _rigs.append(_make_rig(tank))


## 부서진 차를 터뜨리고 불탄 잔해를 잠시 남긴다. 잔해는 길을 막지 않는다.
func destroy(id: int) -> void:
    var rig := _rigs[id]
    _rigs.remove_at(id)
    rig.ring.queue_free()
    rig.order_ring.queue_free()
    var at := rig.root.position
    blasts.explode_vehicle(at)
    blasts.burn(at + Vector3.UP * 1.2, WRECK_TIME)
    _gunfire.sound.play(BattleSound.Kind.BLAST, at)
    for part: MeshInstance3D in rig.root.find_children(
            "*", "MeshInstance3D", true, false):
        part.material_override = RuinView.charred(
                part.get_active_material(0))
    if rig.turret != null:
        rig.turret.rotation += Vector3(0.12, 0.7, 0.1)
    var tween := rig.root.create_tween()
    tween.tween_interval(WRECK_TIME)
    tween.tween_property(rig.root, "position:y", -WRECK_SINK, WRECK_SINK)
    tween.tween_callback(rig.root.queue_free)


func refresh(
        tanks: Array[Tank], selection: TankSelection, delta: float
) -> void:
    for i in tanks.size():
        _pose(tanks[i], _rigs[i], delta)
        for shot in tanks[i].shots:
            _show_shot(_rigs[i], shot, tanks[i].spec.clip > 1)
        tanks[i].shots.clear()
        var chosen := selection.has(i)
        _rigs[i].ring.visible = chosen
        _rigs[i].ring.position = tanks[i].position + Vector3.UP * 0.15
        _rigs[i].order_ring.visible = tanks[i].has_fire_order
        _rigs[i].order_ring.position = (
                tanks[i].fire_order + Vector3.UP * 0.15)


func _pose(tank: Tank, rig: Rig, delta: float) -> void:
    rig.recoil = maxf(0.0, rig.recoil - RECOIL_RETURN * delta)
    rig.rock = maxf(0.0, rig.rock - delta / ROCK_TIME)
    # 쏘는 순간 차체가 포 반대쪽으로 눌렸다 돌아온다.
    var aim := tank.heading + tank.turret_yaw
    var side := Vector3(cos(aim), 0.0, -sin(aim))
    var lean := Basis(side, -ROCK_ANGLE * sin(rig.rock * PI))
    rig.root.transform = Transform3D(
            lean * Basis(Vector3.UP, tank.heading), tank.position)
    rig.turret.rotation.y = tank.turret_yaw
    rig.gun.rotation.x = -tank.gun_pitch
    rig.gun.position = rig.gun_rest + Vector3.BACK * -rig.recoil
    rig.roof_gun.rotation.y = tank.roof_yaw
    for wheel in rig.left_wheels:
        wheel.rotation.x = fmod(tank.left_track / tank.spec.wheel_radius, TAU)
    for wheel in rig.right_wheels:
        wheel.rotation.x = fmod(tank.right_track / tank.spec.wheel_radius, TAU)


## light면 주포 자리에 구경이 작은 기관포가 있다.
func _show_shot(rig: Rig, shot: TankShot, light: bool) -> void:
    var chest := shot.at + Vector3.UP * GunfireView.MISS_HEIGHT
    if shot.hit:
        chest = shot.at + Vector3.UP * GunfireView.HIT_HEIGHT
    match shot.kind:
        TankShot.Kind.CANNON:
            var muzzle := rig.muzzle.global_position
            if light:
                muzzle = rig.coax.global_position
                _gunfire.sound.play(BattleSound.Kind.AUTOCANNON, muzzle)
                rig.recoil = RECOIL_LENGTH * LIGHT_RECOIL
            else:
                blasts.muzzle(
                        muzzle, rig.muzzle.global_basis.z.normalized())
                _gunfire.sound.play(BattleSound.Kind.CANNON, muzzle)
                rig.recoil = RECOIL_LENGTH
                rig.rock = 1.0
            _gunfire.add_tracer(
                    muzzle, shot.at + Vector3.UP * 0.3, false)
        TankShot.Kind.COAX:
            _gunfire.add_tracer(rig.coax.global_position, chest, shot.hit)
            _gunfire.sound.play(
                    BattleSound.Kind.MACHINE_GUN, rig.coax.global_position)
        TankShot.Kind.ROOF:
            _gunfire.add_tracer(
                    rig.roof_muzzle.global_position, chest, shot.hit)
            _gunfire.sound.play(BattleSound.Kind.MACHINE_GUN,
                    rig.roof_muzzle.global_position)
        TankShot.Kind.BLAST:
            if light:
                blasts.explode_small(shot.at)
                return
            blasts.explode(shot.at)
            _gunfire.sound.play(BattleSound.Kind.BLAST, shot.at)


func _make_rig(tank: Tank) -> Rig:
    var rig := Rig.new()
    var scene: PackedScene = load(
            AssetLibrary.V2_ROOT + tank.spec.model + ".glb")
    rig.root = scene.instantiate()
    add_child(rig.root)
    rig.turret = rig.root.find_child("Turret")
    rig.gun = rig.root.find_child("Gun")
    rig.roof_gun = rig.root.find_child("RoofGun")
    rig.muzzle = rig.root.find_child("Muzzle")
    rig.coax = rig.root.find_child("Coax")
    rig.roof_muzzle = rig.root.find_child("RoofMuzzle")
    rig.gun_rest = rig.gun.position
    for wheel: Node3D in rig.root.find_children("Wheel_L*"):
        rig.left_wheels.append(wheel)
    for wheel: Node3D in rig.root.find_children("Wheel_R*"):
        rig.right_wheels.append(wheel)
    rig.ring = _make_ring(5.4, RING_COLOR)
    rig.order_ring = _make_ring(tank.spec.blast_radius, ORDER_COLOR)
    return rig


func _make_ring(radius: float, color: Color) -> MeshInstance3D:
    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.albedo_color = color
    var torus := TorusMesh.new()
    torus.inner_radius = radius - 0.2
    torus.outer_radius = radius
    torus.material = material
    var ring := MeshInstance3D.new()
    ring.mesh = torus
    ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    ring.visible = false
    add_child(ring)
    return ring
