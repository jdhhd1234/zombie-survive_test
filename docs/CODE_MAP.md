# 코드 지도

프로젝트의 `.gd`, `.cpp`, `.hpp` 파일이 각각 무엇을 하는지 정리한다. 외부 라이브러리 `native/godot-cpp/`는 빼고 적었다.
`.hpp`와 `.cpp`가 짝인 파일은 한 줄로 묶었다. `.hpp`에 클래스 선언이 있고 `.cpp`에 구현이 있다.

## 전체 흐름

```
GDScript (scripts/)                     C++ GDExtension (native/src/)
main.gd ── 입력, 시간 진행 ──────────▶ CrowdSystem (crowd_system)
  ├ sim/: 물자, 구역, 습격, 지원          ├ CrowdMover: 이동 (길은 FlowFields와 NavWorld)
  ├ ui/: HUD                             ├ BodyCollider: 겹침 풀기, 벽·차량 충돌
  └ view/: 지형, 카메라, 유닛 그리기 ◀── ├ SquadCombat (ai/): 병사·좀비 전투
  │                                      ├ VisionMap: 아군 시야
  │                                      ├ CrowdCuller + LodSelector: 화면 크기와 LOD
  │                                      ├ UnitAnimator: 동작과 프레임
  │                                      └ CrowdBufferWriter: MultiMesh 버퍼
  ├ map/: 구역과 도시 생성 규칙 ───────▶ MapGenerator (map/): 도로, 건물, 식생 연산
  └ sim/ruins.gd: 건물 파괴 규칙 ──────▶ RuinSystem (ruin/): 부재와 붕괴 계산
```

GDScript는 게임 규칙(물자, 구역, 습격, 지원, 승패)과 화면 구성을 맡는다.
C++는 유닛이 수천 개일 때 무거운 일(이동, 전투, LOD, 애니메이션 버퍼)을 맡는다.

## GDScript: `scripts/`

| 파일 | 역할 |
|------|------|
| `main.gd` | 게임 시작점. 유닛 생성, 시간 진행(0.1초 전투 단계), 입력(선택, 이동, 지원 조준, 직접 조종), 시야 갱신, 화면 갱신을 연결한다 |

### `scripts/sim/`: 게임 규칙과 상태

| 파일 | 역할 |
|------|------|
| `balance.gd` | 게임 규칙 수치와 무리 번호 규칙. 전투 수치는 `native/src/ai/combat_tuning.hpp`에 있다 |
| `scenario.gd` | 시작 배치. 작전 지역 크기, 분대와 예비대, 전차, 헬기장, 곡사포 위치. `plan_map`과 `fill_map`이 `CityMap`을 부른다 |
| `tank_spec.gd` | 차량 기종별 수치(속도, 장전, 폭발 반경, 내구도, 좌석, 실은 탄, 시체 저항). M1A2, 스트라이커, 브래들리, 포크레인, 공병차량 |
| `magazine.gd` | 차량과 헬기에 실은 탄. 기지나 FOB에서만 물자의 탄약으로 채운다 |
| `campaign.gd` | 점령한 지역과 살아남은 병사의 경험. `user://campaign.cfg`에 저장한다 |
| `air_force.gd`, `jet.gd`, `munition.gd` | 공군의 출격 규칙, 전투기 한 대의 비행과 투하, 폭탄과 미사일 수치표 |
| `tank.gd` | 전차 한 대의 주행, 포탑·옥상 기총 조준, 주포·동축·옥상 기총 사격, 좀비 깔아뭉개기 |
| `machine_gun.gd` | 전차 기관총 하나의 점사와 명중 판정 |
| `tank_force.gd` | 전차들의 이동 명령, 전차 폭에 맞춘 길찾기 지도, 서로 비키기, 받은 피해와 정비 |
| `transport.gd` | 장갑차의 병력 수송: 탑승, 하차, 부서진 차에서 탈출. 탄 병사는 `Squad.carrier`가 차를 가리킨다 |
| `ruins.gd`, `prop_site.gd` | 폭발이 건물과 세워 둔 차를 부수는 규칙. 부재 계산은 C++ `RuinSystem`이 한다. 잔해가 멎으면 남은 벽, 기둥, 높은 잔해로 병사와 전차의 길찾기 장애물을 바꾼다 |
| `tank_shot.gd` | 전차 사격 사건(표현 쪽에 넘기는 데이터) |
| `game_state.gd` | 작전 전체 상태. 물자, 날짜, 사살·전사·구조·희생 수, 승패와 패배 이유, 메시지와 경보 신호 |
| `supply.gd` | 소총탄, 포탄, 연료, 자재와 20초마다 들어오는 보급 |
| `structure.gd` | 시설 다섯 종의 비용, 공사량, 크기, 모델 조립표와 시설 하나의 상태 |
| `construction.gd` | 건설 자리 검사, 착공, 공병과 포크레인의 공사 진행, 완공한 FOB의 휴식 |
| `production.gd` | 전차공장의 전차·포크레인 생산, 훈련소의 병력 보충과 훈련 |
| `shelter_rules.gd` | 생존자가 대피소로 걸어가 들어가는 규칙. 정원 100명을 넘으면 버림받는다 |
| `veterancy.gd` | 숙련도 다섯 단계의 이름, 필요한 경험, 명중과 피로 보정 |
| `horde_force.gd`, `raid.gd` | 습격 예고와 출발, 구역 함락, 전사자가 좀비로 일어나는 규칙 |
| `fire_support.gd` | 포격, 공격 헬기, 공중 강습, 생존자 구조의 비용·재정비·실행. 헬기 목록과 착륙장 배정 |
| `helicopter.gd` | 헬기 한 대의 비행과 임무(선회 사격, 이동하며 스스로 싸우기, 병력 하강, 생존자 탑승), 날아가는 로켓, 직접 조종 |
| `zone.gd` | 도시 구역 하나. 좀비 수와 마지막으로 관측한 수, 생존자, 보급량, 함락 진행, 착륙지 |
| `squad.gd` | 병사 한 명. id가 CrowdSystem의 무리 번호와 같다. 병과, 소속 분대, 투입 여부, 피로 |
| `battle_rules.gd` | 0.1초마다 도는 규칙. 전투 실행과 결과 반영(탄약, 사상자), 구역 탈환, 승패 판정 |

