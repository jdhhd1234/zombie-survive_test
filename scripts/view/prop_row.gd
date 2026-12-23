@tool
class_name PropRow
extends Node3D
## 철망이나 방벽처럼 같은 모델을 한 줄로 늘어놓는 맵 노드.
##
## 이 노드의 +X 방향으로 count개를 놓는다. 값을 바꾸면 에디터에 바로 보인다.
## gaps에 적은 칸(0부터)은 비워서 출입구로 쓴다. 길찾기는 벽에서 조금 떨어져
## 다니므로 철망(4m)은 이웃한 두 칸을 비워야 병사가 지나간다.

@export var model: PackedScene:
    set(value):
        model = value
        _rebuild()
@export_range(1, 200) var count: int = 5:
    set(value):
        count = value
        _rebuild()
@export_range(0.1, 50.0, 0.1, "suffix:m") var spacing: float = 4.0:
    set(value):
        spacing = value
        _rebuild()
@export var gaps: Array[int] = []:
    set(value):
        gaps = value
        _rebuild()

var _pieces: Array[Node] = []


func _ready() -> void:
    _rebuild()


func _rebuild() -> void:
    if not is_node_ready() and not is_inside_tree():
        return
    for piece in _pieces:
        piece.free()
    _pieces.clear()
    if model == null:
        return
    for i in count:
        if i in gaps:
            continue
        var piece := model.instantiate() as Node3D
        piece.position.x = i * spacing
        # owner를 주지 않아 장면 파일에는 저장되지 않는다.
        add_child(piece)
        _pieces.append(piece)
