class_name Veterancy
extends RefCounted
## 병력 숙련도: 초급, 중급, 상급, 특수병, 정예병.
## 좀비를 잡거나 훈련소에서 쉬거나 건설하면 경험이 쌓이고, 오를수록 잘 맞히고 덜 지친다.

const NAMES: Array[String] = ["초급", "중급", "상급", "특수병", "정예병"]
# 이 등급이 되는 데 필요한 경험. 사살 하나가 1이다
const EXPERIENCE: Array[float] = [0.0, 5.0, 15.0, 35.0, 70.0]
const AIM: Array[float] = [1.0, 1.2, 1.45, 1.75, 2.1]  # 명중률 배율
const FATIGUE: Array[float] = [1.0, 0.9, 0.75, 0.6, 0.45]  # 지치는 속도 배율
const REGULAR: int = 1  # 훈련을 마친 신병의 등급
const VETERAN: int = 2  # 훈련소에서 오를 수 있는 가장 높은 등급
const SPECIAL: int = 3


static func rank_of(experience: float) -> int:
    var rank := 0
    for i in EXPERIENCE.size():
        if experience >= EXPERIENCE[i]:
            rank = i
    return rank