### `scripts/map/`: 절차적 맵 생성의 규칙과 순서

수치, 모델, 순서, 거리 소품은 여기서 정하고, 무거운 연산만 `native/src/map/`에 맡긴다. 수치의 근거는 텍사스주 Killeen의 도로 통계와 중부 텍사스 식생 자료다.

| 파일 | 내용 |
|------|------|
| `region.gd` | 점령할 지역 네 곳의 이름, 인구와 좀비 수, 여는 조건, 보상 |
| `survey.gd` | 실측 지도(`assets/maps/*.json`)를 읽어 실제 도로, 철도, 강, 토지 이용을 생성기에 넣고, 실제 건물 자리에 크기가 비슷한 모델을 세운다 |
| `region_look.gd` | 지역마다 다른 모습: 구역의 실제 지명과 자리, 길가의 건물, 식생, 땅 색 |
| `outpost.gd` | 도시 동쪽 끝의 군사 구역(포트 카바조스, 켈리 필드 비행장)의 대표 건물, 버려진 장비, 울타리 |
| `texas_rules.gd` | 실측 통계, 용도별 블록 크기·건물·나무 비율, 모델 표. 바꿔도 다시 빌드하지 않는다 |
| `zone_rules.gd` | 작전 구역의 수, 좀비·생존자 총수, 구역 종류표(용도, 대표 건물, 밀도, 보급). 바꿔도 다시 빌드하지 않는다 |
| `zone_planner.gd`, `zone_plan.gd` | 씨앗 번호로 철도와 구역 자리, 종류, 이름, 좀비·생존자 수, 보급을 정한다. 길이 제대로 나지 않는 배치는 다시 뽑는다 |
| `city_map.gd` | 생성 순서. 개울의 자리와 구역 한가운데 건물, 용도별 건물 고르기, 진입로 |
| `street_dresser.gd` | 차선, 침목, 가로등, 신호등, 버려진 차, 잔해, 떠돌이 좀비 자리 |

### `scripts/ui/`

