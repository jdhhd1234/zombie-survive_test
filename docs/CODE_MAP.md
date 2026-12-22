# 코드 지도

프로젝트의 `.gd`, `.cpp`, `.hpp` 파일이 각각 무엇을 하는지 정리한다. 외부 라이브러리 `native/godot-cpp/`는 빼고 적었다.
`.hpp`와 `.cpp`가 짝인 파일은 한 줄로 묶었다. `.hpp`에 클래스 선언이 있고 `.cpp`에 구현이 있다.

## 전체 흐름

```
GDScript (scripts/)                     C++ GDExtension (native/src/)
main.gd ── 입력, 시간 진행 ──────────▶ CrowdSystem (crowd_system)
  ├ sim/: 자원, 구역, 하루 규칙          ├ CrowdMover: 이동, 길찾기
  ├ ui/: HUD                             ├ SquadCombat (ai/): 병사·좀비 전투
  └ view/: 지형, 카메라, 유닛 그리기 ◀── ├ CrowdCuller + LodSelector: 화면 크기와 LOD
                                         ├ UnitAnimator: 동작과 프레임
                                         └ CrowdBufferWriter: MultiMesh 버퍼
```

GDScript는 게임 규칙(자원, 감염, 사기, 승패)과 화면 구성을 맡는다.
C++는 유닛이 수천 개일 때 무거운 일(이동, 전투, LOD, 애니메이션 버퍼)을 맡는다.

## GDScript: `scripts/`

| 파일 | 역할 |
|------|------|
| `main.gd` | 게임 시작점. 유닛 생성, 시간 진행(0.1초 전투 단계와 하루 끝), 마우스·키 입력(병사 선택, 이동 명령, 배속), 화면 갱신을 연결한다 |

### `scripts/sim/`: 게임 규칙과 상태

| 파일 | 역할 |
|------|------|
| `balance.gd` | 게임 규칙 수치(시작 자원, 속도, 탄약 소모, 감염률, LOD 기준). 밸런스는 여기서만 바꾼다. 전투 수치는 `native/src/ai/combat_tuning.hpp`에 있다 |
| `scenario.gd` | 시작 배치. 기지와 6개 도시 구역(좀비·민간인 수, 시설, 물자), 병사 20명(보병 16, 공병 4)과 시작 위치 |
| `game_state.gd` | 군정부 전체 상태. 자원, 사기, 치안, 감염자, 날짜, 승패, 메시지 신호 |
| `zone.gd` | 도시 구역 하나. 좀비·민간인 수, 통제 여부, 시설 복구율, 수색할 물자 |
| `squad.gd` | 플레이어가 지휘하는 병사 한 명. id가 CrowdSystem의 무리 번호와 같다. 병과, 생존 수, 감염, 피로, 있는 구역 |
| `battle_rules.gd` | 0.1초마다 도는 규칙. 병사 위치 판정, 전투 실행과 결과 반영(탄약 소모, 사상자, 감염), 구역 탈환과 구조, 시설 복구, 물자 수색 |
| `daily_rules.gd` | 하루가 끝날 때 도는 규칙. 식량·연료 소비, 감염자 치료와 변이, 사기와 탈영, 치안과 폭동, 승패 판정 |

### `scripts/ui/`

| 파일 | 역할 |
|------|------|
| `hud.gd` | 화면 UI. 위쪽 자원 표시줄, 왼쪽 병사 목록(누르면 선택), 사건 기록, 선택·구역 정보, 결과 화면 |

### `scripts/view/`: 3D 화면

| 파일 | 역할 |
|------|------|
| `asset_library.gd` | GLB 에셋과 구운 유닛 메시(`assets/models/v2/units/baked/`)를 읽는다. 파일이 없으면 임시 도형을 쓴다 |
| `world_view.gd` | 지면, 도로, 구역 색 표시, 건물·소품을 배치한다. 건물과 소품을 C++ 충돌·길찾기 장애물로 등록한다 |
| `crowd_view.gd` | CrowdSystem이 만든 버퍼를 유닛 종류·LOD별 MultiMesh로 그린다 |
| `squad_markers.gd` | 병사 머리 위 이름표와 선택 표시 고리 |
| `rts_camera.gd` | WASD·방향키 이동과 마우스 휠 확대를 하는 전략 카메라 |

## C++: `native/src/`

