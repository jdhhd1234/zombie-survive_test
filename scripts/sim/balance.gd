class_name Balance
extends RefCounted
## 게임 규칙에 쓰는 수치. 밸런스 조정은 이 파일에서만 한다.
## 병사와 좀비 한 명 한 명의 판단, 좀비 군집 신호 수치는
## native/src/ai/combat_tuning.hpp에 있다.

const DAY_LENGTH: float = 120.0
const SIM_STEP: float = 0.1

const KIND_INFANTRY: int = 0
const KIND_ENGINEER: int = 1
const KIND_ZOMBIE: int = 2
const KIND_CIVILIAN: int = 3
# 특수 좀비. 능력치는 native/src/ai/combat_tuning.hpp의 KIND_TRAITS에 있다.
const KIND_BOOMER: int = 4  # 차량으로 달려가 터진다
const KIND_FLYBAT: int = 5  # 건물을 넘어 날아온다
const KIND_FESTER: int = 6  # 병사보다 빨리 달린다
# 보통 좀비 이만큼마다 하나씩 섞는다
const MUTANT_SHARES: Dictionary = {
    KIND_BOOMER: 130, KIND_FLYBAT: 70, KIND_FESTER: 28,
}

# 무리 번호: 병사는 0부터, 구역 좀비는 100 + 구역, 생존자는 150 + 구역,
# 버림받은 생존자는 180 + 구역, 습격과 되살아난 좀비는 200부터 차례로 쓴다.
const ZOMBIE_GROUP_BASE: int = 10000
const SURVIVOR_GROUP_BASE: int = 150
const ABANDONED_GROUP_BASE: int = 180
const LOOSE_GROUP_BASE: int = 2000

const SOLDIER_SPEED: float = 6.0
const SURVIVOR_SPEED: float = 2.0
const SQUAD_SPACING: float = 1.6
const CROWD_SPACING: float = 2.4

# 사격 실력 = 병과 배율 x 피로 x 숙련도(Veterancy.AIM)
const ENGINEER_SKILL: float = 0.5
const FATIGUE_GAIN: float = 0.01  # 사격 중인 병사의 초당 피로
const FATIGUE_RECOVERY: float = 0.02  # 기지 안에서 쉬는 병사의 초당 회복

const LOD_MIN_PIXELS: Array[float] = [200.0, 90.0, 35.0, 14.0, 0.0]
const LOD_CAPACITIES: Array[int] = [12, 60, 300, 1000, 3000]