| 파일 | 역할 |
|------|------|
| `campaign_screen.gd`, `texas_map.gd` | 게임의 첫 화면. 텍사스 지도에서 점령할 지역을 고른다(`scenes/campaign.tscn`, `campaign_map.gdshader`) |
| `hud.gd` | 화면 UI 배치. 위 물자·속도, 경보, 도움말, 사건 기록, 결과 화면 |
| `troop_panel.gd`, `tank_panel.gd`, `heli_panel.gd` | 화면 아래 병력, 차량, 헬기 상태창. 칸 하나는 `unit_card.gd`가 그린다 |
| `battle_panel.gd`, `zone_card.gd` | 오른쪽 전황과, 구역을 누르면 뜨는 카드 |
| `command_panel.gd` | 오른쪽 명령 창의 탭: 지원(`support_bar.gd`), 공군(`air_panel.gd`), 건설·생산(`build_panel.gd`) |
| `build_order.gd` | 지을 시설을 고르고 자리를 찍기 전까지의 상태 |
| `unit_selection.gd` | 병사 선택(클릭, 드래그 박스, Shift 추가)과 여러 명을 옮길 때의 대형 자리 |
| `hud_style.gd`, `hud_panel.gd`, `hud_icon.gd`, `resource_chip.gd` | UI 색과 글자, 꺾쇠를 두른 창, 코드로 그린 그림 문자, 물자 칸 |
| `ops_map.gd` | 전장 위에 겹치는 작전 지도: 구역 이름, 부대표, 관측된 좀비 분포, 습격 화살표, 조준원. 축소할수록 진해진다 |
| `heli_selection.gd` | 고른 공격 헬기. 화면에서 누른 자리로 찾는다 |
| `direct_control.gd` | 전차(Tab)와 공격 헬기(G)를 직접 모는 입력 |
| `tank_selection.gd` | 전차 선택 |

### `scripts/view/`: 3D 화면

| 파일 | 역할 |
|------|------|
| `asset_library.gd` | GLB 에셋과 구운 유닛 메시(`assets/models/v2/units/baked/`)를 읽는다. 파일이 없으면 임시 도형을 쓴다 |
| `world_view.gd` | 구역 테두리를 그리고, `main.tscn`의 `World/Map`(기지), 코드(`_place_from_code`), 맵 생성기의 배치를 모아 건물·소품·나무를 그린다. 모델의 실제 크기로 C++ 충돌·길찾기 장애물에 등록한다 |
| `tank_view.gd` | 전차 노드를 움직인다: 포탑, 포신 반동, 바퀴, 선택 고리. 사격 사건을 효과로 바꾼다 |
| `gunfire_view.gd` | 사격 기록을 총구 화염, 날아가는 탄, 피격 효과로 그린다 |
| `horde_view.gd` | 좀비가 울부짖은 자리에 붉은 파동을 그린다 |
| `blast_view.gd` | 포구 화염, 포탄·차량·부머 폭발, 충격파, 불과 연기, 먼지 입자 |
| `ruin_view.gd` | 맞은 건물을 부재로 나눈 메시로 바꿔 그리고(`ruin.gdshader`), 덩어리가 부딪힌 자리에 먼지를 낸다. 터진 차는 불탄 모습으로 바꾼다 |
| `blood_view.gd` | 사망 사건마다 픽셀 핏방울을 튀기고 땅에 핏자국을 남긴다(`blood_pixels.gdshader`) |
| `corpse_view.gd` | 죽은 자리에 시체를 쌓는다. 최대 1,200구. 유닛에 부딪힌 시체만 C++ `CorpseSystem`의 래그돌로 바꿔 그린다 |
| `jet_view.gd` | 전투기, 떨어지는 폭탄, 미사일과 폭발 |
| `structure_view.gd` | 공사 중인 시설과 완공한 시설을 그린다 |
| `battle_sound.gd` | 총, 기관총, 포, 폭발 소리. 동시에 나는 수를 제한한다. 출처는 `assets/sounds/SOURCES.md` |
| `air_view.gd` | 헬기 모델과 로터, 헬기장, 곡사포 화염, 포격 폭발 |
| `terrain_view.gd` | 맵 생성기가 정한 땅(`ground.gdshader`), 도로와 철도의 메시(`paving.gdshader`), 차선과 침목을 그린다 |
| `vision_view.gd` | 아군 시야 밖을 어둡게 덮는다(`assets/shaders/vision.gdshader`). 픽셀화는 `pixel_grade.gdshader` |
| `crowd_view.gd` | CrowdSystem이 만든 버퍼를 유닛 종류·LOD별 MultiMesh로 그린다. 셰이더는 `unit_near.gdshader`, `unit_far.gdshader`이다 |
| `prop_row.gd` | 철망이나 방벽을 한 줄로 늘어놓는 에디터용 맵 노드(`PropRow`) |
| `squad_markers.gd` | 선택한 병사 발밑의 고리 |
| `rts_camera.gd` | WASD·방향키 이동과 마우스 휠 확대를 하는 전략 카메라 |

