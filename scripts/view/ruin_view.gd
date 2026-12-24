class_name RuinView
extends Node3D
## 부서지는 건물과 터진 차를 그린다. 멀쩡한 건물은 WorldView의 MultiMesh에 있다가
## 처음 맞을 때 부재로 나눈 메시로 바뀐다. C++가 계산한 덩어리의 자리를 텍스처로
## 올리면 ruin.gdshader가 옮긴다.

const SHADER: Shader = preload("res://assets/shaders/ruin.gdshader")
const CHAR_COLOR := Color(0.3, 0.27, 0.25)
const BURN_TIME: float = 25.0
const DUST_SPACING: float = 7.0
const MAX_DUST: int = 14
const IMPACT_FIELDS: int = 4  # RuinSystem.take_impacts의 충격 하나
const IMPACT_MIN: float = 4.0  # 이보다 약한 충격에는 먼지가 없다
const IMPACT_DUST_HEIGHT: float = 9.0
const IMPACT_WAIT: float = 0.12  # 먼지가 너무 많이 겹치지 않게 띄우는 시간
const TEXEL_BYTES: int = 16

var _ruins: Ruins
var _library: AssetLibrary
var _blasts: BlastView
var _sound: BattleSound
var _meshes: Dictionary = {}  # 모델 이름 -> 부재로 나눈 메시
var _rigs: Dictionary = {}  # 자리 번호 -> Rig
var _dust_wait: float = 0.0


## 부서지는 건물 하나의 노드. 데이터만 담는다.
class Rig:
    var materials: Array[ShaderMaterial] = []
    var texture: ImageTexture = null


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
        _upload(_rigs[id], id)
    _dust_wait -= delta
    var impacts := _ruins.core.take_impacts()
    if _dust_wait > 0.0:
        return
    var best := -1
    var strongest := IMPACT_MIN
    for i in range(0, impacts.size(), IMPACT_FIELDS):
        if impacts[i + 3] > strongest:
            strongest = impacts[i + 3]
            best = i
    if best >= 0:
        _dust_wait = IMPACT_WAIT
        _blasts.dust(Vector3(impacts[best], impacts[best + 1] + 0.5,
                impacts[best + 2]), IMPACT_DUST_HEIGHT)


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
    for surface in instance.mesh.get_surface_count():
        var material := ShaderMaterial.new()
        material.shader = SHADER
        var plain: BaseMaterial3D = null
        if surface < source.get_surface_count():
            plain = source.surface_get_material(surface) as BaseMaterial3D
        else:
            material.set_shader_parameter("concrete", true)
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
    # 마지막 표면은 콘크리트 속살이다.
    for surface in source.get_surface_count() + 1:
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,
                _ruins.core.get_model_arrays(
                        _ruins.model_id(model), surface), [], {}, flags)
    _meshes[model] = mesh
    return mesh


func _upload(rig: Rig, id: int) -> void:
    var bytes := _ruins.core.get_state(id)
    var width := RuinSystem.RUIN_STATE_WIDTH
    var image := Image.create_from_data(
            width, bytes.size() / (width * TEXEL_BYTES), false,
            Image.FORMAT_RGBAF, bytes)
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
