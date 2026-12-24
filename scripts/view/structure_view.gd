class_name StructureView
extends Node3D
## 건설 중이거나 다 지은 시설을 그린다. 공사 중에는 건물이 땅에서 올라온다.

const SLAB_HEIGHT: float = 0.08
const SLAB_COLOR := Color(0.42, 0.42, 0.4)
const SITE_COLOR := Color(0.55, 0.45, 0.24)
const LOWEST: float = 0.04  # 막 시작한 공사장의 건물 높이 비율

var _library: AssetLibrary
var _rigs: Array[Rig] = []


## 시설 하나의 노드. 데이터만 담는다.
class Rig:
    var structure: Structure
    var building: Node3D
    var slab: StandardMaterial3D


func setup(library: AssetLibrary) -> void:
    _library = library


func add(structure: Structure) -> void:
    var rig := Rig.new()
    rig.structure = structure
    rig.slab = StandardMaterial3D.new()
    rig.slab.albedo_color = SITE_COLOR
    var plate := BoxMesh.new()
    var size := Structure.SIZES[structure.kind]
    plate.size = Vector3(size.x, SLAB_HEIGHT, size.y)
    plate.material = rig.slab
    var ground := MeshInstance3D.new()
    ground.mesh = plate
    ground.position = structure.position + Vector3.UP * SLAB_HEIGHT * 0.5
    add_child(ground)
    rig.building = Node3D.new()
    rig.building.position = structure.position
    add_child(rig.building)
    for part: Array in Structure.parts_of(structure.kind):
        var instance := MeshInstance3D.new()
        instance.mesh = _library.model_mesh(part[0])
        instance.transform = part[1]
        rig.building.add_child(instance)
    _rigs.append(rig)


func refresh() -> void:
    for rig in _rigs:
        var progress := clampf(rig.structure.progress, LOWEST, 1.0)
        rig.building.scale.y = progress
        if rig.structure.is_done():
            rig.slab.albedo_color = SLAB_COLOR