## C++: `native/src/`

| 파일 | 역할 |
|------|------|
| `register_types.cpp/.hpp` | GDExtension 진입점. `CrowdSystem`, `MapGenerator`, `RuinSystem`, `UnitLodSystem`을 Godot에 등록한다 |
| `crowd_system.cpp/.hpp` | GDScript가 유닛을 다루는 유일한 창구(`CrowdSystem`). 유닛 추가·삭제, 이동 명령, 전투 단계, 렌더 버퍼를 아래 클래스에 나눠 맡긴다 |
| `crowd_data.hpp` | 모든 유닛의 데이터(SoA 배열: 위치, 방향, 종류, 무리, 이동 목표, 경로, 동작, 충돌 검사에 깨어 있을 시간 `unsettled`)와 무리 데이터(목표, 속도, 간격, 사격 실력) |
| `crowd_mover.cpp/.hpp` | 무리 단위로 유닛을 만들고 지우고, 대열 자리를 정하고, 목표까지 움직인다. 막히면 좀비는 흐름장(`steerByFlow`), 병사와 생존자는 A*(`steer`)로 길을 찾는다. 플라이베트는 지붕 위로 난다(`fly`). 죽은 유닛을 배열에서 지운다 |
| `profile_data.hpp`, `profiler.cpp/.hpp` | 개발용 시간 측정기. 평소에는 꺼져 있고 `CrowdSystem.set_profiling`으로 켜서 `take_profile`로 읽는다. 구간을 더하려면 `PROFILE_*`와 `PROFILE_NAMES`에 한 줄, `tools/perf_scene.gd`의 `PARTS`와 `tools/perf.py`의 `ROWS`에 한 줄씩 넣는다 |
| `map_area.hpp` | C++ 격자들이 덮는 작전 지역의 크기 |
| `nav_data.hpp` | 길찾기 격자, 회전한 직사각형 장애물, 엄폐 지점 자료형 |
| `flow_data.hpp`, `flow_fields.cpp/.hpp` | 좀비용 흐름장. 가까운 목적지로 가는 좀비들이 길 계산 한 번을 나눠 쓴다. 필요한 칸까지만 퍼뜨리고, 장애물이 바뀌면 버린다. 목적지에서 256m보다 멀거나 목적지 바로 앞이면 `nav_world`의 A*를 쓴다 |
| `nav_world.cpp/.hpp` | 건물·소품 충돌(유닛을 밖으로 밀어냄), 격자 길찾기, 직선 통과 검사, 엄폐 지점 계산 |
| `body_collider.cpp/.hpp` | 유닛끼리, 유닛과 전차·착륙한 헬기가 겹치지 않게 밀어내고, 큰 물체를 돌아가게 한다. 마지막은 항상 벽이 이긴다. 움직였거나 밀린 지 5초(`WAKE_TIME`)가 안 된 유닛만 검사한다. 자세한 내용은 [PERF_ACTIVE_UNITS.md](PERF_ACTIVE_UNITS.md) |
| `vision_map.cpp/.hpp` | 8m 격자의 아군 시야와 보이는 좀비 분포. 시야 밖 좀비는 그리지 않는다 |
| `crowd_culler.cpp/.hpp` | 카메라 기준으로 유닛마다 화면상 키(px)를 계산한다. 화면 밖이면 0 |
| `unit_lod.cpp/.hpp` | 화면상 크기와 LOD별 최대 수로 유닛마다 LOD 0~3이나 숨김을 정한다(`LodSelector`) |
| `unit_lod_system.cpp/.hpp` | `LodSelector`를 GDScript에서 따로 쓸 수 있게 연결한 클래스. 지금 GDScript에서는 쓰지 않는다 |
| `unit_animator.cpp/.hpp` | 유닛 상태(이동, 사격, 재장전, 물기)로 동작을 고르고 재생 프레임을 진행한다. 동작 번호 `POSE_*`가 여기 있다 |
| `crowd_buffer_writer.cpp/.hpp` | 종류·LOD별 MultiMesh 인스턴스 버퍼(변환 + 동작 프레임, 인스턴스당 float 16개)를 만든다 |

