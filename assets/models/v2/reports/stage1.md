# ZUnion 2차 개편 · 1단계 완료 보고

**PASS.** 기준 보병 `infantry`의 회색 블록아웃 LOD 0, 공유 게임 리그 `unit_rig`, 인플레이스 클립 3개를 Blender 5.2.2 LTS 헤드리스에서 제작했다. 헬멧, 캐리어와 등 장비, 양손에 든 가상의 소품을 사선 시점의 주요 실루엣으로 설계했다.

## 파일과 실측값

| 파일 | 내용 |
|---|---|
| [`../units/infantry_lod0.glb`](../units/infantry_lod0.glb) | **1,856 / 4,200 tris**, 바인드 AABB **0.731 × 1.800 × 0.954 m** (glTF X·Y·Z). 스킨 메시 1개, 표면 1개, 회색 머티리얼 1개, 내장 Base Color PNG 80×16 px |
| [`../../_work/v2/infantry_stage1.blend`](../../_work/v2/infantry_stage1.blend) | 편집 가능한 메시, 아마추어, Action 3개 |
| [`../../_work/v2/build_infantry.py`](../../_work/v2/build_infantry.py) | 블록아웃, 리그, 스킨, 클립, GLB를 재생성하는 스크립트 |
| [`../../_work/v2/review_infantry.py`](../../_work/v2/review_infantry.py) | GLB 구조 확인, Blender 재가져오기, 프레임 평가와 캡처 스크립트 |
| [`stage1_glb_check.json`](stage1_glb_check.json) · [`stage1_blender_qa.json`](stage1_blender_qa.json) | 지정 검사기 결과와 재생·스킨·치수·카메라 실측값 |

원점은 발밑 중앙이며 바인드 포즈의 발바닥 최저점은 Y=0 m다. GLB의 +Y가 위, +Z가 전방이다. 소품은 메시 안에 합쳤고 해당 내보내기 정점 448개는 모두 `hand.R` 가중치 1이다.

## 공유 리그 `unit_rig`

다음은 GLB의 `skin.joints` 인덱스 순서다. 편집 리그와 Blender 재가져오기에서도 이 순서와 부모 구조를 확인했다.

| 인덱스 | 본 | 부모 |
|---:|---|---|
| 0 | `root` | — |
| 1 | `pelvis` | `root` |
| 2 | `spine` | `pelvis` |
| 3 | `chest` | `spine` |
| 4 | `neck` | `chest` |
| 5 | `head` | `neck` |
| 6 | `upper_arm.L` | `chest` |
| 7 | `forearm.L` | `upper_arm.L` |
| 8 | `hand.L` | `forearm.L` |
| 9 | `upper_arm.R` | `chest` |
| 10 | `forearm.R` | `upper_arm.R` |
| 11 | `hand.R` | `forearm.R` |
| 12 | `thigh.L` | `pelvis` |
| 13 | `shin.L` | `thigh.L` |
| 14 | `foot.L` | `shin.L` |
| 15 | `thigh.R` | `pelvis` |
| 16 | `shin.R` | `thigh.R` |
| 17 | `foot.R` | `shin.R` |

18개 본, 정점당 활성 가중치 1~2개, 합 1. `root`는 바닥의 이동 기준이며, 애니메이션의 높이와 체중 이동은 `pelvis`에서 처리한다.

## 클립

| 클립 | GLB 길이 | 30 fps 소스 범위 | 기준 속도 | 빈 Blender 재가져오기 |
|---|---:|---:|---:|---|
| `idle_stand` | 2.00 s | 0–60 | 0 m/s | PASS |
| `move_fwd` | 0.60 s | 0–18 | 6.0 m/s | PASS |
| `fire_stand` | 0.50 s | 0–15 | 0 m/s | PASS |

세 클립을 각각 3주기 평가했다. 30 fps 키 샘플은 양 끝을 포함해 총 96개다. 모든 클립에서 루트 변위는 0 m이고 마지막 포즈는 첫 포즈와 다르다. `move_fwd`의 접지 중 발은 로컬에서 후방으로 프레임당 0.200 m 이동한다. 재가져오기에서 접지 구간 속도는 6.0000 m/s였다. 소스와 재가져오기 사이의 최대 포즈 정점 오차는 0.002 mm 미만이었다.

[재가져온 클립의 포즈 시트](stage1_playback.png)는 위에서부터 `idle_stand` 0·15·30·45·60, `move_fwd` 0·4·8·13·18, `fire_stand` 0·1·3·7·15 프레임이다.

## 사선 캡처

원근 카메라 하향각 55°, 수직 FOV 75°, 보병 정면 기준 방위각 35°. 왼쪽은 기준 보병 1기, 오른쪽은 대기·뜀·사격 자세를 섞은 9기다. 기준 보병의 투영 높이로 거리를 맞췄다. 카메라 거리 40~480 m 범위에서 네 픽셀 크기를 촬영하기 위해 10,240×5,760 투영면 중앙을 1:1 픽셀로 잘라 1,920×1,080 PNG에 저장했다.

| 기준 보병 높이 | 카메라 거리 | 캡처 | 판독 결과 |
|---:|---:|---|---|
| 120 px | 43.20 m | [PNG](stage1_rts_120px.png) | 팔·무릎 굽힘, 헬멧, 등 장비와 소품 위치를 확인할 수 있다 |
| 64 px | 80.54 m | [PNG](stage1_rts_64px.png) | 전방 소품과 어깨 덩어리로 방향과 자세가 읽힌다 |
| 32 px | 160.55 m | [PNG](stage1_rts_32px.png) | 군집 안에서도 상체 방향과 뜀 자세의 다리 간격이 보인다 |
| 14 px | 366.31 m | [PNG](stage1_rts_14px.png) | 개체 간격과 상체·다리 덩어리가 남는다. 사격 순간과 장비 세부의 판독은 제한적이다 |

## 판정과 인계

| 항목 | 상태 | 근거 |
|---|---|---|
| 지정 `check_glb.py` | PASS | 4,200 tris 한도, 스킨, 지정 클립 3개, 0.2 s 최솟값, 자체 포함 검사 완료 |
| 바인드·스킨·순서 | PASS | GLB의 축과 바닥 원점, 단일 표면·재질, 18개 본과 가중치 검사 완료 |
| 빈 Blender 재가져오기 | PASS | 세 클립을 30 fps로 3주기씩 평가. 루트 고정, 마지막 포즈 차이, 접지, 소스 변형 일치 확인 |
| 120·64·32·14 px 사선 캡처 | PASS | 같은 화면에 단독 보병 1기와 군집 9기 배치 |
| 실패 항목 | 없음 | 1단계 합격 조건 충족 |
| 다른 병과와 32·14 px 비교 | 미실행 | 1단계 산출물은 기준 보병 1종 |
| Godot 본 행렬 텍스처·게임 재생 | 미실행 | 명세 0장 2단계에서 Claude가 검증 |

다음 단계는 Claude가 이 GLB로 본 행렬 텍스처 재생을 연결하고 게임에서 세 상태의 재생을 확인하는 것이다. 이후 보병 마감 단계는 그 확인과 다음 지시를 받은 뒤 시작한다.