| 파일 | 역할 |
|------|------|
| `register_types.cpp/.hpp` | GDExtension 진입점. `CrowdSystem`, `UnitLodSystem`을 Godot에 등록한다 |
| `crowd_system.cpp/.hpp` | GDScript가 부르는 유일한 창구(`CrowdSystem`). 유닛 추가·삭제, 이동 명령, 전투 단계, 렌더 버퍼를 아래 클래스에 나눠 맡긴다 |
| `crowd_data.hpp` | 모든 유닛의 데이터(SoA 배열: 위치, 방향, 종류, 무리, 이동 목표, 경로, 동작)와 무리 데이터(목표, 속도, 간격, 사격 실력) |
| `crowd_mover.cpp/.hpp` | 무리 단위로 유닛을 만들고 지우고, 대열 자리를 정하고, 목표까지 움직인다. 막히면 길찾기를 요청한다. 죽은 유닛을 배열에서 지운다 |
| `nav_data.hpp` | 길찾기 격자, 회전한 직사각형 장애물, 엄폐 지점 자료형 |
| `nav_world.cpp/.hpp` | 건물·소품 충돌(유닛을 밖으로 밀어냄), 격자 길찾기, 직선 통과 검사, 엄폐 지점 계산 |
| `crowd_culler.cpp/.hpp` | 카메라 기준으로 유닛마다 화면상 키(px)를 계산한다. 화면 밖이면 0 |
| `unit_lod.cpp/.hpp` | 화면상 크기와 LOD별 최대 수로 유닛마다 LOD 0~3이나 숨김을 정한다(`LodSelector`) |
| `unit_lod_system.cpp/.hpp` | `LodSelector`를 GDScript에서 따로 쓸 수 있게 연결한 클래스. 지금 GDScript에서는 쓰지 않는다 |
| `unit_animator.cpp/.hpp` | 유닛 상태(이동, 사격, 재장전, 물기)로 동작을 고르고 재생 프레임을 진행한다. 동작 번호 `POSE_*`가 여기 있다 |
| `crowd_buffer_writer.cpp/.hpp` | 종류·LOD별 MultiMesh 인스턴스 버퍼(변환 + 동작 프레임, 인스턴스당 float 16개)를 만든다 |

### `native/src/ai/`: 전투 AI

0.1초마다 `SquadCombat::update`가 감지 → 좀비 → 병사 순서로 실행하고 사망 수를 센다.

| 파일 | 역할 |
|------|------|
| `squad_combat.cpp/.hpp` | 전투 한 단계의 순서를 정하고, 무리별 사망 수와 사격 수를 모은다. 좀비 무리 경보(`alertGroup`) |
| `combat_senses.cpp/.hpp` | 단계 시작 때 살아 있는 병사·좀비를 격자에 담고, 좀비마다 노릴 병사를 정한다(시야 22m, 총소리 45m, 경보 시 80m) |
| `soldier_brain.cpp/.hpp` | 병사 판단. 사거리 안 가장 가까운 좀비를 찾아 멈춰서 쏘고(명중 판정, 데미지), 탄창이 비면 재장전한다. 좀비가 없으면 대열로 돌아간다 |
| `zombie_brain.cpp/.hpp` | 좀비 판단. 노리는 병사를 쫓아 둘레에 나눠 서고 문다. 총에 맞으면 잠깐 느려진다 |
| `spatial_grid.cpp/.hpp` | 8m 격자. 주변 유닛을 빠르게 찾는다 |
| `agent_data.hpp` | 유닛별 전투 상태(체력, 쿨다운, 재장전, 탄창, 비틀거림, 경보, 병사 상태)와 병사 상태 상수 `SOLDIER_*` |
| `agent_store.cpp/.hpp` | 유닛이 추가·삭제될 때 `AgentData` 배열을 함께 늘리고 줄인다 |
| `combat_data.hpp` | 전투 단계 중간값(격자, 병사·좀비 표시, 좀비별 표적)과 결과(사망 수, 사격 수) |
| `combat_tuning.hpp` | 전투 수치 전부(체력, 사거리, 발사 간격, 탄창, 명중률, 좀비 속도와 감지 거리, 물기 데미지) |
| `combat_random.hpp` | 시드를 고정한 난수. 같은 시드면 같은 전투가 나온다 |

## 도구와 테스트

| 파일 | 역할 | 실행 |
|------|------|------|
| `tools/bake_units.gd` | 리그가 있는 유닛 GLB를 MultiMesh용 메시와 본 행렬 텍스처로 굽는다. 에셋을 바꾸면 다시 돌린다 | `godot --headless --path . --script res://tools/bake_units.gd` |
| `tests/test_rules.gd` | 게임 규칙 테스트(생성, 구역 탈환, 사격, 복구, 식량, 승패, 동작, 길찾기) | `godot --headless --path . --script res://tests/test_rules.gd` |
| `tests/scene_shot.gd` | 지정한 카메라 위치의 게임 화면을 PNG로 저장한다 | `godot --path . --script res://tests/scene_shot.gd -- out.png x z distance` |
| `tests/anim_preview.gd` | 구운 유닛 애니메이션을 PNG로 저장한다 | `godot --path . --script res://tests/anim_preview.gd -- infantry out.png 0 8` |

`assets/Improve/`의 `.py` 파일은 Codex가 Blender에서 에셋을 만들 때 쓰는 스크립트라 여기서는 다루지 않는다.
