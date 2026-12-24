class_name PropSite
extends RefCounted
## 부술 수 있는 건물이나 세워 둔 차 하나. WorldView가 만들고 Ruins가 부순다.
## 데이터만 담는다. 번호는 RuinSystem의 자리 번호와 같다.

var model: String  # assets/models 아래 이름
var placement: Transform3D
var is_car: bool = false
# 멀쩡할 때 이 물체를 그리는 MultiMesh와 그 안의 번호
var multimesh: MultiMesh = null
var index: int = -1
# 길찾기에서 치울 장애물. [CrowdSystem, 번호, 부풀린 폭]의 목록
var obstacles: Array = []
# 차에만 쓴다. fuse가 0보다 크면 곧 터진다
var health: float = 0.0
var fuse: float = -1.0


## 물체의 바닥 한가운데
func center(bounds: AABB) -> Vector3:
    var at := placement * bounds.get_center()
    return Vector3(at.x, 0.0, at.z)
