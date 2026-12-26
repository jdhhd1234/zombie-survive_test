class_name Munition
extends RefCounted
## 공군이 쓰는 폭탄과 공대공 미사일의 수치표.

enum Kind { MK82, MK83, MK84, AIM9, AIM120 }

const NAMES: Array[String] = ["Mk-82", "Mk-83", "Mk-84", "AIM-9", "AIM-120"]
const DETAILS: Array[String] = [
    "500파운드 범용 폭탄. 여러 발을 줄지어 떨어뜨린다.",
    "1,000파운드 범용 폭탄. 건물과 무리를 함께 부순다.",
    "2,000파운드 범용 폭탄. 한 블록을 날린다.",
    "단거리 공대공 미사일. 찍은 곳 90m 안의 플라이베트를 떨군다.",
    "장거리 공대공 미사일. 찍은 곳 420m 안의 플라이베트를 떨군다.",
]
const RADII: Array[float] = [17.0, 26.0, 42.0, 90.0, 420.0]
const DAMAGES: Array[float] = [750.0, 1400.0, 2800.0, 600.0, 600.0]
const SPACINGS: Array[float] = [18.0, 28.0, 50.0, 0.0, 0.0]  # 이어 떨어지는 간격
const SHELL_COSTS: Array[int] = [1, 2, 3, 1, 1]  # 한 발에 드는 포탄 물자


static func is_missile(kind: int) -> bool:
    return kind == Kind.AIM9 or kind == Kind.AIM120