### `native/src/ai/`: 전투 AI

0.1초마다 `SquadCombat::update`가 감지 → 군집 신호 → 좀비 → 병사 → 폭발 → 총소리 듣기 순서로 실행하고 사망 수를 센다.

| 파일 | 역할 |
|------|------|
| `squad_combat.cpp/.hpp` | 전투 한 단계의 순서를 정하고, 무리별 사망 수, 사살 수, 사격 수와 사망 위치를 모은다. 전차처럼 무리 밖의 무기가 준 피해(`addStrike`)도 여기서 적용한다 |
| `vehicle_senses.cpp/.hpp` | 좀비가 노릴 차량을 고른다. 보통 좀비는 사람이 안 보일 때만, 부머는 차량을 먼저 노린다 |
| `combat_senses.cpp/.hpp` | 단계 시작 때 살아 있는 병사·좀비를 격자에 담고, 좀비마다 노릴 병사나 생존자를 정한다(시야 22m, 이미 경보가 걸린 좀비는 40m) |
| `horde_signals.cpp/.hpp` | 좀비 군집 신호. 총소리(80m)를 듣고 위치를 짐작하고, 울부짖어 45m 안의 동료에게 세 번까지 건너 전한다 |
| `soldier_brain.cpp/.hpp` | 병사 판단. 이동 명령을 받으면 도착할 때까지 걸으면서 쏜다. 명령이 없으면 사거리 안 가장 가까운 좀비를 찾아 멈춰서 쏘고(명중 판정, 데미지), 탄창이 비면 재장전한다. 좀비가 없으면 대열로 돌아간다 |
| `squad_cohesion.cpp/.hpp`, `cohesion_data.hpp` | 병사 협력 이동 판단. 전투 단계가 아니라 이동(`CrowdSystem::update`)마다 돈다. 목표가 가까운 병사를 한 팀으로 보고 대형 자리, 비켜날 방향, 속도 조절을 정하면 `CrowdMover`가 따른다 |
| `zombie_brain.cpp/.hpp` | 좀비 판단. 보이는 병사는 쫓아가 물고, 안 보이면 군집 신호로 받은 위치를 여러 방향에서 둘러싼다. 총에 맞으면 잠깐 느려진다. 부머는 표적에 붙으면 터진다. 종류별 능력치는 `combat_tuning.hpp`의 `KIND_TRAITS` |
| `air_gunner.cpp/.hpp` | 스스로 싸우는 공격 헬기의 표적: 가장 가까운 좀비와 가장 빽빽한 곳 |
| `spatial_grid.cpp/.hpp` | 격자 칸을 정해진 수의 묶음에 담아 맵이 넓어도 비용이 유닛 수에만 비례한다. 주변 유닛을 빠르게 찾는다 |
| `agent_data.hpp` | 유닛별 전투 상태(체력, 쿨다운, 재장전, 탄창, 비틀거림, 경보, 병사 상태)와 병사 상태 상수 `SOLDIER_*` |
| `agent_store.cpp/.hpp` | 유닛이 추가·삭제될 때 `AgentData` 배열을 함께 늘리고 줄인다 |
| `combat_data.hpp` | 전투 단계 중간값(격자, 병사·좀비 표시, 좀비별 표적)과 결과(사망 수, 사살 수, 사격 수, 사망 사건) |
| `combat_tuning.hpp` | 전투 수치 전부(체력, 사거리, 발사 간격, 탄창, 명중률, 좀비 속도와 감지 거리, 물기 데미지) |
| `combat_random.hpp` | 시드를 고정한 난수. 같은 시드면 같은 전투가 나온다 |

### `native/src/corpse/`: 시체와 초소형 래그돌

| 파일 | 역할 |
|------|------|
| `corpse_system` | GDScript가 부르는 창구. 시체의 자리, 부딪힌 시체 깨우기, 차 앞뒤에 쌓인 수, 본 행렬 텍스처 |
| `ragdoll_solver` | 질점 8개짜리 래그돌의 베를레 적분, 막대 구속, 차체에 밀리기, 본 행렬 |
| `corpse_data.hpp` | 자료형과 수치(`DOLL_*`, `PUSH_*`, `LOAD_*`) |

래그돌은 유닛에 부딪힌 시체만 되고 0.6초 멎으면 잠든다. 자리(보통 좀비 72구)가 모자라면 가장 오래 잠든 것을 보통 시체로 되돌린다.

