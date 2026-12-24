class_name RuinView
extends Node3D
## 부서지는 건물과 터진 차를 그린다. 멀쩡한 건물은 WorldView의 MultiMesh에 있다가
## 처음 맞을 때 폴리곤으로 나눈 메시로 바뀐다. 폴리곤의 움직임은 ruin.gdshader가 한다.

const SHADER: Shader = preload("res://assets/shaders/ruin.gdshader")
const AWAKE_TIME: float = 5.0  # 마지막으로 바뀐 뒤 떨어지는 폴리곤을 움직이는 시간
const REST_CLOCK: float = 1.0e6  # 멈춘 건물의 시계. 떨어진 것은 모두 바닥에 있다
const CHAR_COLOR := Color(0.3, 0.27, 0.25)
const BURN_TIME: float = 25.0
const DUST_SPACING: float = 7.0
const MAX_DUST: int = 14

var _ruins: Ruins
var _library: AssetLibrary
var _blasts: BlastView
var _sound: BattleSound
var _meshes: Dictionary = {}  # 모델 이름 -> 폴리곤으로 나눈 메시
var _rigs: Dictionary = {}  # 자리 번호 -> Rig


## 부서지는 건물 하나의 노드. 데이터만 담는다.
class Rig:
    var materials: Array[ShaderMaterial] = []
    var texture: ImageTexture = null
    var awake: float = AWAKE_TIME


func setup(
        ruins: Ruins, library: AssetLibrary, blasts: BlastView,
        sound: BattleSound
) -> void:
    _ruins = ruins
    _library = library
    _blasts = blasts
    _sound = sound
    ruins.opened.connect(_open)
    ruins.collapsed.connect(_collapse)
    ruins.car_exploded.connect(_burn_car)


func refresh(delta: float) -> void:
    for id in _ruins.core.take_changed():
        _rigs[id].awake = AWAKE_TIME
        _upload(_rigs[id], id)
    var clock := _ruins.core.get_clock()
    for rig: Rig in _rigs.values():
        if rig.awake <= 0.0:
            continue
        rig.awake -= delta
        var shown := clock
        if rig.awake <= 0.0:
            shown = REST_CLOCK
        for material in rig.materials:
            material.set_shader_parameter("clock", shown)


func _open(id: int) -> void:
    var site := _ruins.sites[id]
    _hide_intact(site)
    var rig := Rig.new()
    var source := _library.model_mesh(site.model)
    var instance := MeshInstance3D.new()
    instance.mesh = _broken_mesh(site.model, source)
    instance.transform = site.placement
    # 잔해가 벽 밖으로 흩어져도 화면에서 잘리지 않게 한다.
    instance.custom_aabb = source.get_aabb().grow(8.0)
    for surface in source.get_surface_count():
        var material := ShaderMaterial.new()
        material.shader = SHADER
        var plain := source.surface_get_material(surface) as BaseMaterial3D
        if plain != null:
            material.set_shader_parameter("albedo_tex", plain.albedo_texture)
            material.set_shader_parameter("albedo_color", plain.albedo_color)
        instance.set_surface_override_material(surface, material)
        rig.materials.append(material)
    add_child(instance)
    _rigs[id] = rig
    _upload(rig, id)


func _broken_mesh(model: String, source: Mesh) -> ArrayMesh:
    if _meshes.has(model):
        return _meshes[model]
    var mesh := ArrayMesh.new()
    var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT
            << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
    for surface in source.get_surface_count():
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,
                _ruins.core.get_model_arrays(
                        _ruins.model_id(model), surface), [], {}, flags)
    _meshes[model] = mesh
    return mesh


func _upload(rig: Rig, id: int) -> void:
    var bytes := _ruins.core.get_state(id)
    var width := RuinSystem.RUIN_STATE_WIDTH
    var image := Image.create_from_data(
            width, bytes.size() / (width * 8), false, Image.FORMAT_RGF, bytes)
    if rig.texture != null:
        rig.texture.update(image)
        return
    rig.texture = ImageTexture.create_from_image(image)
    for material in rig.materials:
        material.set_shader_parameter("state_tex", rig.texture)


## 무너지는 동안 건물 둘레에서 먼지가 인다.
func _collapse(id: int) -> void:
    var site := _ruins.sites[id]
    var bounds := _library.model_mesh(site.model).get_aabb()
    var rows := maxi(1, roundi(bounds.size.x / DUST_SPACING))
    var columns := maxi(1, roundi(bounds.size.z / DUST_SPACING))
    var step := maxi(1, ceili(float(rows * columns) / MAX_DUST))
    for i in range(0, rows * columns, step):
        var share := Vector3((i % rows + 0.5) / rows, 0.0,
                (i / rows + 0.5) / columns)
        var at := site.placement * (bounds.position + bounds.size * share)
        _blasts.dust(Vector3(at.x, 1.0, at.z), bounds.size.y)
    _sound.play(BattleSound.Kind.COLLAPSE, site.center(bounds))


func _burn_car(id: int) -> void:
    var site := _ruins.sites[id]
    _hide_intact(site)
    var mesh := _library.model_mesh(site.model)
    var wreck := MeshInstance3D.new()
    wreck.mesh = mesh
    # 터진 차는 주저앉고 조금 틀어진다.
    wreck.transform = site.placement * Transform3D(
            Basis(Vector3.UP, 0.12 * (id % 5 - 2))
            * Basis.from_scale(Vector3(1.0, 0.82, 1.0)), Vector3.ZERO)
    wreck.material_override = charred(mesh.surface_get_material(0))
    add_child(wreck)
    var at := site.center(mesh.get_aabb())
    _blasts.explode_vehicle(at)
    _blasts.burn(at + Vector3.UP * 0.8, BURN_TIME)
    _sound.play(BattleSound.Kind.BLAST, at)


func _hide_intact(site: PropSite) -> void:
    if site.multimesh != null:
        site.multimesh.set_instance_transform(site.index,
                Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))


## 불탄 차의 겉면
static func charred(source: Material) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    var plain := source as BaseMaterial3D
    if plain != null:
        material.albedo_texture = plain.albedo_texture
    material.albedo_color = CHAR_COLOR
    material.roughness = 1.0
    return material
