# ZUnion 전투 AI 기술문서

병사와 좀비의 전투 AI를 설명한다. 게임 기획은 [GAME_INTRODUCE.md](GAME_INTRODUCE.md), 유닛 렌더링은 [TECH_RENDERING.md](TECH_RENDERING.md)에 있다.

AI는 최소 구성으로 줄였다. 이전 설계는 브랜치와 커밋에 남아 있다.
- 분대 작전, 무전 보고, 사기, 엄폐, 조, 치료, 확보 명령 단계(Defilade식 세 층 구조): 브랜치 `backup/full-ai-175792f`, 커밋 `175792f`
- 결속(Cohesion) 설계: `bd20d4f`
- 병사 연결망과 분대 지휘 AI 설계: `4a3d7d7`

## 1. 동작

| 유닛 | 동작 |
|------|------|
| 병사 | 플레이어의 이동 명령이 항상 먼저다. 싸우던 중이어도 바로 움직이고, 가는 동안에는 앞쪽 좀비만 걸으면서 쏜다(명중률 절반). 도착하거나 1.5초 넘게 막히면 명령이 끝난다. 명령이 없을 때는 사거리(70m) 안 가장 가까운 좀비가 있으면 멈춰서 그쪽을 보고 쏜다. 탄창이 비면 재장전한다. 좀비가 없으면 대열 자리로 돌아가 무리 목표로 간다 |
| 좀비 | 가까운 병사를 보거나 총소리를 들으면 쫓아가 둘레에 나눠 서서 문다. 총에 맞으면 잠깐 느려진다. 놓치면 무리 목표로 돌아간다. 습격 무리는 목표 구역으로 계속 행군하고, 구역을 지키는 무리는 그 자리에 선다 |

병사 상태는 `SOLDIER_ADVANCE`, `SOLDIER_FIRE`, `SOLDIER_RELOAD` 셋뿐이다. 탄약이 없으면 2m 안 좀비만 개머리판으로 친다.

자원, 감염, 기지 사기는 GDScript(`scripts/sim/`)가 맡는다. AI는 사망 수와 사격 수만 넘긴다.

## 2. 구조

```
native/src/ai/
├── agent_data.hpp       유닛별 AI 상태(SoA)와 병사 상태 상수
├── agent_store.*        AgentData 추가와 삭제
├── combat_tuning.hpp    모든 전투 수치
├── combat_data.hpp      CombatScratch(단계별 중간값), CombatReport(결과)
├── combat_random.hpp    시드 고정 난수(xorshift)
├── spatial_grid.*       8m 격자 검색
├── combat_senses.*      살아 있는 유닛 격자, 좀비별 노리는 병사
├── soldier_brain.*      병사: 가장 가까운 좀비 사격, 재장전
├── squad_cohesion.*     병사 협력 이동: 대형 유지, 겹침 방지, 속도 맞추기
├── cohesion_data.hpp    협력 이동 판단 결과
├── zombie_brain.*       좀비: 발견, 추격, 물기
└── squad_combat.*       위 단계를 차례로 실행하고 사망 수를 센다
```

## 3. GDScript에서 부르는 함수

| 함수 | 용도 |
|------|------|
| `set_group_target(group, target)` | 이동 명령. 병사는 교전보다 이 명령을 먼저 따른다 |
| `update_combat(delta, has_ammo)` | 전투 한 단계 진행 후 죽은 유닛 삭제 |
| `set_group_skill(group, skill)` | 분대 사격 실력(병과, 피로, 사기 반영) |
| `alert_group(group)` | 좀비 무리 전체를 경보 상태로 |
| `set_combat_seed(seed)` | 난수 시드 |
| `get_combat_deaths(group)`, `get_combat_shots(group)` | 마지막 단계의 사망 수와 사격 수 |
| `get_group_state_count(group, state)` | 무리에서 state(`SOLDIER_*`) 상태인 병사 수 |
| `update_vision(spotters)`, `is_seen(point)` | 아군 시야 계산(병사 80m, 그 밖의 관측자는 x, 반지름, z)과 조회 |
| `get_vision()`, `get_zombie_density()` | 8m 격자의 시야, 그리고 보이는 좀비가 있는 칸의 모서리 x, 수, 모서리 z. 안개와 작전 지도가 쓴다 |

시야는 화면 표시에만 쓴다. 병사와 전차의 표적 선정은 시야 격자를 보지 않는다.