### `native/src/ruin/`: 건물 붕괴

| 파일 | 역할 |
|------|------|
| `ruin_system` | GDScript가 부르는 창구. 부술 수 있는 자리, 폭발, 덩어리 상태 텍스처, 충격 목록 |
| `ruin_framer` | 건물 겉모습에서 층과 칸을 읽어 기둥, 보, 슬래브, 벽체, 지붕을 세운다 |
| `ruin_mesher` | 겉면을 벽체와 지붕 덩어리로 자르고 부서지면 드러날 콘크리트 속살을 만든다. 같은 모델은 한 번만 나눈다 |
| `ruin_solver` | 부재마다 둔 내구도 변수를 폭발과 피로로 줄인다. 하중은 위에서 아래로 흐르고, 기둥이 끊기면 보를 타고 이웃 기둥으로 옮겨 가 피로를 쌓는다. 받침을 잃은 부재는 떨어진다 |
| `ruin_debris` | 덩어리의 낙하, 아래 슬래브에 주는 충격, 잔해 더미, 한쪽만 걸려 기운 슬래브 |
| `ruin_ground` | 1층에서 길을 막는 남은 벽, 기둥, 잔해 상자 |
| `ruin_data.hpp` | 자료형과 붕괴 수치(`RUIN_*`) |

포탄, 로켓, 포격, 부머, 차량 폭발은 모두 `CrowdSystem.add_strike` 하나로 들어가고, 반지름이 4m 이상이면 `get_blast_events`로 나와 `Ruins`가 건물과 차에 적용한다. 새 무기도 `add_strike`만 부르면 건물을 부순다.

### 특수 좀비 더하기

1. `crowd_data.hpp`의 `UNIT_KIND_*`, `UNIT_KIND_COUNT`, `KIND_IS_ZOMBIE`와 `combat_tuning.hpp`의 `KIND_TRAITS`에 한 줄씩 넣는다.
2. `balance.gd`의 `KIND_*`, `MUTANT_SHARES`와 `asset_library.gd`의 `UNIT_NAMES`, `UNIT_COLORS`에 같은 순서로 넣는다.
3. `assets/models/v2/units/<이름>_lod0~3.glb`를 만들고 `bake_units.gd`의 `POSE_CLIPS`, `MOVE_SPEEDS`에 넣은 뒤 `-- <이름>`으로 굽는다.

## 도구와 테스트

| 파일 | 역할 | 실행 |
|------|------|------|
| `tools/bake_units.gd` | 리그가 있는 유닛 GLB를 MultiMesh용 메시와 본 행렬 텍스처로 굽는다. 에셋을 바꾸면 다시 돌린다 | `godot --headless --path . --script res://tools/bake_units.gd` |
| `tools/perf.py`, `tools/perf_scene.gd` | 성능 측정. C++을 고치기 전과 후의 빌드를 번갈아 돌려 구간별 시간을 표로 비교하고, 좀비 위치가 그대로인지 확인한다 | 고치기 전 `python tools/perf.py save`, 고치고 빌드한 뒤 `python tools/perf.py` |
| `tests/test_rules.gd` | 게임 규칙 테스트(생성, 구역 탈환, 사격, 승패, 길찾기, 큰 무리의 우회, 충돌, 시야, 습격, 보급, 구역 생성, 지원, 구조, 직접 조종, 건설, 생산, 대피소, 숙련도, 시체, 특수 좀비, 수송, 건물 붕괴, 차량 폭발). 뒤에 `-- 0 4`를 붙이면 넷으로 나눈 첫 조각만 돌린다 | `godot --headless --path . --script res://tests/test_rules.gd` |
| `tests/scene_shot.gd` | 지정한 카메라 위치의 게임 화면을 PNG로 저장한다 | `godot --path . --script res://tests/scene_shot.gd -- out.png x z distance` |
| `tests/anim_preview.gd` | 구운 유닛 애니메이션을 PNG로 저장한다 | `godot --path . --script res://tests/anim_preview.gd -- infantry out.png 0 8` |

`assets/Improve/`의 `.py` 파일은 Codex가 Blender에서 에셋을 만들 때 쓰는 스크립트라 여기서는 다루지 않는다.

## `native/src/map/`: 절차적 맵 생성의 무거운 연산

