# 모듈식 보병·공병 v3 완료 보고

보병은 Male_Base · US_ACU · IOTV · ACH · M4A1, 공병은 Male_Base · US_ACU · MSV · ECH · M4A1 조합이다. IOTV의 넓은 어깨와 하단 플랩을 살리고 공병에는 모래색 장비팩을 추가했다. 50° 사선에서 공병의 등 윤곽과 방탄복 색이 보병과 구별된다.

## GLB 납품

| 파일 | 삼각형 / 예산 | 본 | 최대 본 영향 | 클립 |
|---|---:|---:|---:|---:|
| [infantry_lod0.glb](../units/infantry_lod0.glb) | 4,181 / 4,200 | 18 | 2 | 6 |
| [infantry_lod1.glb](../units/infantry_lod1.glb) | 1,080 / 1,200 | 18 | 2 | 0 |
| [infantry_lod2.glb](../units/infantry_lod2.glb) | 312 / 350 | 18 | 1 | 0 |
| [infantry_lod3.glb](../units/infantry_lod3.glb) | 80 / 80 | 18 | 1 | 0 |
| [engineer_lod0.glb](../units/engineer_lod0.glb) | 4,174 / 4,200 | 18 | 2 | 7 |
| [engineer_lod1.glb](../units/engineer_lod1.glb) | 1,089 / 1,200 | 18 | 2 | 0 |
| [engineer_lod2.glb](../units/engineer_lod2.glb) | 304 / 350 | 18 | 1 | 0 |
| [engineer_lod3.glb](../units/engineer_lod3.glb) | 80 / 80 | 18 | 1 | 0 |

8개 파일 모두 스킨 메시 1개, 표면 1개, 재질 1개와 내장 512×512 Base Color 아틀라스 1개를 담았다. GLB는 미터 단위로 +Y 위, +Z 앞이며 발 사이 바닥이 원점이다. LOD0 바인드 메시의 높이는 보병 1.819m, 공병 1.820m다. 두 유닛의 `unit_rig`는 기존 좀비·민간인과 본 이름·순서·부모 구조가 같고, 각 유닛의 LOD0~3은 역바인드 행렬까지 일치한다. 헬멧은 머리, 방탄복은 가슴, 소총은 오른손, 탄창은 왼손 본에 하나의 가중치로 고정했다.

## LOD0 클립

| 클립 | 유닛 | 길이 | 방식 | 게임 프레임 | GLB 키 샘플 | 기준 속도 |
|---|---|---:|---|---:|---:|---:|
| `idle_stand` | 공통 | 2.000초 | 루프 | 60 | 61 | 0 |
| `move_fwd` | 공통 | 0.633초 | 루프 | 19 | 20 | 6.0m/s |
| `fire_stand` | 공통 | 0.500초 | 루프 | 15 | 16 | 0 |
| `fire_walk` | 공통 | 0.800초 | 루프 | 24 | 25 | 2.5m/s |
| `reload_stand` | 공통 | 3.000초 | 단발 | 91 | 91 | 0 |
| `wounded_walk` | 공통 | 1.067초 | 루프 | 32 | 33 | 2.0m/s |
| `repair` | 공병 | 2.000초 | 루프 | 60 | 61 | 0 |

게임 샘플은 보병 **241프레임**, 공병 **301프레임**이다. 클립의 양 끝 키를 포함한 샘플은 각각 246개, 307개다. 30fps 시각 배열과 루트 본의 고정 위치를 확인했다. 루프의 끝 키는 시작 직전 자세로 만들었고, 재생 형식과 기준 속도는 GLB의 애니메이션 `extras`에 기입했다. 기존 베이커는 자체 루프 테이블과 `ONE_SHOT_CLIPS`를 사용한다.

Defilade 분석 문서와 CSV에서 30Hz 샘플링, 이동 주기, 발 접지, 골반과 상체의 역할을 참고했다. 키포즈, 사격 반동, 재장전과 작업 동작은 새로 작성했다. 재장전은 왼손이 탄창을 빼서 허리 쪽으로 가져간 뒤 복귀하는 세 단계로 구성했다. 공병 작업은 한쪽 무릎을 내리고 양손으로 낮은 작업점에 반복해서 손을 대는 자세다.

