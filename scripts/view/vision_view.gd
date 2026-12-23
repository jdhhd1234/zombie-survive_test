class_name VisionView
extends MeshInstance3D
## 아군이 보지 못하는 곳을 어둡게 덮는다. 시야 계산은 C++(CrowdSystem.update_vision)가 한다.

const SHADER_PATH: String = "res://assets/shaders/vision.gdshader"

var _texture: ImageTexture
var _material := ShaderMaterial.new()


func _ready() -> void:
    var size := Vector2i(CrowdSystem.VISION_WIDTH, CrowdSystem.VISION_HEIGHT)
    _texture = ImageTexture.create_from_image(
            Image.create_empty(size.x, size.y, false, Image.FORMAT_R8))
    _material.shader = load(SHADER_PATH)
    _material.render_priority = 100
    _material.set_shader_parameter("vision_tex", _texture)
    _material.set_shader_parameter("origin", Vector2(
            CrowdSystem.MAP_ORIGIN_X, CrowdSystem.MAP_ORIGIN_Z))
    _material.set_shader_parameter("extent", Vector2(
            CrowdSystem.MAP_SIZE_X, CrowdSystem.MAP_SIZE_Z))
    var quad := QuadMesh.new()
    quad.material = _material
    mesh = quad
    cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    # 정점을 셰이더가 화면에 붙이므로 엔진 컬링을 막는다.
    custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)


func refresh(crowd: CrowdSystem) -> void:
    var cells := crowd.get_vision()
    if cells.is_empty():
        return
    _texture.update(Image.create_from_data(
            CrowdSystem.VISION_WIDTH, CrowdSystem.VISION_HEIGHT, false,
            Image.FORMAT_R8, cells))