`map_generator`가 GDScript(`scripts/map/`)에 아래 연산을 하나씩 내준다. 모델 이름과 수치는 모르고 번호와 규칙만 받는다.

| 파일 | 내용 |
|------|------|
| `map_data.hpp` | 자료형과 용도(`USE_*`), 길 등급(`ROAD_*`), 식생 서식지(`HABITAT_*`) 번호 |
| `street_planner` | 큰길부터 동네길까지 도시를 블록으로 나누고 구역 자리를 떼어 낸다 |
| `map_warp` | 바둑판 길을 휘어 놓는다. 구역과 시내, 큰길은 곧게 둔다 |
| `ground_map` | 콘크리트·흙·무성함을 칠한 땅 그림 |
| `building_planner` | 블록의 변과 안쪽에 건물을 겹치지 않게 채운다 |
| `vegetation_planner` | 숲 무늬를 따라 나무, 덤불, 풀을 뿌린다 |
| `water_map` | 강과 못의 안쪽 판정, 다리 밑을 뺀 물을 막는 상자 |
| `map_grid`, `map_placer`, `map_random` | 겹침 검사, 놓기, 플랫폼과 상관없이 같은 난수와 잡음 |

## 좀비 수와 생성 바꾸기

모두 GDScript 수치라 다시 빌드하지 않는다.

| 무리 | 수를 정하는 곳 | 만드는 곳 |
|------|------|------|
| 구역 좀비 | `map/region.gd`의 `people`(인구), `map/zone_rules.gd`의 `ZOMBIES_PER_ROOT`·`MAX_ZOMBIES`(총수), `NEAR_DENSITY`·`FAR_DENSITY`(거리), `KINDS`의 `zombies`(종류) | `ZonePlanner.create_zones`가 나누고 `main.gd`의 `spawn_units`가 배치한다 |
| 거리의 떠돌이 | `map/street_dresser.gd`의 `STRAY_GROUPS`, `STRAY_MIN`, `STRAY_MAX` | `HordeForce.scatter` |
| 습격 | `sim/horde_force.gd`의 `RAID_*` | `HordeForce.launch` |
| 되살아난 전사자 | 물려 죽은 병사와 생존자 수 | `HordeForce.infect` |
| 특수 좀비 | `sim/balance.gd`의 `MUTANT_SHARES`. 보통 좀비 몇 마리마다 하나인지라 작을수록 많다 | `HordeForce.mutate`. 기존 좀비를 바꾸므로 총수는 그대로다 |

지역의 총수는 `Region.zombie_count()`가 인구의 제곱근 x 42로 정하고 50,000에서 막는다. 앨파인 3,300, 웨이코 15,600, 킬린-템플 20,400, 켈리 필드(샌안토니오) 50,000마리다. 인구는 2020년 미국 인구조사 값이다. 떠돌이와 습격은 이 수에 들어가지 않는다. C++에서는 모두 `CrowdMover::addUnits`로 모인다. 구역 크기와 좀비 간격(`CROWD_SPACING`)은 그대로라 총수를 크게 늘리면 구역 밖까지 퍼진다.

## 실측 지도

네 지역은 실제 장소를 1:1로 옮긴 지도를 쓴다(비행장만 0.235배). `tools/survey_city.py`가 OpenStreetMap 자료를 `assets/maps/<지역>.json`으로 바꾼다.

| 지역 | 가운데(위도, 경도) | 특징 |
|------|--------------------|------|
| 앨파인 | 30.3599, -103.6577 (17도 돌림) | 철도가 지나는 작은 산악 마을. 둘레의 산은 `hills.gdshader`가 만든다 |
| 웨이코 | 31.5588, -97.1270 | 45도로 기운 옛 시내, 브래저스강과 다리, 35번 고속도로 |
| 킬린 | 31.1185, -97.7295 (180도 돌림) | 기운 격자, 동서로 지나는 철도, 놀런 개천. 군사 구역은 31.1400, -97.7843 |
| 켈리 | 29.3931, -98.5571 (180도 돌림) | 작은 집이 늘어선 주택가와 큰 공원. 비행장은 29.3853, -98.5803 |

킬린과 켈리는 실제 기지가 도시 서쪽에 있어, 게임의 진행 방향(동쪽)에 맞추려고 돌렸다.

