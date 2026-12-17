class_name Balance
extends RefCounted
## 게임 규칙에 쓰는 수치. 밸런스 조정은 이 파일에서만 한다.

const DAY_LENGTH: float = 20.0
const SIM_STEP: float = 0.1

const KIND_INFANTRY: int = 0
const KIND_ENGINEER: int = 1
const KIND_ZOMBIE: int = 2
const KIND_CIVILIAN: int = 3

# 무리 번호: 분대는 0부터, 구역 좀비는 100 + 구역, 구역 민간인은 200 + 구역.
const ZOMBIE_GROUP_BASE: int = 100
const CIVILIAN_GROUP_BASE: int = 200
const BASE_CIVILIAN_GROUP: int = 300

const SOLDIER_SPEED: float = 6.0
const CIVILIAN_SPEED: float = 4.0
const SQUAD_SPACING: float = 1.6
const CROWD_SPACING: float = 2.4

const START_AMMO: float = 6000.0
const START_FUEL: float = 1500.0
const START_FOOD: float = 5000.0
const START_MEDS: float = 120.0
const START_MORALE: float = 70.0
const START_SECURITY: float = 60.0

# 전투. 병사 한 명 한 명의 판단과 결속 수치는 native/src/ai/combat_tuning.hpp에 있다.
# 사격 실력 = 병과 배율 x 피로 x 사기
const ENGINEER_SKILL: float = 0.5
const AMMO_PER_SHOT: float = 0.3  # 처치 1마리에 탄약 약 4
const BITE_CHANCE: float = 0.3  # 좀비에게 쓰러진 병사가 죽지 않고 감염될 확률
const FATIGUE_GAIN: float = 0.01  # 사격 중인 분대의 초당 피로
const FATIGUE_RECOVERY: float = 0.02

# 수색: 통제 구역에 있는 보병 1명이 초당 찾는 물자량
const SCAVENGE_RATE: float = 0.4

# 복구 (초당)
const REPAIR_RATE: float = 0.0015
const REPAIR_FUEL: float = 3.0

# 하루 단위
const FOOD_PER_PERSON: float = 1.0
const GENERATOR_FUEL: float = 120.0
const HOSPITAL_MEDS: float = 40.0
const RESCUE_INFECTED_RATIO: float = 0.05
const RECOVER_CHANCE: float = 0.35
const TURN_CHANCE: float = 0.4
const WATER_TURN_FACTOR: float = 0.5
const MORALE_RECOVERY: float = 3.0
const MORALE_PER_LOSS: float = 0.15
const DESERTION_MORALE: float = 20.0
const DESERTION_RATIO: float = 0.03
const RIOT_SECURITY: float = 25.0
const RIOT_FOOD_LOSS: float = 0.1
const RIOT_FLEE_RATIO: float = 0.03
const SECURITY_FOLLOW: float = 0.35

const LOD_MIN_PIXELS: Array[float] = [200.0, 90.0, 35.0, 14.0, 0.0]
const LOD_CAPACITIES: Array[int] = [12, 60, 300, 1000, 3000]