## 검수

| 검사 | 결과 |
|---|---|
| `check_glb.py --require-skin --self-contained` 및 LOD별 삼각형 제한 | **8/8 PASS**, 외부 리소스 0개 |
| `check_export --require-pass` | **8/8 PASS**, Blender 5.2.2의 새 장면에서 재가져오기 |
| 새 장면의 LOD0 동작 평가 | **13/13 PASS**, 모든 30fps 샘플에서 루트 이동 0m. 이동·이동 사격·부상 보행의 접지 발목 속도는 각각 6.0, 2.5, 2.0m/s |
| `check_geometry` 및 사격 자세 8방향 렌더 | **보병·공병 0 오류**. 굽힌 팔 기준으로 눈에 띄는 신체 노출이나 소총 관통을 확인하지 못했다. 총·손, 장비·군복에는 착용 접촉부가 있다. |
| 원본 메시 검사 `validate.py`, LPM `inspect_scene`·`gate_report`, `mesh_stats` | **보병·공병 PASS**. 원본 검사에 봉제가 분리된 셸과 일부 비다양체 엣지 경고가 있다. |

착용 판정은 캡처에 있는 자세의 시각 검수다. 편집 원본에서 군복 안에 가려지는 인체 면을 제거해 관절이 굽을 때 피부가 밖으로 나오는 문제를 줄였다. 원거리 LOD에는 각 단계에 맞춰 헬멧, 신발, 몸통을 단순화했다. [보병 검사 JSON](v3_infantry_qa.json) · [공병 검사 JSON](v3_engineer_qa.json)

| 유닛 | 사격 자세 | 동작 | LOD 비교 |
|---|---|---|---|
| 보병 | [8방향 캡처](v3_infantry_aim.png) | [포즈 시트](v3_infantry_motion.png) | [50° 사선, LOD0~3](v3_infantry_lods.png) |
| 공병 | [8방향 캡처](v3_engineer_aim.png) | [포즈 시트](v3_engineer_motion.png) | [50° 사선, LOD0~3](v3_engineer_lods.png) |

동작 시트는 위에서부터 대기·달리기·제자리 사격·이동 사격, 재장전 세 시점·부상 보행 순서다. 공병 마지막 줄은 무릎을 꿇은 작업 자세 세 시점이다.

## Blender 원본과 재조합

`Modules` 컬렉션의 몸, 신발, 군복, 방탄복, 헬멧, 소총, 탄창은 각각 편집할 수 있고 같은 리그에 바인딩되어 있다. 기본 뷰포트에서는 합친 LOD0을 표시한다. [보병 Blender 원본](../../_work/v3/infantry_modular.blend) · [공병 Blender 원본](../../_work/v3/engineer_modular.blend) · [조합 스크립트](../../../Improve/build_soldiers.py) · [동작 코드](../../../Improve/soldier_motion.py) · [검수 스크립트](../../../Improve/verify_soldiers.py)

프로젝트 루트에서 Blender 5.2.2로 기본 조합을 빌드하거나, `--parts`에 군복·방탄복·헬멧·소총 순서로 지정해 조합을 바꿀 수 있다. RU_VKBO · 6B43 · 6B47 · AK‑12 조합으로도 네 LOD 내보내기를 확인했다.

```powershell
blender -b --python-exit-code 1 --python assets/Improve/build_soldiers.py -- --unit all
blender -b --python-exit-code 1 --python assets/Improve/build_soldiers.py -- --unit recon --parts RU_VKBO 6B43 6B47 AK-12 --out assets/models/_work/v3/recon_test
```

## Claude 인계

`assets/models/v2/units/`의 보병·공병 GLB 8개가 베이크 입력이다. Claude의 확인 범위는 Godot 베이크, 게임 내 클립 재생과 LOD 전환이다. 이번 검수는 Blender 재가져오기까지 진행했다. 현재 세션에 Claude 대화로 연결된 전달 채널이 없어 인계 내용을 이 문서에 남겼다.

```powershell
godot --headless --path . --script res://tools/bake_units.gd
```
