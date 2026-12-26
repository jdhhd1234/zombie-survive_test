class_name JetView
extends Node3D
## 공군을 그린다: 전투기, 떨어지는 폭탄, 미사일과 연기 꼬리, 폭발.

const BANK_TIME: float = 6.0  # 빠져나가며 기울기까지
const BANK: float = 0.5
const BOMB_LENGTHS: Array[float] = [2.2, 3.0, 3.8, 3.0, 3.7]
const BOMB_COLOR := Color(0.24, 0.27, 0.2)
const MISSILE_COLOR := Color(0.82, 0.84, 0.86)
const GLOW := Color(1.0, 0.62, 0.25)
const TRAIL_STEP: float = 0.05
const FLYER_HEIGHT: float = 5.0  # 플라이베트가 나는 높이쯤

signal bombed(at: Vector3, reach: float)

var _force: AirForce
var _gunfire: GunfireView
var _blasts := BlastView.new()
var _planes: Array[Node3D] = []
var _bodies: Dictionary = {}  # Jet.Weapon -> 노드
var _trail: float = 0.0


func setup(
        force: AirForce, gunfire: GunfireView, camera: RtsCamera
) -> void:
    _force = force
    _gunfire = gunfire
    add_child(_blasts)
    _blasts.shook.connect(camera.shake)
    for jet in force.jets:
        var scene: PackedScene = load(
                AssetLibrary.V2_ROOT + jet.model + ".glb")
        var plane: Node3D = scene.instantiate()
        plane.visible = false
        add_child(plane)
        for side: float in [-1.0, 1.0]:
            plane.add_child(_glow(Vector3(
                    0.75 * side * float(jet.loads[0] > 6), 2.0, -7.6)))
        _planes.append(plane)


func refresh(delta: float) -> void:
    _trail -= delta
    var seen: Dictionary = {}
    for i in _force.jets.size():
        var jet := _force.jets[i]
        _pose(jet, _planes[i])
        for weapon in jet.weapons:
            seen[weapon] = true
            _show_weapon(weapon)
        for blast in jet.blasts:
            if blast.size < Munition.RADII[Munition.Kind.MK82]:
                _blasts.explode_small(blast.at + Vector3.UP * FLYER_HEIGHT)
                _gunfire.sound.play(BattleSound.Kind.BLAST, blast.at)
                continue
            _blasts.explode_bomb(blast.at, blast.size)
            _gunfire.sound.play(BattleSound.Kind.BOMB, blast.at)
            bombed.emit(blast.at, blast.size)
        jet.blasts.clear()
    if _trail <= 0.0:
        _trail = TRAIL_STEP
    for weapon: Jet.Weapon in _bodies.keys():
        if not seen.has(weapon):
            _bodies[weapon].queue_free()
            _bodies.erase(weapon)


func _pose(jet: Jet, plane: Node3D) -> void:
    if jet.is_flying() and not plane.visible:
        _gunfire.sound.play(BattleSound.Kind.JET, jet.target)
    plane.visible = jet.is_flying()
    if not plane.visible:
        return
    var bank := 0.0
    if jet.phase == Jet.Phase.LEAVING:
        var gone := (jet.position - jet.target).dot(jet.forward())
        bank = BANK * clampf(gone / (jet.speed * BANK_TIME), 0.0, 1.0)
    plane.transform = Transform3D(Basis(Vector3.UP, jet.heading)
            * Basis(Vector3.BACK, bank), jet.position)


func _show_weapon(weapon: Jet.Weapon) -> void:
    if not _bodies.has(weapon):
        _bodies[weapon] = _make_weapon(weapon.kind)
    var body: Node3D = _bodies[weapon]
    var share := clampf(weapon.time / weapon.span, 0.0, 1.0)
    var at := weapon.from.lerp(weapon.to, share)
    var next := weapon.from.lerp(weapon.to, minf(1.0, share + 0.02))
    if Munition.is_missile(weapon.kind):
        at.y = maxf(at.y, FLYER_HEIGHT)
        if _trail <= 0.0:
            _blasts.smoke_dot(at)
    else:
        # 비행기의 속도로 나아가며 점점 빨리 떨어진다.
        at.y = weapon.from.y * (1.0 - share * share)
        next.y = weapon.from.y * (1.0 - pow(minf(1.0, share + 0.02), 2.0))
    body.position = at
    if at.distance_to(next) > 0.01:
        body.look_at_from_position(at, next, Vector3(0.0, 1.0, 0.01))


## 앞(-Z)을 보는 원통 하나와 꼬리 날개
func _make_weapon(kind: int) -> Node3D:
    var length := BOMB_LENGTHS[kind]
    var color := BOMB_COLOR
    if Munition.is_missile(kind):
        color = MISSILE_COLOR
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    var root := Node3D.new()
    add_child(root)
    var tube := CapsuleMesh.new()
    tube.radius = length * 0.09
    tube.height = length
    tube.radial_segments = 8
    tube.rings = 2
    tube.material = material
    var body := MeshInstance3D.new()
    body.mesh = tube
    body.rotation.x = PI * 0.5
    root.add_child(body)
    for turn in 2:
        var fin := BoxMesh.new()
        fin.size = Vector3(length * 0.42, 0.05, length * 0.2)
        fin.material = material
        var tail := MeshInstance3D.new()
        tail.mesh = fin
        tail.rotation.z = PI * (0.25 + 0.5 * turn)
        tail.position.z = length * 0.42
        root.add_child(tail)
    return root


## 후연기 불꽃
func _glow(at: Vector3) -> MeshInstance3D:
    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.albedo_color = GLOW
    var cone := CylinderMesh.new()
    cone.top_radius = 0.0
    cone.bottom_radius = 0.45
    cone.height = 3.2
    cone.radial_segments = 8
    cone.material = material
    var flame := MeshInstance3D.new()
    flame.mesh = cone
    flame.rotation.x = -PI * 0.5
    flame.position = at + Vector3(0.0, 0.0, -1.4)
    flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    return flame