- **자료 받기**: Overpass API에서 `highway`, `railway=rail`, `waterway`, `natural=water`, `landuse`, `leisure`, `amenity`, `aeroway`와 `building`을 `out tags geom`으로 받는다. 파일 이름은 스크립트의 `REGIONS`에 있다.
- **경계 밖**: 도시는 작전 지역 밖으로 약 800m 더 이어진다(`native/src/map/canvas_area.hpp`). 170m보다 먼 건물은 색만 같은 상자로 그리고, 60m보다 먼 건물은 부서지지도 길을 막지도 않는다. 생성기의 넓이를 바꾸면 `survey_city.py`의 `CANVAS`도 같이 바꾼다.
- **구역 바꾸기**: `region_look.gd`의 `SITES`에서 이름, 종류, 자리를 고친다. 구역은 한 변이 112m이고 서로 겹치면 안 된다.
- **지어낸 도시**: `main.tscn`의 `map_seed`에 0이 아닌 번호를 넣으면 실측 지도 대신 씨앗으로 만든 도시가 나온다. 아래의 "도시와 자연", "생성 수치" 항목은 이쪽 이야기다.
- **라이선스**: 지도 파일은 OpenStreetMap에서 나온 것이라 ODbL을 따른다. 작전 지도 화면의 출처 표기를 지우지 않는다.

## 맵 배치 바꾸기

포트 브래넌 기지는 앨파인(`region.gd`의 `home`)에만 놓인다. 다른 지역의 원정 야영지는 `scenario.gd`의 `CAMP_FOB`, `CAMP`에 있다.

기지와 정문 앞의 건물과 소품은 `scenes/main.tscn`의 `World/Map` 아래에 있다. 나머지 도시와 자연은 절차적으로 만든다.

- **에디터**: `Map` 안의 노드를 옮기거나 돌리거나 지운다. 새로 놓을 때는 `Map`이나 구역 폴더를 고른 채 `assets/models/` 아래 glb를 끌어다 놓는다. 저장하면 그림, 충돌, 길찾기, 엄폐에 모두 반영된다. 숨긴 노드는 놓지 않는다.
- **한 줄로 놓는 것(철망, 방벽)**: `PropRow` 노드(`prop_row.gd`)를 쓴다. 인스펙터에서 모델, 개수(`count`), 간격(`spacing`), 비울 칸(`gaps`)을 바꾼다. 철망 출입구는 이웃한 두 칸을 비워야 병사가 지나간다.
- **통과와 엄폐**: 노드나 폴더에 그룹 `passable`(통과), `no_cover`(엄폐 불가)를 단다. 폴더에 달면 안의 모든 노드에 적용된다.
- **코드**: `world_view.gd`의 `_place_from_code()`에서 `place("props/sandbags", Vector3(70, 0, 0), 90.0)`처럼 부른다. 에디터 배치에 더해진다.
- glb가 아닌 노드(지면, 도로 등)는 보이기만 하고 유닛을 막지 않는다.
- 가로등, 신호등, 나무, 기지 문은 길찾기를 막지 않지만 기둥에는 부딪힌다. 기둥 크기는 `world_view.gd`의 `POSTS`에 있다.
- 그룹을 달지 않아도 통과되거나 엄폐가 안 되는 모델 목록은 `world_view.gd`의 `PASSABLE`, `NO_COVER`이다.
- **작전 구역**: 손으로 적지 않고 `ZonePlanner`가 씨앗 번호로 만든다. 구역 수(`COUNT`), 인구당 좀비 수(`ZOMBIES_PER_ROOT`)와 종류표는 `scripts/map/zone_rules.gd`에 있다. 새 종류는 `KINDS`에 한 칸 넣고 `ESSENTIAL`(꼭 하나)이나 `FILLERS`(섞어서)에 이름을 적는다.
- **도시와 자연**: 손으로 놓지 않고 `scripts/map/`과 `native/src/map/`이 만든다. `main.tscn`의 `Main` 노드에서 `map_seed`를 바꾸면 다른 도시가 나온다. 같은 번호면 늘 같은 맵이고, 0이면 게임마다 새로 고른다.
- **생성 수치**: 블록 크기, 길 폭, 건물 종류와 빽빽한 정도, 나무가 자라는 정도는 `scripts/map/texas_rules.gd`에 모여 있다. 다시 빌드하지 않아도 된다.
- **맵 크기**: `scenario.gd`의 `AREA`, `CITY`를 늘리고 `native/src/map_area.hpp`가 `AREA`를 덮게 한 뒤 다시 빌드한다.
